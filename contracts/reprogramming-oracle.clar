;; title: reprogramming-oracle
;; version: 1.0.0
;; summary: Real-time cellular transformation monitoring and data oracle
;; description: Tracks cellular reprogramming efficiency, genetic stability metrics,
;;              and provides verified data feeds for insurance calculations

;; Constants for configuration and error handling
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_EFFICIENCY (err u402))
(define-constant ERR_INVALID_STABILITY (err u403))
(define-constant ERR_SAMPLE_NOT_FOUND (err u404))
(define-constant ERR_INVALID_TIMEFRAME (err u405))
(define-constant ERR_INSUFFICIENT_DATA (err u406))

;; Efficiency thresholds (in basis points: 10000 = 100%)
(define-constant MIN_EFFICIENCY_THRESHOLD u7500)  ;; 75%
(define-constant OPTIMAL_EFFICIENCY_THRESHOLD u9000)  ;; 90%
(define-constant MAX_EFFICIENCY_THRESHOLD u9900)  ;; 99%

;; Stability score thresholds (0-1000 scale)
(define-constant MIN_STABILITY_SCORE u700)  ;; 70/100
(define-constant HIGH_STABILITY_SCORE u900)  ;; 90/100
(define-constant MAX_STABILITY_SCORE u1000)  ;; 100/100

;; Time constants
(define-constant SECONDS_PER_HOUR u3600)
(define-constant HOURS_PER_DAY u24)
(define-constant DATA_VALIDITY_PERIOD (* SECONDS_PER_HOUR u48))  ;; 48 hours

;; Data variables for global state
(define-data-var oracle-active bool true)
(define-data-var total-samples uint u0)
(define-data-var authorized-operators (list 10 principal) (list))
(define-data-var last-update-block uint u0)
(define-data-var global-efficiency-average uint u0)
(define-data-var global-stability-average uint u0)

;; Sample data structure for tracking individual cellular reprogramming attempts
(define-map sample-data
  { sample-id: uint }
  {
    patient-id: (string-ascii 64),
    lab-id: (string-ascii 32),
    start-timestamp: uint,
    end-timestamp: uint,
    conversion-efficiency: uint,  ;; in basis points
    genetic-stability-score: uint,  ;; 0-1000 scale
    cell-type-from: (string-ascii 32),
    cell-type-to: (string-ascii 32),
    operator: principal,
    verified: bool,
    quality-metrics: {
      viability: uint,
      purity: uint,
      expression-markers: uint
    }
  }
)

;; Lab certification and performance tracking
(define-map lab-performance
  { lab-id: (string-ascii 32) }
  {
    certification-level: uint,  ;; 1-5 scale
    total-samples: uint,
    success-rate: uint,  ;; in basis points
    average-efficiency: uint,
    average-stability: uint,
    last-audit-block: uint,
    active: bool
  }
)

;; Temporal efficiency tracking for trend analysis
(define-map efficiency-timeline
  { timeframe: uint, lab-id: (string-ascii 32) }
  {
    sample-count: uint,
    average-efficiency: uint,
    min-efficiency: uint,
    max-efficiency: uint,
    success-count: uint
  }
)

;; Insurance risk parameters based on historical data
(define-map risk-parameters
  { parameter-type: (string-ascii 32) }
  {
    value: uint,
    confidence-interval: uint,
    last-calculated: uint,
    sample-size: uint
  }
)

;; Public function to submit new cellular reprogramming data
(define-public (submit-reprogramming-data 
  (sample-id uint)
  (patient-id (string-ascii 64))
  (lab-id (string-ascii 32))
  (conversion-efficiency uint)
  (genetic-stability-score uint)
  (cell-type-from (string-ascii 32))
  (cell-type-to (string-ascii 32))
  (viability uint)
  (purity uint)
  (expression-markers uint))
  
  (begin
    ;; Validate inputs
    (asserts! (is-authorized-operator tx-sender) ERR_UNAUTHORIZED)
    (asserts! (<= conversion-efficiency u10000) ERR_INVALID_EFFICIENCY)
    (asserts! (<= genetic-stability-score u1000) ERR_INVALID_STABILITY)
    (asserts! (var-get oracle-active) ERR_UNAUTHORIZED)
    
    ;; Store sample data
    (map-set sample-data
      { sample-id: sample-id }
      {
        patient-id: patient-id,
        lab-id: lab-id,
        start-timestamp: (- burn-block-height u1),
        end-timestamp: burn-block-height,
        conversion-efficiency: conversion-efficiency,
        genetic-stability-score: genetic-stability-score,
        cell-type-from: cell-type-from,
        cell-type-to: cell-type-to,
        operator: tx-sender,
        verified: false,
        quality-metrics: {
          viability: viability,
          purity: purity,
          expression-markers: expression-markers
        }
      }
    )
    
    ;; Update global counters
    (var-set total-samples (+ (var-get total-samples) u1))
    (var-set last-update-block burn-block-height)
    
    ;; Update lab performance metrics
    (update-lab-performance lab-id conversion-efficiency genetic-stability-score)
    
    ;; Update global averages
    (update-global-averages conversion-efficiency genetic-stability-score)
    
    (ok sample-id)
  )
)

;; Public function to verify submitted data
(define-public (verify-sample-data (sample-id uint))
  (let ((sample (unwrap! (map-get? sample-data { sample-id: sample-id }) ERR_SAMPLE_NOT_FOUND)))
    (begin
      (asserts! (is-authorized-operator tx-sender) ERR_UNAUTHORIZED)
      (map-set sample-data
        { sample-id: sample-id }
        (merge sample { verified: true })
      )
      (ok true)
    )
  )
)

;; Public function to add authorized operators
(define-public (add-authorized-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (let ((current-operators (var-get authorized-operators)))
      (if (< (len current-operators) u10)
        (begin
          (var-set authorized-operators (unwrap! (as-max-len? (append current-operators operator) u10) (err u500)))
          (ok true)
        )
        (err u500)
      )
    )
  )
)

;; Read-only function to get sample data
(define-read-only (get-sample-data (sample-id uint))
  (map-get? sample-data { sample-id: sample-id })
)

;; Read-only function to get lab performance metrics
(define-read-only (get-lab-performance (lab-id (string-ascii 32)))
  (map-get? lab-performance { lab-id: lab-id })
)

;; Read-only function to get current efficiency averages
(define-read-only (get-global-averages)
  {
    efficiency: (var-get global-efficiency-average),
    stability: (var-get global-stability-average),
    total-samples: (var-get total-samples),
    last-update: (var-get last-update-block)
  }
)

;; Read-only function to calculate risk score for insurance
(define-read-only (calculate-risk-score (lab-id (string-ascii 32)) (procedure-type (string-ascii 32)))
  (let (
    (lab-data (default-to 
      {
        certification-level: u1,
        total-samples: u0,
        success-rate: u5000,
        average-efficiency: u7500,
        average-stability: u700,
        last-audit-block: u0,
        active: false
      }
      (map-get? lab-performance { lab-id: lab-id })
    ))
  )
    (let (
      (base-score u500)  ;; Base risk score
      (efficiency-modifier (calculate-efficiency-modifier (get average-efficiency lab-data)))
      (stability-modifier (calculate-stability-modifier (get average-stability lab-data)))
      (lab-modifier (calculate-lab-modifier (get certification-level lab-data)))
    )
      {
        risk-score: (+ (+ (+ base-score efficiency-modifier) stability-modifier) lab-modifier),
        confidence: (calculate-confidence-level (get total-samples lab-data)),
        recommendation: (get-risk-recommendation base-score)
      }
    )
  )
)

;; Read-only function to check if data is still valid
(define-read-only (is-data-valid (sample-id uint))
  (match (map-get? sample-data { sample-id: sample-id })
    sample-info
    {
      valid: (< (- burn-block-height (get end-timestamp sample-info)) DATA_VALIDITY_PERIOD),
      verified: (get verified sample-info),
      age-blocks: (- burn-block-height (get end-timestamp sample-info))
    }
    { valid: false, verified: false, age-blocks: u999999 }
  )
)

;; Private function to update lab performance metrics
(define-private (update-lab-performance (lab-id (string-ascii 32)) (efficiency uint) (stability uint))
  (let (
    (current-data (default-to 
      {
        certification-level: u1,
        total-samples: u0,
        success-rate: u0,
        average-efficiency: u0,
        average-stability: u0,
        last-audit-block: burn-block-height,
        active: true
      }
      (map-get? lab-performance { lab-id: lab-id })
    ))
    (new-sample-count (+ (get total-samples current-data) u1))
    (new-avg-efficiency (calculate-running-average (get average-efficiency current-data) (get total-samples current-data) efficiency))
    (new-avg-stability (calculate-running-average (get average-stability current-data) (get total-samples current-data) stability))
  )
    (map-set lab-performance
      { lab-id: lab-id }
      (merge current-data {
        total-samples: new-sample-count,
        average-efficiency: new-avg-efficiency,
        average-stability: new-avg-stability,
        success-rate: (calculate-success-rate efficiency stability),
        last-audit-block: burn-block-height
      })
    )
  )
)

;; Private function to update global averages
(define-private (update-global-averages (efficiency uint) (stability uint))
  (let (
    (current-total-samples (var-get total-samples))
    (current-efficiency-avg (var-get global-efficiency-average))
    (current-stability-avg (var-get global-stability-average))
  )
    (var-set global-efficiency-average (calculate-running-average current-efficiency-avg (- current-total-samples u1) efficiency))
    (var-set global-stability-average (calculate-running-average current-stability-avg (- current-total-samples u1) stability))
  )
)

;; Private function to calculate running average
(define-private (calculate-running-average (current-avg uint) (count uint) (new-value uint))
  (if (is-eq count u0)
    new-value
    (/ (+ (* current-avg count) new-value) (+ count u1))
  )
)

;; Private function to calculate success rate
(define-private (calculate-success-rate (efficiency uint) (stability uint))
  (if (and (>= efficiency MIN_EFFICIENCY_THRESHOLD) (>= stability MIN_STABILITY_SCORE))
    u10000  ;; 100% success
    (/ (+ efficiency (/ (* stability u10) u1)) u2)  ;; Weighted average
  )
)

;; Private helper functions for risk calculation
(define-private (calculate-efficiency-modifier (efficiency uint))
  (if (>= efficiency OPTIMAL_EFFICIENCY_THRESHOLD)
    u0  ;; No additional risk
    (- u200 (/ (* efficiency u200) OPTIMAL_EFFICIENCY_THRESHOLD))  ;; Higher risk for lower efficiency
  )
)

(define-private (calculate-stability-modifier (stability uint))
  (if (>= stability HIGH_STABILITY_SCORE)
    u0
    (- u150 (/ (* stability u150) HIGH_STABILITY_SCORE))
  )
)

(define-private (calculate-lab-modifier (cert-level uint))
  (- u100 (* cert-level u20))  ;; Lower risk for higher certification
)

(define-private (calculate-confidence-level (sample-count uint))
  (if (>= sample-count u100)
    u95
    (+ u60 (/ (* sample-count u35) u100))
  )
)

(define-private (get-risk-recommendation (risk-score uint))
  (if (<= risk-score u300)
    "low-risk"
    (if (<= risk-score u600)
      "moderate-risk"
      "high-risk"
    )
  )
)

;; Private function to check if sender is authorized
(define-private (is-authorized-operator (operator principal))
  (or 
    (is-eq operator CONTRACT_OWNER)
    (is-some (index-of (var-get authorized-operators) operator))
  )
)

