;; Surety Release Contract
;; Release schedule when PR >= thresholds for N consecutive months

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u300))
(define-constant ERR-INVALID-DATA (err u301))
(define-constant ERR-BOND-NOT-FOUND (err u302))
(define-constant ERR-INSUFFICIENT-FUNDS (err u303))
(define-constant ERR-ALREADY-EXISTS (err u304))
(define-constant ERR-BOND-INACTIVE (err u305))
(define-constant ERR-RELEASE-NOT-ELIGIBLE (err u306))
(define-constant ERR-ALREADY-RELEASED (err u307))

;; Precision constant
(define-constant PRECISION u1000)
(define-constant PERCENTAGE-PRECISION u10000)

;; Bond status constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-RELEASED u2)
(define-constant STATUS-CANCELLED u3)
(define-constant STATUS-PARTIAL u4)

;; Data Variables
(define-data-var bond-count uint u0)
(define-data-var total-bonds-held uint u0)
(define-data-var total-released uint u0)

;; Data Maps

;; Surety bond records
(define-map surety-bonds
  (string-ascii 64)  ;; bond-id
  {
    system-id: (string-ascii 64),
    bond-holder: principal,
    beneficiary: principal,
    bond-amount: uint,           ;; Amount in microSTX
    deposited-at: uint,          ;; Block height
    status: uint,
    released-amount: uint,
    last-check: uint             ;; Last performance check block
  }
)

;; Release conditions
(define-map release-conditions
  (string-ascii 64)  ;; bond-id
  {
    threshold-pr: uint,          ;; Required PR * PERCENTAGE-PRECISION
    consecutive-months: uint,    ;; Required consecutive months
    current-streak: uint,        ;; Current consecutive months meeting threshold
    release-percentage: uint,    ;; Percentage to release per milestone * PRECISION
    milestones-completed: uint   ;; Number of release milestones completed
  }
)

;; Performance verification records
(define-map performance-verifications
  { bond-id: (string-ascii 64), month: uint, year: uint }
  {
    pr-value: uint,              ;; Recorded PR
    meets-threshold: bool,
    verified-by: principal,
    verified-at: uint
  }
)

;; Release history
(define-map release-history
  { bond-id: (string-ascii 64), release-id: uint }
  {
    amount: uint,
    released-to: principal,
    released-at: uint,
    reason: (string-ascii 128)
  }
)

;; Authorized verifiers
(define-map authorized-verifiers principal bool)

;; Private Functions

;; Calculate release amount
(define-private (calculate-release-amount (bond-amount uint) (percentage uint))
  ;; percentage is * PRECISION, e.g., 250 = 25%
  (/ (* bond-amount percentage) PRECISION)
)

;; Check if enough consecutive months met
(define-private (is-eligible-for-release 
  (current-streak uint) 
  (required-months uint))
  (>= current-streak required-months)
)

;; Validate bond is active
(define-private (is-bond-active (status uint))
  (is-eq status STATUS-ACTIVE)
)

;; Public Functions

;; Initialize contract
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-verifiers CONTRACT-OWNER true)
    (ok true)
  )
)

;; Add authorized verifier
(define-public (add-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-verifiers verifier true)
    (ok true)
  )
)

;; Remove verifier authorization
(define-public (remove-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-delete authorized-verifiers verifier)
    (ok true)
  )
)

;; Create and deposit surety bond
(define-public (create-bond
  (bond-id (string-ascii 64))
  (system-id (string-ascii 64))
  (beneficiary principal)
  (bond-amount uint)
  (threshold-pr uint)
  (consecutive-months uint)
  (release-pct uint))
  (begin
    (asserts! (is-none (map-get? surety-bonds bond-id)) ERR-ALREADY-EXISTS)
    (asserts! (> bond-amount u0) ERR-INVALID-DATA)
    (asserts! (> consecutive-months u0) ERR-INVALID-DATA)
    (asserts! (<= release-pct PRECISION) ERR-INVALID-DATA)
    
    ;; Transfer bond amount to contract (simulated - in real implementation use stx-transfer?)
    ;; (try! (stx-transfer? bond-amount tx-sender (as-contract tx-sender)))
    
    ;; Create bond record
    (map-set surety-bonds bond-id {
      system-id: system-id,
      bond-holder: tx-sender,
      beneficiary: beneficiary,
      bond-amount: bond-amount,
      deposited-at: stacks-block-height,
      status: STATUS-ACTIVE,
      released-amount: u0,
      last-check: stacks-block-height
    })
    
    ;; Set release conditions
    (map-set release-conditions bond-id {
      threshold-pr: threshold-pr,
      consecutive-months: consecutive-months,
      current-streak: u0,
      release-percentage: release-pct,
      milestones-completed: u0
    })
    
    (var-set bond-count (+ (var-get bond-count) u1))
    (var-set total-bonds-held (+ (var-get total-bonds-held) bond-amount))
    (ok bond-id)
  )
)

;; Submit performance verification
(define-public (submit-performance-verification
  (bond-id (string-ascii 64))
  (month uint)
  (year uint)
  (pr-value uint))
  (let
    (
      (bond (unwrap! (map-get? surety-bonds bond-id) ERR-BOND-NOT-FOUND))
      (conditions (unwrap! (map-get? release-conditions bond-id) ERR-BOND-NOT-FOUND))
      (meets-threshold (>= pr-value (get threshold-pr conditions)))
      (new-streak (if meets-threshold 
                    (+ (get current-streak conditions) u1)
                    u0))
    )
    (asserts! (default-to false (map-get? authorized-verifiers tx-sender)) ERR-UNAUTHORIZED)
    (asserts! (is-bond-active (get status bond)) ERR-BOND-INACTIVE)
    (asserts! (and (>= month u1) (<= month u12)) ERR-INVALID-DATA)
    
    ;; Record verification
    (map-set performance-verifications
      { bond-id: bond-id, month: month, year: year }
      {
        pr-value: pr-value,
        meets-threshold: meets-threshold,
        verified-by: tx-sender,
        verified-at: stacks-block-height
      }
    )
    
    ;; Update streak
    (map-set release-conditions bond-id 
      (merge conditions { current-streak: new-streak }))
    
    ;; Update last check
    (map-set surety-bonds bond-id 
      (merge bond { last-check: stacks-block-height }))
    
    (ok new-streak)
  )
)

;; Process bond release
(define-public (process-release (bond-id (string-ascii 64)))
  (let
    (
      (bond (unwrap! (map-get? surety-bonds bond-id) ERR-BOND-NOT-FOUND))
      (conditions (unwrap! (map-get? release-conditions bond-id) ERR-BOND-NOT-FOUND))
      (eligible (is-eligible-for-release 
                  (get current-streak conditions) 
                  (get consecutive-months conditions)))
      (release-amt (calculate-release-amount 
                     (- (get bond-amount bond) (get released-amount bond))
                     (get release-percentage conditions)))
      (new-released (+ (get released-amount bond) release-amt))
      (fully-released (>= new-released (get bond-amount bond)))
    )
    (asserts! (default-to false (map-get? authorized-verifiers tx-sender)) ERR-UNAUTHORIZED)
    (asserts! (is-bond-active (get status bond)) ERR-BOND-INACTIVE)
    (asserts! eligible ERR-RELEASE-NOT-ELIGIBLE)
    (asserts! (> release-amt u0) ERR-INVALID-DATA)
    
    ;; Transfer funds (simulated - in real implementation use stx-transfer?)
    ;; (try! (as-contract (stx-transfer? release-amt tx-sender (get beneficiary bond))))
    
    ;; Update bond status
    (map-set surety-bonds bond-id (merge bond {
      released-amount: new-released,
      status: (if fully-released STATUS-RELEASED STATUS-PARTIAL)
    }))
    
    ;; Reset streak and increment milestones
    (map-set release-conditions bond-id (merge conditions {
      current-streak: u0,
      milestones-completed: (+ (get milestones-completed conditions) u1)
    }))
    
    ;; Record release
    (map-set release-history
      { bond-id: bond-id, release-id: (get milestones-completed conditions) }
      {
        amount: release-amt,
        released-to: (get beneficiary bond),
        released-at: stacks-block-height,
        reason: "Performance threshold met"
      }
    )
    
    (var-set total-released (+ (var-get total-released) release-amt))
    (if fully-released
      (var-set total-bonds-held (- (var-get total-bonds-held) (get bond-amount bond)))
      true
    )
    
    (ok release-amt)
  )
)

;; Cancel bond (emergency function)
(define-public (cancel-bond (bond-id (string-ascii 64)) (reason (string-ascii 128)))
  (let
    (
      (bond (unwrap! (map-get? surety-bonds bond-id) ERR-BOND-NOT-FOUND))
      (remaining (- (get bond-amount bond) (get released-amount bond)))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-bond-active (get status bond)) ERR-BOND-INACTIVE)
    
    ;; Return remaining funds to bond holder
    ;; (try! (as-contract (stx-transfer? remaining tx-sender (get bond-holder bond))))
    
    (map-set surety-bonds bond-id (merge bond { status: STATUS-CANCELLED }))
    (var-set total-bonds-held (- (var-get total-bonds-held) remaining))
    (ok remaining)
  )
)

;; Force release (dispute resolution)
(define-public (force-release 
  (bond-id (string-ascii 64)) 
  (amount uint) 
  (reason (string-ascii 128)))
  (let
    (
      (bond (unwrap! (map-get? surety-bonds bond-id) ERR-BOND-NOT-FOUND))
      (conditions (unwrap! (map-get? release-conditions bond-id) ERR-BOND-NOT-FOUND))
      (remaining (- (get bond-amount bond) (get released-amount bond)))
      (new-released (+ (get released-amount bond) amount))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-bond-active (get status bond)) ERR-BOND-INACTIVE)
    (asserts! (<= amount remaining) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer funds
    ;; (try! (as-contract (stx-transfer? amount tx-sender (get beneficiary bond))))
    
    (map-set surety-bonds bond-id (merge bond {
      released-amount: new-released,
      status: (if (>= new-released (get bond-amount bond)) STATUS-RELEASED STATUS-PARTIAL)
    }))
    
    (map-set release-history
      { bond-id: bond-id, release-id: (+ (get milestones-completed conditions) u1) }
      {
        amount: amount,
        released-to: (get beneficiary bond),
        released-at: stacks-block-height,
        reason: reason
      }
    )
    
    (var-set total-released (+ (var-get total-released) amount))
    (ok amount)
  )
)

;; Read-only Functions

;; Check if verifier is authorized
(define-read-only (is-authorized-verifier (verifier principal))
  (default-to false (map-get? authorized-verifiers verifier))
)

;; Get bond details
(define-read-only (get-bond (bond-id (string-ascii 64)))
  (ok (map-get? surety-bonds bond-id))
)

;; Get release conditions
(define-read-only (get-release-conditions (bond-id (string-ascii 64)))
  (ok (map-get? release-conditions bond-id))
)

;; Get performance verification
(define-read-only (get-performance-verification 
  (bond-id (string-ascii 64)) 
  (month uint) 
  (year uint))
  (ok (map-get? performance-verifications { bond-id: bond-id, month: month, year: year }))
)

;; Get release history entry
(define-read-only (get-release-history (bond-id (string-ascii 64)) (release-id uint))
  (ok (map-get? release-history { bond-id: bond-id, release-id: release-id }))
)

;; Get bond statistics
(define-read-only (get-bond-stats)
  (ok {
    total-bonds: (var-get bond-count),
    total-held: (var-get total-bonds-held),
    total-released: (var-get total-released)
  })
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)

