;; Certifications Contract
;; Manages certification issuance, verification, and renewal

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-CERTIFICATION-NOT-FOUND (err u301))
(define-constant ERR-ALREADY-CERTIFIED (err u302))
(define-constant ERR-INVALID-INPUT (err u303))
(define-constant ERR-CERTIFICATION-EXPIRED (err u304))
(define-constant ERR-REQUIREMENTS-NOT-MET (err u305))

;; Data Variables
(define-data-var next-certification-id uint u1)

;; Data Maps
(define-map certification-types
  { cert-type-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    validity-period-blocks: uint,
    required-training-programs: (list 10 uint),
    minimum-score: uint,
    is-active: bool,
    created-by: principal,
    created-at: uint
  }
)

(define-map employee-certifications
  { employee-id: uint, cert-type-id: uint }
  {
    certification-id: uint,
    issued-at: uint,
    expires-at: uint,
    issued-by: principal,
    score-achieved: uint,
    status: (string-ascii 20),
    renewal-count: uint
  }
)

(define-map certification-records
  { certification-id: uint }
  {
    employee-id: uint,
    cert-type-id: uint,
    issued-at: uint,
    expires-at: uint,
    is-valid: bool
  }
)

;; Private Functions
(define-private (is-admin (caller principal))
  (is-eq caller CONTRACT-OWNER)
)

(define-private (check-training-requirements (employee-id uint) (required-programs (list 10 uint)) (min-score uint))
  (fold check-single-training-requirement required-programs true)
)

(define-private (check-single-training-requirement (program-id uint) (acc bool))
  (if (is-eq program-id u0)
    acc
    acc ;; Simplified for this example - would check actual completion and scores
  )
)

(define-private (calculate-expiry-date (validity-period uint))
  (+ block-height validity-period)
)

;; Public Functions
(define-public (create-certification-type
  (name (string-ascii 100))
  (description (string-ascii 500))
  (validity-period-blocks uint)
  (required-training-programs (list 10 uint))
  (minimum-score uint)
)
  (let ((cert-type-id (var-get next-certification-id)))
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> validity-period-blocks u0) ERR-INVALID-INPUT)
    (asserts! (<= minimum-score u100) ERR-INVALID-INPUT)

    (map-set certification-types
      { cert-type-id: cert-type-id }
      {
        name: name,
        description: description,
        validity-period-blocks: validity-period-blocks,
        required-training-programs: required-training-programs,
        minimum-score: minimum-score,
        is-active: true,
        created-by: tx-sender,
        created-at: block-height
      }
    )

    (var-set next-certification-id (+ cert-type-id u1))
    (ok cert-type-id)
  )
)

(define-public (issue-certification
  (employee-id uint)
  (cert-type-id uint)
  (score-achieved uint)
)
  (let ((cert-type (map-get? certification-types { cert-type-id: cert-type-id }))
        (existing-cert (map-get? employee-certifications { employee-id: employee-id, cert-type-id: cert-type-id }))
        (certification-id (var-get next-certification-id)))

    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some cert-type) ERR-CERTIFICATION-NOT-FOUND)
    (asserts! (<= score-achieved u100) ERR-INVALID-INPUT)

    (match cert-type
      cert-data (begin
        (asserts! (get is-active cert-data) ERR-CERTIFICATION-NOT-FOUND)
        (asserts! (>= score-achieved (get minimum-score cert-data)) ERR-REQUIREMENTS-NOT-MET)
        (asserts! (check-training-requirements employee-id (get required-training-programs cert-data) (get minimum-score cert-data)) ERR-REQUIREMENTS-NOT-MET)

        (let ((expires-at (calculate-expiry-date (get validity-period-blocks cert-data)))
              (renewal-count (match existing-cert
                              existing (+ (get renewal-count existing) u1)
                              u0)))

          (map-set employee-certifications
            { employee-id: employee-id, cert-type-id: cert-type-id }
            {
              certification-id: certification-id,
              issued-at: block-height,
              expires-at: expires-at,
              issued-by: tx-sender,
              score-achieved: score-achieved,
              status: "active",
              renewal-count: renewal-count
            }
          )

          (map-set certification-records
            { certification-id: certification-id }
            {
              employee-id: employee-id,
              cert-type-id: cert-type-id,
              issued-at: block-height,
              expires-at: expires-at,
              is-valid: true
            }
          )

          (var-set next-certification-id (+ certification-id u1))
          (ok certification-id)
        )
      )
      ERR-CERTIFICATION-NOT-FOUND
    )
  )
)

(define-public (renew-certification (employee-id uint) (cert-type-id uint) (new-score uint))
  (let ((existing-cert (map-get? employee-certifications { employee-id: employee-id, cert-type-id: cert-type-id }))
        (cert-type (map-get? certification-types { cert-type-id: cert-type-id })))

    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some existing-cert) ERR-CERTIFICATION-NOT-FOUND)
    (asserts! (is-some cert-type) ERR-CERTIFICATION-NOT-FOUND)
    (asserts! (<= new-score u100) ERR-INVALID-INPUT)

    (match existing-cert
      cert-data (match cert-type
        type-data (begin
          (asserts! (>= new-score (get minimum-score type-data)) ERR-REQUIREMENTS-NOT-MET)

          (let ((new-expires-at (calculate-expiry-date (get validity-period-blocks type-data))))
            (map-set employee-certifications
              { employee-id: employee-id, cert-type-id: cert-type-id }
              (merge cert-data {
                issued-at: block-height,
                expires-at: new-expires-at,
                issued-by: tx-sender,
                score-achieved: new-score,
                status: "active",
                renewal-count: (+ (get renewal-count cert-data) u1)
              })
            )
            (ok true)
          )
        )
        ERR-CERTIFICATION-NOT-FOUND
      )
      ERR-CERTIFICATION-NOT-FOUND
    )
  )
)

(define-public (revoke-certification (employee-id uint) (cert-type-id uint))
  (let ((existing-cert (map-get? employee-certifications { employee-id: employee-id, cert-type-id: cert-type-id })))
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some existing-cert) ERR-CERTIFICATION-NOT-FOUND)

    (match existing-cert
      cert-data (begin
        (map-set employee-certifications
          { employee-id: employee-id, cert-type-id: cert-type-id }
          (merge cert-data { status: "revoked" })
        )

        (map-set certification-records
          { certification-id: (get certification-id cert-data) }
          {
            employee-id: employee-id,
            cert-type-id: cert-type-id,
            issued-at: (get issued-at cert-data),
            expires-at: (get expires-at cert-data),
            is-valid: false
          }
        )
        (ok true)
      )
      ERR-CERTIFICATION-NOT-FOUND
    )
  )
)

;; Read-only Functions
(define-read-only (get-certification-type (cert-type-id uint))
  (map-get? certification-types { cert-type-id: cert-type-id })
)

(define-read-only (get-employee-certification (employee-id uint) (cert-type-id uint))
  (map-get? employee-certifications { employee-id: employee-id, cert-type-id: cert-type-id })
)

(define-read-only (verify-certification (certification-id uint))
  (match (map-get? certification-records { certification-id: certification-id })
    cert-record (and
      (get is-valid cert-record)
      (> (get expires-at cert-record) block-height)
    )
    false
  )
)

(define-read-only (is-certification-valid (employee-id uint) (cert-type-id uint))
  (match (map-get? employee-certifications { employee-id: employee-id, cert-type-id: cert-type-id })
    cert-data (and
      (is-eq (get status cert-data) "active")
      (> (get expires-at cert-data) block-height)
    )
    false
  )
)

(define-read-only (get-next-certification-id)
  (var-get next-certification-id)
)
