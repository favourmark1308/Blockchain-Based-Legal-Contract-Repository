(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-input (err u105))

(define-data-var contract-id-nonce uint u0)

(define-map contracts
  { contract-id: uint }
  {
    contract-type: (string-ascii 20),
    title: (string-ascii 100),
    content-hash: (buff 32),
    creator: principal,
    parties: (list 10 principal),
    status: (string-ascii 20),
    created-at: uint,
    executed-at: (optional uint),
    witness: (optional principal)
  }
)

(define-map contract-signatures
  { contract-id: uint, signer: principal }
  { signed-at: uint, signature-hash: (buff 32) }
)

(define-map user-contracts
  { user: principal }
  { contract-ids: (list 100 uint) }
)

(define-map contract-metadata
  { contract-id: uint }
  {
    jurisdiction: (string-ascii 50),
    expiry-date: (optional uint),
    amendment-count: uint,
    is-public: bool
  }
)

(define-read-only (get-contract (contract-id uint))
  (map-get? contracts { contract-id: contract-id })
)

(define-read-only (get-contract-signature (contract-id uint) (signer principal))
  (map-get? contract-signatures { contract-id: contract-id, signer: signer })
)

(define-read-only (get-user-contracts (user principal))
  (default-to { contract-ids: (list) } (map-get? user-contracts { user: user }))
)

(define-read-only (get-contract-metadata (contract-id uint))
  (map-get? contract-metadata { contract-id: contract-id })
)

(define-read-only (get-next-contract-id)
  (+ (var-get contract-id-nonce) u1)
)

(define-read-only (is-party-to-contract (contract-id uint) (party principal))
  (match (get-contract contract-id)
    contract-data
    (or 
      (is-eq (get creator contract-data) party)
      (is-some (index-of (get parties contract-data) party))
    )
    false
  )
)

(define-read-only (get-contract-parties-count (contract-id uint))
  (match (get-contract contract-id)
    contract-data (len (get parties contract-data))
    u0
  )
)

(define-read-only (get-signatures-count (contract-id uint))
  (match (get-contract contract-id)
    contract-data
    (fold count-signatures (get parties contract-data) u0)
    u0
  )
)

(define-private (count-signatures (party principal) (acc uint))
  (if (is-some (map-get? contract-signatures { contract-id: (var-get contract-id-nonce), signer: party }))
    (+ acc u1)
    acc
  )
)

(define-private (add-contract-to-user (user principal) (contract-id uint))
  (let ((current-contracts (get contract-ids (get-user-contracts user))))
    (ok (map-set user-contracts
      { user: user }
      { contract-ids: (unwrap! (as-max-len? (append current-contracts contract-id) u100) (err u999)) }
    ))
  )
)

(define-private (add-contract-to-all-parties (parties (list 10 principal)) (contract-id uint))
  (fold add-contract-to-party parties (ok contract-id))
)

(define-private (add-contract-to-party (party principal) (result (response uint uint)))
  (match result
    success (match (add-contract-to-user party success)
      s (ok success)
      e (err u999)
    )
    err (err err)
  )
)

(define-public (create-contract 
  (contract-type (string-ascii 20))
  (title (string-ascii 100))
  (content-hash (buff 32))
  (parties (list 10 principal))
  (jurisdiction (string-ascii 50))
  (expiry-date (optional uint))
  (is-public bool)
)
  (let ((new-contract-id (+ (var-get contract-id-nonce) u1)))
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> (len parties) u0) err-invalid-input)
    (asserts! (is-none (get-contract new-contract-id)) err-already-exists)
    
    (map-set contracts
      { contract-id: new-contract-id }
      {
        contract-type: contract-type,
        title: title,
        content-hash: content-hash,
        creator: tx-sender,
        parties: parties,
        status: "pending",
        created-at: stacks-block-height,
        executed-at: none,
        witness: none
      }
    )
    
    (map-set contract-metadata
      { contract-id: new-contract-id }
      {
        jurisdiction: jurisdiction,
        expiry-date: expiry-date,
        amendment-count: u0,
        is-public: is-public
      }
    )
    
    (try! (add-contract-to-user tx-sender new-contract-id))
    (try! (add-contract-to-all-parties parties new-contract-id))
    (var-set contract-id-nonce new-contract-id)
    (ok new-contract-id)
  )
)
(define-public (sign-contract (contract-id uint) (signature-hash (buff 32)))
  (let ((contract-data (unwrap! (get-contract contract-id) err-not-found)))
    (asserts! (is-party-to-contract contract-id tx-sender) err-unauthorized)
    (asserts! (is-eq (get status contract-data) "pending") err-invalid-status)
    (asserts! (is-none (get-contract-signature contract-id tx-sender)) err-already-exists)
    
    (map-set contract-signatures
      { contract-id: contract-id, signer: tx-sender }
      { signed-at: stacks-block-height, signature-hash: signature-hash }
    )
    (ok true)
  )
)

(define-public (execute-contract (contract-id uint))
  (let ((contract-data (unwrap! (get-contract contract-id) err-not-found)))
    (asserts! (is-party-to-contract contract-id tx-sender) err-unauthorized)
    (asserts! (is-eq (get status contract-data) "pending") err-invalid-status)
    
    (map-set contracts
      { contract-id: contract-id }
      (merge contract-data { 
        status: "executed", 
        executed-at: (some stacks-block-height) 
      })
    )
    (ok true)
  )
)

(define-public (add-witness (contract-id uint) (witness principal))
  (let ((contract-data (unwrap! (get-contract contract-id) err-not-found)))
    (asserts! (is-eq tx-sender (get creator contract-data)) err-unauthorized)
    (asserts! (is-eq (get status contract-data) "pending") err-invalid-status)
    
    (map-set contracts
      { contract-id: contract-id }
      (merge contract-data { witness: (some witness) })
    )
    (ok true)
  )
)

(define-public (revoke-contract (contract-id uint))
  (let ((contract-data (unwrap! (get-contract contract-id) err-not-found)))
    (asserts! (is-eq tx-sender (get creator contract-data)) err-unauthorized)
    (asserts! (is-eq (get status contract-data) "pending") err-invalid-status)
    
    (map-set contracts
      { contract-id: contract-id }
      (merge contract-data { status: "revoked" })
    )
    (ok true)
  )
)

(define-public (amend-contract (contract-id uint) (new-content-hash (buff 32)))
  (let (
    (contract-data (unwrap! (get-contract contract-id) err-not-found))
    (metadata (unwrap! (get-contract-metadata contract-id) err-not-found))
  )
    (asserts! (is-eq tx-sender (get creator contract-data)) err-unauthorized)
    (asserts! (is-eq (get status contract-data) "pending") err-invalid-status)
    
    (map-set contracts
      { contract-id: contract-id }
      (merge contract-data { content-hash: new-content-hash })
    )
    
    (map-set contract-metadata
      { contract-id: contract-id }
      (merge metadata { amendment-count: (+ (get amendment-count metadata) u1) })
    )
    (ok true)
  )
)
