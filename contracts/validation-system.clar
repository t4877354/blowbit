;; Blowbit Validation System Contract
;; Community-driven report verification and investigation management

(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-INVALID-INPUT (err u400))
(define-constant ERR-ALREADY-EXISTS (err u409))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))

(define-constant TIER-COMMUNITY u1)
(define-constant TIER-EXPERT u2)
(define-constant TIER-PROFESSIONAL u3)

(define-data-var next-investigation-id uint u1)
(define-data-var validation-admin principal tx-sender)
(define-data-var expert-validation-fee uint u500000)

(define-map investigations
  { investigation-id: uint }
  {
    report-id: uint,
    lead-investigator: (optional principal),
    status: uint,
    start-timestamp: uint
  }
)

(define-map expert-validators
  { validator: principal }
  {
    specialization: (string-ascii 100),
    tier-level: uint,
    validation-count: uint,
    stake-amount: uint,
    is-verified: bool
  }
)

;; Start investigation for validated report
(define-public (start-investigation (report-id uint))
  (let
    (
      (investigation-id (var-get next-investigation-id))
      (current-timestamp (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-INPUT))
    )
    (asserts! (is-eq tx-sender (var-get validation-admin)) ERR-UNAUTHORIZED)
    
    (map-set investigations
      { investigation-id: investigation-id }
      {
        report-id: report-id,
        lead-investigator: none,
        status: u1,
        start-timestamp: current-timestamp
      }
    )
    
    (var-set next-investigation-id (+ investigation-id u1))
    
    (ok investigation-id)
  )
)

;; Register expert validator
(define-public (register-expert-validator (specialization (string-ascii 100)) (tier-level uint) (stake-amount uint))
  (let
    (
      (minimum-stake (if (is-eq tier-level TIER-COMMUNITY) u1000000
                       (if (is-eq tier-level TIER-EXPERT) u5000000 u20000000)))
    )
    (asserts! (and (>= tier-level TIER-COMMUNITY) (<= tier-level TIER-PROFESSIONAL)) ERR-INVALID-INPUT)
    (asserts! (>= stake-amount minimum-stake) ERR-INSUFFICIENT-FUNDS)
    (asserts! (is-none (map-get? expert-validators { validator: tx-sender })) ERR-ALREADY-EXISTS)
    
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    (map-set expert-validators
      { validator: tx-sender }
      {
        specialization: specialization,
        tier-level: tier-level,
        validation-count: u0,
        stake-amount: stake-amount,
        is-verified: false
      }
    )
    
    (ok true)
  )
)

;; Submit expert validation
(define-public (submit-expert-validation (report-id uint) (validation-decision bool))
  (let
    (
      (expert-data (unwrap! (map-get? expert-validators { validator: tx-sender }) ERR-UNAUTHORIZED))
    )
    (asserts! (get is-verified expert-data) ERR-UNAUTHORIZED)
    
    (try! (stx-transfer? (var-get expert-validation-fee) tx-sender (as-contract tx-sender)))
    
    (map-set expert-validators
      { validator: tx-sender }
      (merge expert-data {
        validation-count: (+ (get validation-count expert-data) u1)
      })
    )
    
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-investigation-info (investigation-id uint))
  (map-get? investigations { investigation-id: investigation-id })
)

(define-read-only (get-expert-validator-info (validator principal))
  (map-get? expert-validators { validator: validator })
)

(define-read-only (get-total-investigations)
  (- (var-get next-investigation-id) u1)
)

;; Admin functions
(define-public (verify-expert-validator (validator principal) (verified bool))
  (let
    (
      (expert-data (unwrap! (map-get? expert-validators { validator: validator }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (var-get validation-admin)) ERR-UNAUTHORIZED)
    
    (map-set expert-validators
      { validator: validator }
      (merge expert-data { is-verified: verified })
    )
    
    (ok true)
  )
)
