;; title: cell-failure-processor
;; version: 1.0.0
;; summary: Automated cellular reprogramming failure detection and claim processing
;; description: Processes insurance claims for cellular reprogramming failures,
;;              genetic instability events, and automates payouts based on verified metrics

;; Constants for error handling and system configuration
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_CLAIM_NOT_FOUND (err u402))
(define-constant ERR_ALREADY_PROCESSED (err u403))
(define-constant ERR_INSUFFICIENT_FUNDS (err u404))
(define-constant ERR_INVALID_CLAIM (err u405))
(define-constant ERR_POLICY_EXPIRED (err u406))
(define-constant ERR_THRESHOLD_NOT_MET (err u407))
(define-constant ERR_ORACLE_UNAVAILABLE (err u408))

;; Failure detection thresholds
(define-constant CRITICAL_EFFICIENCY_FAILURE u5000)  ;; 50% efficiency threshold for failure
(define-constant STABILITY_FAILURE_THRESHOLD u500)   ;; 50% stability threshold for failure
(define-constant VIABILITY_FAILURE_THRESHOLD u6000)  ;; 60% viability threshold for failure
(define-constant GENETIC_INSTABILITY_THRESHOLD u300) ;; 30% instability threshold

;; Claim payout amounts (in STX microunits)
(define-constant BASE_PAYOUT_AMOUNT u1000000)        ;; 1 STX base payout
(define-constant SEVERE_FAILURE_MULTIPLIER u3)       ;; 3x multiplier for severe failures
(define-constant GENETIC_FAILURE_MULTIPLIER u5)      ;; 5x multiplier for genetic failures
(define-constant MAX_PAYOUT_AMOUNT u10000000)        ;; 10 STX maximum payout

;; Time and policy constants
(define-constant CLAIM_PROCESSING_WINDOW u1008)      ;; ~1 week in blocks
(define-constant POLICY_DURATION_BLOCKS u26280)      ;; ~6 months in blocks
(define-constant AUTO_PROCESS_DELAY u144)            ;; ~1 day delay before auto-processing

;; Data variables for contract state management
(define-data-var total-claims uint u0)
(define-data-var total-payouts uint u0)
(define-data-var contract-balance uint u0)
(define-data-var oracle-address (optional principal) none)
(define-data-var processing-active bool true)
(define-data-var authorized-processors (list 5 principal) (list))

;; Insurance policy structure
(define-map insurance-policies
  { policy-id: uint }
  {
    patient-id: (string-ascii 64),
    lab-id: (string-ascii 32),
    coverage-amount: uint,
    premium-paid: uint,
    start-block: uint,
    end-block: uint,
    active: bool,
    claim-count: uint,
    max-claims: uint
  }
)

;; Claim data structure for tracking insurance claims
(define-map claim-data
  { claim-id: uint }
  {
    policy-id: uint,
    sample-id: uint,
    failure-type: (string-ascii 32),
    severity-score: uint,
    detected-block: uint,
    processed-block: uint,
    payout-amount: uint,
    status: (string-ascii 16),  ;; "pending", "approved", "rejected", "paid"
    processor: (optional principal),
    failure-metrics: {
      efficiency-score: uint,
      stability-score: uint,
      viability-score: uint,
      genetic-markers: uint
    },
    evidence-hash: (buff 32)
  }
)

;; Failure pattern analysis for predictive insights
(define-map failure-patterns
  { pattern-type: (string-ascii 32), lab-id: (string-ascii 32) }
  {
    occurrence-count: uint,
    avg-severity: uint,
    first-occurrence: uint,
    last-occurrence: uint,
    associated-procedures: (list 5 (string-ascii 32)),
    risk-multiplier: uint
  }
)

;; Automated trigger conditions for instant claim processing
(define-map trigger-conditions
  { condition-type: (string-ascii 32) }
  {
    threshold-value: uint,
    auto-approve: bool,
    payout-multiplier: uint,
    requires-verification: bool,
    active: bool
  }
)

;; Public function to create new insurance policy
(define-public (create-insurance-policy
  (policy-id uint)
  (patient-id (string-ascii 64))
  (lab-id (string-ascii 32))
  (coverage-amount uint)
  (premium-amount uint)
  (duration-blocks uint))
  
  (begin
    (asserts! (is-authorized-processor tx-sender) ERR_UNAUTHORIZED)
    (asserts! (var-get processing-active) ERR_UNAUTHORIZED)
    
    ;; Create the policy
    (map-set insurance-policies
      { policy-id: policy-id }
      {
        patient-id: patient-id,
        lab-id: lab-id,
        coverage-amount: coverage-amount,
        premium-paid: premium-amount,
        start-block: burn-block-height,
        end-block: (+ burn-block-height duration-blocks),
        active: true,
        claim-count: u0,
        max-claims: u3  ;; Default maximum 3 claims per policy
      }
    )
    
    ;; Update contract balance with premium
    (var-set contract-balance (+ (var-get contract-balance) premium-amount))
    
    (ok policy-id)
  )
)

;; Public function to submit cellular failure claim
(define-public (submit-failure-claim
  (claim-id uint)
  (policy-id uint)
  (sample-id uint)
  (failure-type (string-ascii 32))
  (efficiency-score uint)
  (stability-score uint)
  (viability-score uint)
  (genetic-markers uint)
  (evidence-hash (buff 32)))
  
  (let (
    (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_CLAIM_NOT_FOUND))
    (severity (calculate-failure-severity efficiency-score stability-score viability-score genetic-markers))
  )
    (begin
      ;; Validate policy and claim eligibility
      (asserts! (get active policy) ERR_POLICY_EXPIRED)
      (asserts! (< burn-block-height (get end-block policy)) ERR_POLICY_EXPIRED)
      (asserts! (< (get claim-count policy) (get max-claims policy)) ERR_INVALID_CLAIM)
      (asserts! (detect-failure-condition efficiency-score stability-score viability-score) ERR_THRESHOLD_NOT_MET)
      
      ;; Create claim record
      (map-set claim-data
        { claim-id: claim-id }
        {
          policy-id: policy-id,
          sample-id: sample-id,
          failure-type: failure-type,
          severity-score: severity,
        detected-block: burn-block-height,
          processed-block: u0,
          payout-amount: u0,
          status: "pending",
          processor: none,
          failure-metrics: {
            efficiency-score: efficiency-score,
            stability-score: stability-score,
            viability-score: viability-score,
            genetic-markers: genetic-markers
          },
          evidence-hash: evidence-hash
        }
      )
      
      ;; Update policy claim count
      (map-set insurance-policies
        { policy-id: policy-id }
        (merge policy { claim-count: (+ (get claim-count policy) u1) })
      )
      
      ;; Update global claim counter
      (var-set total-claims (+ (var-get total-claims) u1))
      
      ;; Update failure pattern analysis
      (update-failure-pattern failure-type (get lab-id policy) severity)
      
      ;; Check for automatic processing triggers
      (unwrap-panic (check-auto-processing-triggers claim-id severity failure-type))
      
      (ok claim-id)
    )
  )
)

;; Public function to process pending claims
(define-public (process-claim (claim-id uint))
  (let (
    (claim (unwrap! (map-get? claim-data { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
    (policy (unwrap! (map-get? insurance-policies { policy-id: (get policy-id claim) }) ERR_CLAIM_NOT_FOUND))
  )
    (begin
      (asserts! (is-authorized-processor tx-sender) ERR_UNAUTHORIZED)
      (asserts! (is-eq (get status claim) "pending") ERR_ALREADY_PROCESSED)
      (asserts! (var-get processing-active) ERR_UNAUTHORIZED)
      
      (let (
        (payout-amount (calculate-payout-amount 
          (get severity-score claim) 
          (get coverage-amount policy) 
          (get failure-type claim)
        ))
        (can-pay (>= (var-get contract-balance) payout-amount))
      )
        (if can-pay
          (begin
            ;; Approve and process payout
            (map-set claim-data
              { claim-id: claim-id }
              (merge claim {
                status: "approved",
                processed-block: burn-block-height,
                payout-amount: payout-amount,
                processor: (some tx-sender)
              })
            )
            
            ;; Update contract financials
            (var-set contract-balance (- (var-get contract-balance) payout-amount))
            (var-set total-payouts (+ (var-get total-payouts) payout-amount))
            
            ;; Execute payout (simplified - in real implementation would transfer STX)
            (unwrap-panic (execute-payout (get patient-id policy) payout-amount))
            
            (ok payout-amount)
          )
          (begin
            ;; Reject claim due to insufficient funds
            (map-set claim-data
              { claim-id: claim-id }
              (merge claim {
                status: "rejected",
                processed-block: burn-block-height,
                processor: (some tx-sender)
              })
            )
            ERR_INSUFFICIENT_FUNDS
          )
        )
      )
    )
  )
)

;; Public function to add funds to contract balance
(define-public (fund-contract (amount uint))
  (begin
    (asserts! (is-authorized-processor tx-sender) ERR_UNAUTHORIZED)
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok amount)
  )
)

;; Public function to set oracle address for data verification
(define-public (set-oracle-address (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set oracle-address (some oracle))
    (ok oracle)
  )
)

;; Read-only function to get claim information
(define-read-only (get-claim-info (claim-id uint))
  (map-get? claim-data { claim-id: claim-id })
)

;; Read-only function to get policy information
(define-read-only (get-policy-info (policy-id uint))
  (map-get? insurance-policies { policy-id: policy-id })
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-claims: (var-get total-claims),
    total-payouts: (var-get total-payouts),
    contract-balance: (var-get contract-balance),
    processing-active: (var-get processing-active)
  }
)

;; Read-only function to analyze failure risk for a lab
(define-read-only (analyze-lab-risk (lab-id (string-ascii 32)))
  (let (
    (genetic-failures (default-to 
      { occurrence-count: u0, avg-severity: u0, first-occurrence: u0, last-occurrence: u0, associated-procedures: (list), risk-multiplier: u100 }
      (map-get? failure-patterns { pattern-type: "genetic-instability", lab-id: lab-id })
    ))
    (efficiency-failures (default-to 
      { occurrence-count: u0, avg-severity: u0, first-occurrence: u0, last-occurrence: u0, associated-procedures: (list), risk-multiplier: u100 }
      (map-get? failure-patterns { pattern-type: "efficiency-failure", lab-id: lab-id })
    ))
  )
    {
      lab-id: lab-id,
      total-failures: (+ (get occurrence-count genetic-failures) (get occurrence-count efficiency-failures)),
      genetic-risk: (get risk-multiplier genetic-failures),
      efficiency-risk: (get risk-multiplier efficiency-failures),
      overall-risk-score: (calculate-overall-risk-score 
        (get occurrence-count genetic-failures)
        (get occurrence-count efficiency-failures)
        (get avg-severity genetic-failures)
        (get avg-severity efficiency-failures)
      ),
      recommendation: (get-risk-recommendation lab-id)
    }
  )
)

;; Private function to calculate failure severity score
(define-private (calculate-failure-severity (efficiency uint) (stability uint) (viability uint) (genetic uint))
  (let (
    (efficiency-impact (if (<= efficiency CRITICAL_EFFICIENCY_FAILURE) u300 u100))
    (stability-impact (if (<= stability STABILITY_FAILURE_THRESHOLD) u250 u50))
    (viability-impact (if (<= viability VIABILITY_FAILURE_THRESHOLD) u200 u30))
    (genetic-impact (if (>= genetic GENETIC_INSTABILITY_THRESHOLD) u400 u20))
  )
    (+ (+ (+ efficiency-impact stability-impact) viability-impact) genetic-impact)
  )
)

;; Private function to detect if failure conditions are met
(define-private (detect-failure-condition (efficiency uint) (stability uint) (viability uint))
  (or 
    (or 
      (<= efficiency CRITICAL_EFFICIENCY_FAILURE)
      (<= stability STABILITY_FAILURE_THRESHOLD)
    )
    (<= viability VIABILITY_FAILURE_THRESHOLD)
  )
)

;; Private function to calculate payout amount based on failure severity
(define-private (calculate-payout-amount (severity uint) (coverage uint) (failure-type (string-ascii 32)))
  (let (
    (base-amount (if (< coverage BASE_PAYOUT_AMOUNT) coverage BASE_PAYOUT_AMOUNT))
    (severity-multiplier (calculate-severity-multiplier severity))
    (type-multiplier (get-failure-type-multiplier failure-type))
    (calculated-amount (* (* base-amount severity-multiplier) type-multiplier))
  )
    (if (< calculated-amount MAX_PAYOUT_AMOUNT)
      calculated-amount
      MAX_PAYOUT_AMOUNT
    )
  )
)

;; Private function to calculate severity multiplier
(define-private (calculate-severity-multiplier (severity uint))
  (if (>= severity u800)
    GENETIC_FAILURE_MULTIPLIER
    (if (>= severity u600)
      SEVERE_FAILURE_MULTIPLIER
      u1
    )
  )
)

;; Private function to get failure type multiplier
(define-private (get-failure-type-multiplier (failure-type (string-ascii 32)))
  (if (is-eq failure-type "genetic-instability")
    GENETIC_FAILURE_MULTIPLIER
    (if (is-eq failure-type "complete-failure")
      SEVERE_FAILURE_MULTIPLIER
      u1
    )
  )
)

;; Private function to update failure pattern analysis
(define-private (update-failure-pattern (failure-type (string-ascii 32)) (lab-id (string-ascii 32)) (severity uint))
  (let (
    (current-pattern (default-to 
      {
        occurrence-count: u0,
        avg-severity: u0,
        first-occurrence: burn-block-height,
        last-occurrence: burn-block-height,
        associated-procedures: (list),
        risk-multiplier: u100
      }
      (map-get? failure-patterns { pattern-type: failure-type, lab-id: lab-id })
    ))
    (new-count (+ (get occurrence-count current-pattern) u1))
    (new-avg-severity (calculate-pattern-average (get avg-severity current-pattern) (get occurrence-count current-pattern) severity))
  )
    (map-set failure-patterns
      { pattern-type: failure-type, lab-id: lab-id }
      (merge current-pattern {
        occurrence-count: new-count,
        avg-severity: new-avg-severity,
        last-occurrence: burn-block-height,
        risk-multiplier: (calculate-risk-multiplier new-count new-avg-severity)
      })
    )
  )
)

;; Private helper function to calculate pattern averages
(define-private (calculate-pattern-average (current-avg uint) (count uint) (new-value uint))
  (if (is-eq count u0)
    new-value
    (/ (+ (* current-avg count) new-value) (+ count u1))
  )
)

;; Private function to calculate risk multiplier based on failure history
(define-private (calculate-risk-multiplier (failure-count uint) (avg-severity uint))
  (let (
    (count-factor (if (>= failure-count u10) u150 (+ u100 (* failure-count u5))))
    (severity-factor (if (>= avg-severity u700) u130 u100))
    (calculated-multiplier (/ (* count-factor severity-factor) u100))
  )
    (if (< calculated-multiplier u300)
      calculated-multiplier
      u300
    )
  )
)

;; Private function to check for automatic processing triggers
(define-private (check-auto-processing-triggers (claim-id uint) (severity uint) (failure-type (string-ascii 32)))
  (let (
    (trigger (map-get? trigger-conditions { condition-type: failure-type }))
  )
    (match trigger
      trigger-data
      (if (and 
        (get auto-approve trigger-data)
        (>= severity (get threshold-value trigger-data))
        (get active trigger-data)
      )
        (match (process-claim claim-id)
          success-amount (ok success-amount)
          error-val (ok u0)
        )
        (ok u0)
      )
      (ok u0)
    )
  )
)

;; Private function to execute payout (simplified)
(define-private (execute-payout (patient-id (string-ascii 64)) (amount uint))
  ;; In a real implementation, this would transfer STX to patient's wallet
  ;; For this example, we just return success
  (ok amount)
)

;; Private function to calculate overall risk score for a lab
(define-private (calculate-overall-risk-score (genetic-failures uint) (efficiency-failures uint) (genetic-severity uint) (efficiency-severity uint))
  (let (
    (total-failures (+ genetic-failures efficiency-failures))
    (weighted-severity (if (> total-failures u0)
      (/ (+ (* genetic-failures genetic-severity) (* efficiency-failures efficiency-severity)) total-failures)
      u0
    ))
  )
    (+ (* total-failures u10) weighted-severity)
  )
)

;; Private function to get risk recommendation
(define-private (get-risk-recommendation (lab-id (string-ascii 32)))
  ;; Simplified recommendation logic
  "Implement enhanced monitoring protocols"
)

;; Private function to check if sender is authorized processor
(define-private (is-authorized-processor (processor principal))
  (or 
    (is-eq processor CONTRACT_OWNER)
    (is-some (index-of (var-get authorized-processors) processor))
  )
)

