;; Performance Ratio Contract
;; PR calculation with temperature and soiling adjustments

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-INVALID-DATA (err u201))
(define-constant ERR-SYSTEM-NOT-FOUND (err u202))
(define-constant ERR-MEASUREMENT-NOT-FOUND (err u203))
(define-constant ERR-INVALID-TIMESTAMP (err u204))
(define-constant ERR-ALREADY-EXISTS (err u205))

;; Precision constant
(define-constant PRECISION u1000)
(define-constant PERCENTAGE-PRECISION u10000) ;; For 2 decimal precision in percentages

;; Default coefficients
(define-constant DEFAULT-TEMP-COEFFICIENT -450) ;; -0.45% per C * 1000
(define-constant DEFAULT-SOILING-LOSS u50) ;; 5% * 1000
(define-constant REFERENCE-TEMP 25000) ;; 25C * 1000

;; Data Variables
(define-data-var measurement-count uint u0)
(define-data-var authorized-submitters-count uint u0)

;; Data Maps

;; Authorized data submitters
(define-map authorized-submitters principal bool)

;; Solar system configurations
(define-map system-config
  (string-ascii 64)  ;; system-id
  {
    location-id: (string-ascii 64),
    capacity: uint,              ;; System capacity in watts
    temp-coefficient: int,       ;; Temperature coefficient * PRECISION
    soiling-factor: uint,        ;; Soiling loss factor * PRECISION (0-1000)
    degradation-rate: uint,      ;; Annual degradation % * PRECISION
    installation-date: uint,     ;; Block height of installation
    active: bool
  }
)

;; Actual energy measurements
(define-map energy-measurements
  { system-id: (string-ascii 64), timestamp: uint }
  {
    actual-kwh: uint,            ;; Actual energy output in kWh * PRECISION
    expected-kwh: uint,          ;; Expected energy output in kWh * PRECISION
    temperature: int,            ;; Ambient temperature * PRECISION
    submitted-by: principal,
    stacks-block-height: uint
  }
)

;; Performance ratio calculations
(define-map performance-ratios
  { system-id: (string-ascii 64), timestamp: uint }
  {
    pr: uint,                    ;; Performance ratio * PERCENTAGE-PRECISION
    actual-output: uint,
    expected-output: uint,
    temp-adjusted: bool,
    soiling-adjusted: bool,
    calculated-at: uint
  }
)

;; Monthly performance summaries
(define-map monthly-performance
  { system-id: (string-ascii 64), month: uint, year: uint }
  {
    avg-pr: uint,                ;; Average PR for the month
    total-actual: uint,          ;; Total actual energy
    total-expected: uint,        ;; Total expected energy
    measurement-count: uint,
    below-threshold: bool        ;; Flag if below threshold
  }
)

;; Performance thresholds
(define-map pr-thresholds
  (string-ascii 64)  ;; system-id
  {
    minimum-pr: uint,            ;; Minimum acceptable PR * PERCENTAGE-PRECISION
    warning-pr: uint,            ;; Warning threshold PR
    consecutive-months: uint     ;; Required consecutive months above threshold
  }
)

;; Private Functions

;; Calculate temperature adjustment factor
(define-private (calculate-temp-adjustment (temp int) (temp-coeff int))
  ;; Adjustment = 1 + (temp-coeff * (temp - reference-temp) / 1000000)
  ;; Returns adjustment factor * PRECISION
  (let
    (
      (temp-diff (- temp REFERENCE-TEMP))
      (adjustment (/ (* temp-coeff temp-diff) (to-int PRECISION)))
    )
    (to-uint (+ (to-int PRECISION) adjustment))
  )
)

;; Calculate soiling adjustment
(define-private (calculate-soiling-adjustment (soiling-factor uint))
  ;; Returns (1 - soiling-factor) * PRECISION
  ;; soiling-factor is expected as value * PRECISION (e.g., 50 for 5%)
  (- PRECISION (/ soiling-factor u10))
)

;; Calculate performance ratio
(define-private (calculate-pr 
  (actual-output uint) 
  (expected-output uint))
  ;; PR = (actual / expected) * 100 * PERCENTAGE-PRECISION
  (if (is-eq expected-output u0)
    u0
    (/ (* (* actual-output u100) PERCENTAGE-PRECISION) expected-output)
  )
)

;; Validate PR is in reasonable range (0-120%)
(define-private (is-valid-pr (pr uint))
  (and
    (>= pr u0)
    (<= pr u1200000)  ;; 120% * PERCENTAGE-PRECISION
  )
)

;; Validate timestamp
(define-private (is-valid-timestamp (timestamp uint))
  (<= timestamp stacks-block-height)
)

;; Public Functions

;; Initialize contract owner as authorized submitter
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-submitters CONTRACT-OWNER true)
    (ok true)
  )
)

;; Add authorized data submitter
(define-public (add-submitter (submitter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-submitters submitter true)
    (var-set authorized-submitters-count (+ (var-get authorized-submitters-count) u1))
    (ok true)
  )
)

;; Remove submitter authorization
(define-public (remove-submitter (submitter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-delete authorized-submitters submitter)
    (var-set authorized-submitters-count (- (var-get authorized-submitters-count) u1))
    (ok true)
  )
)

;; Register a new solar system
(define-public (register-system
  (system-id (string-ascii 64))
  (location-id (string-ascii 64))
  (capacity uint)
  (installation-date uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? system-config system-id)) ERR-ALREADY-EXISTS)
    (map-set system-config system-id {
      location-id: location-id,
      capacity: capacity,
      temp-coefficient: DEFAULT-TEMP-COEFFICIENT,
      soiling-factor: DEFAULT-SOILING-LOSS,
      degradation-rate: u5, ;; 0.5% per year
      installation-date: installation-date,
      active: true
    })
    ;; Set default thresholds
    (map-set pr-thresholds system-id {
      minimum-pr: u800000,  ;; 80% * PERCENTAGE-PRECISION
      warning-pr: u750000,  ;; 75%
      consecutive-months: u6
    })
    (ok true)
  )
)

;; Submit energy measurement and calculate PR
(define-public (submit-measurement
  (system-id (string-ascii 64))
  (timestamp uint)
  (actual-kwh uint)
  (expected-kwh uint)
  (temp int))
  (let
    (
      (config (unwrap! (map-get? system-config system-id) ERR-SYSTEM-NOT-FOUND))
      (temp-adj (calculate-temp-adjustment temp (get temp-coefficient config)))
      (soiling-adj (calculate-soiling-adjustment (get soiling-factor config)))
      (adjusted-expected (/ (* (* expected-kwh temp-adj) soiling-adj) (* PRECISION PRECISION)))
      (pr (calculate-pr actual-kwh adjusted-expected))
    )
    (asserts! (default-to false (map-get? authorized-submitters tx-sender)) ERR-UNAUTHORIZED)
    (asserts! (is-valid-timestamp timestamp) ERR-INVALID-TIMESTAMP)
    (asserts! (get active config) ERR-SYSTEM-NOT-FOUND)
    (asserts! (> expected-kwh u0) ERR-INVALID-DATA)
    (asserts! (is-valid-pr pr) ERR-INVALID-DATA)
    
    ;; Store measurement
    (map-set energy-measurements
      { system-id: system-id, timestamp: timestamp }
      {
        actual-kwh: actual-kwh,
        expected-kwh: adjusted-expected,
        temperature: temp,
        submitted-by: tx-sender,
        stacks-block-height: stacks-block-height
      }
    )
    
    ;; Store PR calculation
    (map-set performance-ratios
      { system-id: system-id, timestamp: timestamp }
      {
        pr: pr,
        actual-output: actual-kwh,
        expected-output: adjusted-expected,
        temp-adjusted: true,
        soiling-adjusted: true,
        calculated-at: stacks-block-height
      }
    )
    
    (var-set measurement-count (+ (var-get measurement-count) u1))
    (ok pr)
  )
)

;; Update monthly performance summary
(define-public (update-monthly-summary
  (system-id (string-ascii 64))
  (month uint)
  (year uint)
  (avg-pr uint)
  (total-actual uint)
  (total-expected uint)
  (count uint))
  (let
    (
      (thresholds (unwrap! (map-get? pr-thresholds system-id) ERR-SYSTEM-NOT-FOUND))
      (below-threshold (< avg-pr (get minimum-pr thresholds)))
    )
    (asserts! (default-to false (map-get? authorized-submitters tx-sender)) ERR-UNAUTHORIZED)
    (asserts! (and (>= month u1) (<= month u12)) ERR-INVALID-DATA)
    
    (map-set monthly-performance
      { system-id: system-id, month: month, year: year }
      {
        avg-pr: avg-pr,
        total-actual: total-actual,
        total-expected: total-expected,
        measurement-count: count,
        below-threshold: below-threshold
      }
    )
    (ok below-threshold)
  )
)

;; Update system configuration
(define-public (update-system-config
  (system-id (string-ascii 64))
  (temp-coeff int)
  (soiling uint)
  (degradation uint))
  (let
    (
      (config (unwrap! (map-get? system-config system-id) ERR-SYSTEM-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set system-config system-id (merge config {
      temp-coefficient: temp-coeff,
      soiling-factor: soiling,
      degradation-rate: degradation
    }))
    (ok true)
  )
)

;; Update PR thresholds
(define-public (update-thresholds
  (system-id (string-ascii 64))
  (minimum uint)
  (warning uint)
  (consecutive uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-some (map-get? system-config system-id)) ERR-SYSTEM-NOT-FOUND)
    (map-set pr-thresholds system-id {
      minimum-pr: minimum,
      warning-pr: warning,
      consecutive-months: consecutive
    })
    (ok true)
  )
)

;; Deactivate system
(define-public (deactivate-system (system-id (string-ascii 64)))
  (let
    (
      (config (unwrap! (map-get? system-config system-id) ERR-SYSTEM-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set system-config system-id (merge config { active: false }))
    (ok true)
  )
)

;; Read-only Functions

;; Check if submitter is authorized
(define-read-only (is-authorized-submitter (submitter principal))
  (default-to false (map-get? authorized-submitters submitter))
)

;; Get system configuration
(define-read-only (get-system-config (system-id (string-ascii 64)))
  (ok (map-get? system-config system-id))
)

;; Get measurement
(define-read-only (get-measurement (system-id (string-ascii 64)) (timestamp uint))
  (ok (map-get? energy-measurements { system-id: system-id, timestamp: timestamp }))
)

;; Get performance ratio
(define-read-only (get-performance-ratio (system-id (string-ascii 64)) (timestamp uint))
  (ok (map-get? performance-ratios { system-id: system-id, timestamp: timestamp }))
)

;; Get monthly performance
(define-read-only (get-monthly-performance (system-id (string-ascii 64)) (month uint) (year uint))
  (ok (map-get? monthly-performance { system-id: system-id, month: month, year: year }))
)

;; Get PR thresholds
(define-read-only (get-pr-thresholds (system-id (string-ascii 64)))
  (ok (map-get? pr-thresholds system-id))
)

;; Get measurement count
(define-read-only (get-measurement-count)
  (ok (var-get measurement-count))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)

