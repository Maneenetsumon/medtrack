;; MedTrack Drug Supply Chain Tracker
;; A comprehensive system to prevent counterfeit pharmaceuticals by tracking drugs from manufacturer to patient
;; Ensures authenticity, provenance, and regulatory compliance throughout the supply chain

;; ===== CONSTANTS =====

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-DRUG-NOT-FOUND (err u101))
(define-constant ERR-BATCH-NOT-FOUND (err u102))
(define-constant ERR-INVALID-STAGE (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-EXPIRED (err u105))
(define-constant ERR-INVALID-QUANTITY (err u106))
(define-constant ERR-TRANSFER-FAILED (err u107))
(define-constant ERR-VERIFICATION-FAILED (err u108))
(define-constant ERR-INVALID-PARTICIPANT (err u109))

;; Supply chain stages
(define-constant STAGE-MANUFACTURED u0)
(define-constant STAGE-QUALITY-TESTED u1)
(define-constant STAGE-SHIPPED-TO-DISTRIBUTOR u2)
(define-constant STAGE-RECEIVED-BY-DISTRIBUTOR u3)
(define-constant STAGE-SHIPPED-TO-PHARMACY u4)
(define-constant STAGE-RECEIVED-BY-PHARMACY u5)
(define-constant STAGE-DISPENSED u6)

;; Participant roles
(define-constant ROLE-MANUFACTURER u0)
(define-constant ROLE-DISTRIBUTOR u1)
(define-constant ROLE-PHARMACY u2)
(define-constant ROLE-REGULATOR u3)

;; ===== DATA VARIABLES =====

;; Contract owner (regulatory authority)
(define-data-var contract-owner principal tx-sender)

;; Global counters
(define-data-var next-drug-id uint u1)
(define-data-var next-batch-id uint u1)
(define-data-var total-drugs-registered uint u0)
(define-data-var total-batches-created uint u0)

;; ===== DATA MAPS =====

;; Registered participants in the supply chain
(define-map participants
  principal
  {
    role: uint,
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    is-active: bool,
    registered-at: uint
  }
)

;; Drug registry - master list of approved drugs
(define-map drugs
  uint ;; drug-id
  {
    name: (string-ascii 100),
    manufacturer: principal,
    ndc-number: (string-ascii 20), ;; National Drug Code
    dosage-form: (string-ascii 50),
    strength: (string-ascii 30),
    approved-date: uint,
    expiry-months: uint, ;; months from manufacture date
    is-active: bool
  }
)

;; Drug batches - specific production runs
(define-map drug-batches
  uint ;; batch-id
  {
    drug-id: uint,
    batch-number: (string-ascii 30),
    manufacturer: principal,
    manufacture-date: uint,
    expiry-date: uint,
    quantity-produced: uint,
    quantity-remaining: uint,
    current-stage: uint,
    current-holder: principal,
    is-recalled: bool,
    quality-verified: bool
  }
)

;; Supply chain tracking - movement history
(define-map supply-chain-events
  { batch-id: uint, event-id: uint }
  {
    from-holder: principal,
    to-holder: principal,
    stage: uint,
    quantity: uint,
    timestamp: uint,
    temperature: (optional int), ;; for cold chain drugs
    verified: bool,
    notes: (string-ascii 200)
  }
)

;; Event counter for each batch
(define-map batch-event-counters uint uint)

;; Drug authenticity verification codes
(define-map verification-codes
  (string-ascii 64) ;; unique verification code
  {
    batch-id: uint,
    is-used: bool,
    verified-at: (optional uint),
    verified-by: (optional principal)
  }
)

;; ===== AUTHORIZATION FUNCTIONS =====

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

;; Check if caller is authorized participant with specific role
(define-private (is-authorized-role (role uint))
  (match (map-get? participants tx-sender)
    participant (and (is-eq (get role participant) role) (get is-active participant))
    false
  )
)

;; Check if caller is any authorized participant
(define-private (is-authorized-participant)
  (match (map-get? participants tx-sender)
    participant (get is-active participant)
    false
  )
)

;; ===== PARTICIPANT MANAGEMENT =====

;; Register a new participant (only contract owner)
(define-public (register-participant (participant principal) (role uint) (name (string-ascii 100)) (license-number (string-ascii 50)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (< role u4) ERR-INVALID-PARTICIPANT)
    (asserts! (is-none (map-get? participants participant)) ERR-ALREADY-EXISTS)
    (ok (map-set participants participant {
      role: role,
      name: name,
      license-number: license-number,
      is-active: true,
      registered-at: stacks-block-height
    }))
  )
)

;; Deactivate participant (only contract owner)
(define-public (deactivate-participant (participant principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? participants participant)
      existing-participant
        (ok (map-set participants participant (merge existing-participant { is-active: false })))
      ERR-INVALID-PARTICIPANT
    )
  )
)

;; ===== DRUG REGISTRATION =====

;; Register a new drug (only manufacturers)
(define-public (register-drug 
  (name (string-ascii 100))
  (ndc-number (string-ascii 20))
  (dosage-form (string-ascii 50))
  (strength (string-ascii 30))
  (expiry-months uint)
)
  (let ((drug-id (var-get next-drug-id)))
    (asserts! (is-authorized-role ROLE-MANUFACTURER) ERR-NOT-AUTHORIZED)
    (asserts! (> expiry-months u0) ERR-INVALID-QUANTITY)
    (ok (begin
      (map-set drugs drug-id {
        name: name,
        manufacturer: tx-sender,
        ndc-number: ndc-number,
        dosage-form: dosage-form,
        strength: strength,
        approved-date: stacks-block-height,
        expiry-months: expiry-months,
        is-active: true
      })
      (var-set next-drug-id (+ drug-id u1))
      (var-set total-drugs-registered (+ (var-get total-drugs-registered) u1))
      drug-id
    ))
  )
)

;; ===== BATCH MANAGEMENT =====

;; Create a new drug batch (only manufacturers)
(define-public (create-batch 
  (drug-id uint)
  (batch-number (string-ascii 30))
  (quantity-produced uint)
  (temperature (optional int))
)
  (let ((batch-id (var-get next-batch-id)))
    (asserts! (is-authorized-role ROLE-MANUFACTURER) ERR-NOT-AUTHORIZED)
    (asserts! (> quantity-produced u0) ERR-INVALID-QUANTITY)
    (match (map-get? drugs drug-id)
      drug-info
        (begin
          (asserts! (is-eq (get manufacturer drug-info) tx-sender) ERR-NOT-AUTHORIZED)
          (asserts! (get is-active drug-info) ERR-DRUG-NOT-FOUND)
          (let ((expiry-date (+ stacks-block-height (* (get expiry-months drug-info) u4320))))
            (ok (begin
              (map-set drug-batches batch-id {
                drug-id: drug-id,
                batch-number: batch-number,
                manufacturer: tx-sender,
                manufacture-date: stacks-block-height,
                expiry-date: expiry-date,
                quantity-produced: quantity-produced,
                quantity-remaining: quantity-produced,
                current-stage: STAGE-MANUFACTURED,
                current-holder: tx-sender,
                is-recalled: false,
                quality-verified: false
              })
              (map-set batch-event-counters batch-id u0)
              (record-supply-chain-event batch-id tx-sender tx-sender STAGE-MANUFACTURED quantity-produced temperature "Batch manufactured")
              (var-set next-batch-id (+ batch-id u1))
              (var-set total-batches-created (+ (var-get total-batches-created) u1))
              batch-id
            ))
          )
        )
      ERR-DRUG-NOT-FOUND
    )
  )
)

;; Record supply chain event
(define-private (record-supply-chain-event 
  (batch-id uint)
  (from-holder principal)
  (to-holder principal)
  (stage uint)
  (quantity uint)
  (temperature (optional int))
  (notes (string-ascii 200))
)
  (let ((event-id (default-to u0 (map-get? batch-event-counters batch-id))))
    (begin
      (map-set supply-chain-events { batch-id: batch-id, event-id: event-id } {
        from-holder: from-holder,
        to-holder: to-holder,
        stage: stage,
        quantity: quantity,
        timestamp: stacks-block-height,
        temperature: temperature,
        verified: true,
        notes: notes
      })
      (map-set batch-event-counters batch-id (+ event-id u1))
    )
  )
)

;; Transfer batch to next stage
(define-public (transfer-batch 
  (batch-id uint)
  (to-holder principal)
  (new-stage uint)
  (quantity uint)
  (temperature (optional int))
  (notes (string-ascii 200))
)
  (match (map-get? drug-batches batch-id)
    batch-info
      (begin
        (asserts! (is-authorized-participant) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get current-holder batch-info) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get is-recalled batch-info)) ERR-TRANSFER-FAILED)
        (asserts! (<= quantity (get quantity-remaining batch-info)) ERR-INVALID-QUANTITY)
        (asserts! (>= new-stage (get current-stage batch-info)) ERR-INVALID-STAGE)
        (asserts! (< stacks-block-height (get expiry-date batch-info)) ERR-EXPIRED)
        (match (map-get? participants to-holder)
          to-participant
            (begin
              (asserts! (get is-active to-participant) ERR-INVALID-PARTICIPANT)
              (ok (begin
                (map-set drug-batches batch-id (merge batch-info {
                  current-stage: new-stage,
                  current-holder: to-holder,
                  quantity-remaining: (- (get quantity-remaining batch-info) quantity)
                }))
                (record-supply-chain-event batch-id tx-sender to-holder new-stage quantity temperature notes)
                true
              ))
            )
          ERR-INVALID-PARTICIPANT
        )
      )
    ERR-BATCH-NOT-FOUND
  )
)

;; Quality verification (manufacturers and regulators)
(define-public (verify-quality (batch-id uint))
  (match (map-get? drug-batches batch-id)
    batch-info
      (begin
        (asserts! (or (is-authorized-role ROLE-MANUFACTURER) (is-authorized-role ROLE-REGULATOR)) ERR-NOT-AUTHORIZED)
        (ok (map-set drug-batches batch-id (merge batch-info { quality-verified: true })))
      )
    ERR-BATCH-NOT-FOUND
  )
)

;; Recall batch (manufacturers and regulators)
(define-public (recall-batch (batch-id uint) (reason (string-ascii 200)))
  (match (map-get? drug-batches batch-id)
    batch-info
      (begin
        (asserts! (or 
          (and (is-authorized-role ROLE-MANUFACTURER) (is-eq tx-sender (get manufacturer batch-info)))
          (is-authorized-role ROLE-REGULATOR)
        ) ERR-NOT-AUTHORIZED)
        (ok (begin
          (map-set drug-batches batch-id (merge batch-info { is-recalled: true }))
          (record-supply-chain-event batch-id tx-sender tx-sender (get current-stage batch-info) u0 none reason)
        ))
      )
    ERR-BATCH-NOT-FOUND
  )
)

;; ===== VERIFICATION FUNCTIONS =====

;; Generate verification code for batch (manufacturers)
(define-public (generate-verification-code (batch-id uint) (verification-code (string-ascii 64)))
  (begin
    (asserts! (is-authorized-role ROLE-MANUFACTURER) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? drug-batches batch-id)) ERR-BATCH-NOT-FOUND)
    (asserts! (is-none (map-get? verification-codes verification-code)) ERR-ALREADY-EXISTS)
    (ok (map-set verification-codes verification-code {
      batch-id: batch-id,
      is-used: false,
      verified-at: none,
      verified-by: none
    }))
  )
)

;; Verify authenticity using verification code (anyone)
(define-public (verify-authenticity (verification-code (string-ascii 64)))
  (match (map-get? verification-codes verification-code)
    code-info
      (if (get is-used code-info)
        ERR-VERIFICATION-FAILED
        (ok (begin
          (map-set verification-codes verification-code (merge code-info {
            is-used: true,
            verified-at: (some stacks-block-height),
            verified-by: (some tx-sender)
          }))
          (get batch-id code-info)
        ))
      )
    ERR-VERIFICATION-FAILED
  )
)

;; ===== READ-ONLY FUNCTIONS =====

;; Get participant info
(define-read-only (get-participant (participant principal))
  (map-get? participants participant)
)

;; Get drug info
(define-read-only (get-drug (drug-id uint))
  (map-get? drugs drug-id)
)

;; Get batch info
(define-read-only (get-batch (batch-id uint))
  (map-get? drug-batches batch-id)
)

;; Get supply chain event
(define-read-only (get-supply-chain-event (batch-id uint) (event-id uint))
  (map-get? supply-chain-events { batch-id: batch-id, event-id: event-id })
)

;; Get batch event count
(define-read-only (get-batch-event-count (batch-id uint))
  (default-to u0 (map-get? batch-event-counters batch-id))
)

;; Get verification code info
(define-read-only (get-verification-code-info (verification-code (string-ascii 64)))
  (map-get? verification-codes verification-code)
)

;; Check if batch is expired
(define-read-only (is-batch-expired (batch-id uint))
  (match (map-get? drug-batches batch-id)
    batch-info (> stacks-block-height (get expiry-date batch-info))
    true
  )
)

;; Get contract stats
(define-read-only (get-contract-stats)
  {
    total-drugs-registered: (var-get total-drugs-registered),
    total-batches-created: (var-get total-batches-created),
    next-drug-id: (var-get next-drug-id),
    next-batch-id: (var-get next-batch-id)
  }
)

