;; Irradiance Oracle Contract
;; Satellite/GHI sensors for expected yield modeling

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-INVALID-DATA (err u101))
(define-constant ERR-LOCATION-NOT-FOUND (err u102))
(define-constant ERR-ORACLE-NOT-AUTHORIZED (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-INVALID-TIMESTAMP (err u105))

;; Precision constant (multiply by 1000 for 3 decimal places)
(define-constant PRECISION u1000)

;; Data Variables
(define-data-var oracle-count uint u0)

;; Data Maps

;; Authorized oracle operators
(define-map authorized-oracles principal bool)

;; Irradiance measurements: location-id + timestamp => data
(define-map irradiance-data
  { location-id: (string-ascii 64), timestamp: uint }
  {
    ghi: uint,              ;; Global Horizontal Irradiance (W/m^2) * PRECISION
    dni: uint,              ;; Direct Normal Irradiance (W/m^2) * PRECISION
    dhi: uint,              ;; Diffuse Horizontal Irradiance (W/m^2) * PRECISION
    temperature: int,       ;; Temperature in Celsius * PRECISION
    submitted-by: principal,
    stacks-block-height: uint
  }
)

;; Location metadata
(define-map location-info
  (string-ascii 64)
  {
    latitude: int,          ;; Latitude * PRECISION
    longitude: int,         ;; Longitude * PRECISION
    altitude: uint,         ;; Altitude in meters
    system-capacity: uint,  ;; System capacity in watts
    active: bool
  }
)

;; Historical average irradiance by location (monthly)
(define-map monthly-average
  { location-id: (string-ascii 64), month: uint, year: uint }
  {
    avg-ghi: uint,
    avg-dni: uint,
    avg-dhi: uint,
    data-points: uint
  }
)

;; Expected energy calculations
(define-map expected-energy
  { location-id: (string-ascii 64), timestamp: uint }
  {
    expected-kwh: uint,     ;; Expected energy in kWh * PRECISION
    calculation-basis: uint, ;; GHI value used
    efficiency-factor: uint  ;; System efficiency * PRECISION (e.g., 850 = 85%)
  }
)

;; Private Functions

;; Validate timestamp is not in future
(define-private (is-valid-timestamp (timestamp uint))
  (<= timestamp stacks-block-height)
)

;; Validate irradiance values are in reasonable range
(define-private (is-valid-irradiance (ghi uint) (dni uint) (dhi uint))
  (and
    (<= ghi u1500000)  ;; Max 1500 W/m^2 * PRECISION
    (<= dni u1200000)
    (<= dhi u500000)
    (>= ghi (+ dni dhi))  ;; GHI should be >= DNI + DHI
  )
)

;; Validate temperature is in reasonable range (-50 to 60 Celsius)
(define-private (is-valid-temperature (temp int))
  (and
    (>= temp -50000)
    (<= temp 60000)
  )
)

;; Calculate expected energy output
(define-private (calculate-expected-energy 
  (ghi uint) 
  (system-capacity uint) 
  (hours uint) 
  (efficiency uint))
  ;; Formula: (GHI / 1000) * system-capacity * hours * efficiency / 1000000
  ;; GHI is in W/m^2, convert to kW/m^2 by dividing by 1000
  ;; Result in kWh * PRECISION
  (/ (* (* (* ghi system-capacity) hours) efficiency) u1000000000)
)

;; Public Functions

;; Initialize contract owner as authorized oracle
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-oracles CONTRACT-OWNER true)
    (ok true)
  )
)

;; Add authorized oracle operator
(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? authorized-oracles oracle)) ERR-ALREADY-EXISTS)
    (map-set authorized-oracles oracle true)
    (var-set oracle-count (+ (var-get oracle-count) u1))
    (ok true)
  )
)

;; Remove oracle authorization
(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-some (map-get? authorized-oracles oracle)) ERR-ORACLE-NOT-AUTHORIZED)
    (map-delete authorized-oracles oracle)
    (var-set oracle-count (- (var-get oracle-count) u1))
    (ok true)
  )
)

;; Register a new location
(define-public (register-location
  (location-id (string-ascii 64))
  (lat int)
  (lon int)
  (alt uint)
  (capacity uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? location-info location-id)) ERR-ALREADY-EXISTS)
    (map-set location-info location-id {
      latitude: lat,
      longitude: lon,
      altitude: alt,
      system-capacity: capacity,
      active: true
    })
    (ok true)
  )
)

;; Submit irradiance measurement
(define-public (submit-irradiance
  (location-id (string-ascii 64))
  (timestamp uint)
  (ghi uint)
  (dni uint)
  (dhi uint)
  (temp int))
  (let
    (
      (location (unwrap! (map-get? location-info location-id) ERR-LOCATION-NOT-FOUND))
    )
    (asserts! (default-to false (map-get? authorized-oracles tx-sender)) ERR-ORACLE-NOT-AUTHORIZED)
    (asserts! (is-valid-timestamp timestamp) ERR-INVALID-TIMESTAMP)
    (asserts! (is-valid-irradiance ghi dni dhi) ERR-INVALID-DATA)
    (asserts! (is-valid-temperature temp) ERR-INVALID-DATA)
    (asserts! (get active location) ERR-LOCATION-NOT-FOUND)
    
    ;; Store irradiance data
    (map-set irradiance-data
      { location-id: location-id, timestamp: timestamp }
      {
        ghi: ghi,
        dni: dni,
        dhi: dhi,
        temperature: temp,
        submitted-by: tx-sender,
        stacks-block-height: stacks-block-height
      }
    )
    
    ;; Calculate and store expected energy (assuming 24 hours, 85% efficiency)
    (let
      (
        (expected (calculate-expected-energy ghi (get system-capacity location) u24 u850))
      )
      (map-set expected-energy
        { location-id: location-id, timestamp: timestamp }
        {
          expected-kwh: expected,
          calculation-basis: ghi,
          efficiency-factor: u850
        }
      )
    )
    
    (ok true)
  )
)

;; Submit monthly average data
(define-public (submit-monthly-average
  (location-id (string-ascii 64))
  (month uint)
  (year uint)
  (avg-ghi uint)
  (avg-dni uint)
  (avg-dhi uint)
  (data-points uint))
  (begin
    (asserts! (default-to false (map-get? authorized-oracles tx-sender)) ERR-ORACLE-NOT-AUTHORIZED)
    (asserts! (and (>= month u1) (<= month u12)) ERR-INVALID-DATA)
    (asserts! (> data-points u0) ERR-INVALID-DATA)
    
    (map-set monthly-average
      { location-id: location-id, month: month, year: year }
      {
        avg-ghi: avg-ghi,
        avg-dni: avg-dni,
        avg-dhi: avg-dhi,
        data-points: data-points
      }
    )
    (ok true)
  )
)

;; Deactivate a location
(define-public (deactivate-location (location-id (string-ascii 64)))
  (let
    (
      (location (unwrap! (map-get? location-info location-id) ERR-LOCATION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set location-info location-id (merge location { active: false }))
    (ok true)
  )
)

;; Read-only Functions

;; Check if oracle is authorized
(define-read-only (is-authorized-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

;; Get oracle count
(define-read-only (get-oracle-count)
  (ok (var-get oracle-count))
)

;; Get irradiance data for location and timestamp
(define-read-only (get-irradiance-data (location-id (string-ascii 64)) (timestamp uint))
  (ok (map-get? irradiance-data { location-id: location-id, timestamp: timestamp }))
)

;; Get location info
(define-read-only (get-location-info (location-id (string-ascii 64)))
  (ok (map-get? location-info location-id))
)

;; Get monthly average
(define-read-only (get-monthly-average (location-id (string-ascii 64)) (month uint) (year uint))
  (ok (map-get? monthly-average { location-id: location-id, month: month, year: year }))
)

;; Get expected energy
(define-read-only (get-expected-energy (location-id (string-ascii 64)) (timestamp uint))
  (ok (map-get? expected-energy { location-id: location-id, timestamp: timestamp }))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok CONTRACT-OWNER)
)

