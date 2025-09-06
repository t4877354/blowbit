;; Blowbit Submission Engine Contract
;; Anonymous whistleblower report submission system

(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-INVALID-INPUT (err u400))
(define-constant ERR-ALREADY-EXISTS (err u409))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))

(define-constant STATUS-PENDING u0)
(define-constant STATUS-VALIDATED u2)

(define-data-var next-report-id uint u1)
(define-data-var submission-fee uint u1000000)
(define-data-var reward-pool uint u0)
(define-data-var validation-threshold uint u3)

(define-map reports
  { report-id: uint }
  {
    submitter-hash: (buff 32),
    category: (string-ascii 50),
    evidence-hash: (buff 32),
    severity-level: uint,
    submission-timestamp: uint,
    status: uint,
    validation-count: uint,
    reward-claimed: bool
  }
)

(define-map validators
  { validator: principal }
  {
    stake-amount: uint,
    is-active: bool
  }
)

;; Submit anonymous whistleblower report
(define-public (submit-report 
  (submitter-hash (buff 32))
  (category (string-ascii 50))
  (evidence-hash (buff 32))
  (severity-level uint)
)
  (let
    (
      (report-id (var-get next-report-id))
      (current-timestamp (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-INPUT))
    )
    (asserts! (and (>= severity-level u1) (<= severity-level u10)) ERR-INVALID-INPUT)
    
    (try! (stx-transfer? (var-get submission-fee) tx-sender (as-contract tx-sender)))
    
    (map-set reports 
      { report-id: report-id }
      {
        submitter-hash: submitter-hash,
        category: category,
        evidence-hash: evidence-hash,
        severity-level: severity-level,
        submission-timestamp: current-timestamp,
        status: STATUS-PENDING,
        validation-count: u0,
        reward-claimed: false
      }
    )
    
    (var-set next-report-id (+ report-id u1))
    (var-set reward-pool (+ (var-get reward-pool) (var-get submission-fee)))
    
    (ok report-id)
  )
)

;; Register as a validator
(define-public (register-validator (stake-amount uint))
  (begin
    (asserts! (>= stake-amount u5000000) ERR-INSUFFICIENT-FUNDS)
    (asserts! (is-none (map-get? validators { validator: tx-sender })) ERR-ALREADY-EXISTS)
    
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    (map-set validators
      { validator: tx-sender }
      {
        stake-amount: stake-amount,
        is-active: true
      }
    )
    
    (ok true)
  )
)

;; Validate a report
(define-public (validate-report (report-id uint) (validation-decision bool))
  (let
    (
      (report (unwrap! (map-get? reports { report-id: report-id }) ERR-NOT-FOUND))
      (validator-data (unwrap! (map-get? validators { validator: tx-sender }) ERR-UNAUTHORIZED))
    )
    (asserts! (get is-active validator-data) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status report) STATUS-PENDING) ERR-INVALID-INPUT)
    
    (let
      (
        (new-validation-count (if validation-decision (+ (get validation-count report) u1) (get validation-count report)))
      )
      (map-set reports
        { report-id: report-id }
        (merge report {
          validation-count: new-validation-count,
          status: (if (>= new-validation-count (var-get validation-threshold)) STATUS-VALIDATED STATUS-PENDING)
        })
      )
    )
    
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-report-info (report-id uint))
  (map-get? reports { report-id: report-id })
)

(define-read-only (get-validator-info (validator principal))
  (map-get? validators { validator: validator })
)

(define-read-only (get-total-reports)
  (- (var-get next-report-id) u1)
)
