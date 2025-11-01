(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-input (err u105))
(define-constant err-escrow-not-found (err u200))
(define-constant err-insufficient-balance (err u201))
(define-constant err-escrow-already-exists (err u202))
(define-constant err-unauthorized-release (err u203))
(define-constant err-escrow-already-released (err u204))

(define-constant err-renewal-not-found (err u400))
(define-constant err-renewal-already-exists (err u401))
(define-constant err-invalid-renewal-terms (err u402))
(define-constant err-renewal-window-closed (err u403))
(define-constant err-renewal-already-processed (err u404))
(define-constant err-contract-expired (err u405))

(define-constant err-dispute-not-found (err u300))
(define-constant err-dispute-already-exists (err u301))
(define-constant err-already-voted (err u302))
(define-constant err-dispute-closed (err u303))
(define-constant err-voting-period-ended (err u304))

(define-data-var dispute-id-nonce uint u0)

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



(define-map escrow-deposits
  { contract-id: uint }
  {
    depositor: principal,
    beneficiary: principal,
    amount: uint,
    is-released: bool,
    deposited-at: uint
  }
)

(define-map depositor-balances
  { depositor: principal }
  { total-deposited: uint, total-released: uint }
)

(define-read-only (get-escrow-deposit (contract-id uint))
  (map-get? escrow-deposits { contract-id: contract-id })
)

(define-read-only (get-depositor-balance (depositor principal))
  (default-to { total-deposited: u0, total-released: u0 } 
    (map-get? depositor-balances { depositor: depositor }))
)

(define-read-only (is-escrow-active (contract-id uint))
  (match (get-escrow-deposit contract-id)
    deposit (not (get is-released deposit))
    false
  )
)

(define-private (update-depositor-balance (depositor principal) (amount uint) (is-release bool))
  (let ((current-balance (get-depositor-balance depositor)))
    (if is-release
      (map-set depositor-balances
        { depositor: depositor }
        (merge current-balance { total-released: (+ (get total-released current-balance) amount) })
      )
      (map-set depositor-balances
        { depositor: depositor }
        (merge current-balance { total-deposited: (+ (get total-deposited current-balance) amount) })
      )
    )
  )
)

(define-public (create-escrow (contract-id uint) (beneficiary principal) (amount uint))
  (begin
    (asserts! (> amount u0) err-insufficient-balance)
    (asserts! (is-none (get-escrow-deposit contract-id)) err-escrow-already-exists)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set escrow-deposits
      { contract-id: contract-id }
      {
        depositor: tx-sender,
        beneficiary: beneficiary,
        amount: amount,
        is-released: false,
        deposited-at: stacks-block-height
      }
    )
    
    (update-depositor-balance tx-sender amount false)
    (ok true)
  )
)

(define-public (release-escrow (contract-id uint))
  (let ((deposit (unwrap! (get-escrow-deposit contract-id) err-escrow-not-found)))
    (asserts! (not (get is-released deposit)) err-escrow-already-released)
    (asserts! (or (is-eq tx-sender (get depositor deposit)) 
                  (is-eq tx-sender (get beneficiary deposit))) err-unauthorized-release)
    
    (try! (as-contract (stx-transfer? (get amount deposit) tx-sender (get beneficiary deposit))))
    
    (map-set escrow-deposits
      { contract-id: contract-id }
      (merge deposit { is-released: true })
    )
    
    (update-depositor-balance (get depositor deposit) (get amount deposit) true)
    (ok (get amount deposit))
  )
)

(define-data-var renewal-id-nonce uint u0)

(define-map contract-renewals
  { contract-id: uint }
  {
    renewal-period: uint,
    renewal-window: uint,
    auto-renew: bool,
    max-renewals: uint,
    current-renewals: uint,
    next-renewal-date: uint,
    renewal-fee: uint,
    is-active: bool
  }
)

(define-map renewal-history
  { contract-id: uint, renewal-count: uint }
  {
    renewed-at: uint,
    renewed-by: principal,
    previous-terms: (buff 32),
    new-terms: (buff 32)
  }
)

(define-map pending-renewals
  { contract-id: uint }
  {
    initiated-by: principal,
    proposed-terms: (buff 32),
    proposed-at: uint,
    status: (string-ascii 10)
  }
)

(define-read-only (get-renewal-info (contract-id uint))
  (map-get? contract-renewals { contract-id: contract-id })
)

(define-read-only (get-renewal-history (contract-id uint) (renewal-count uint))
  (map-get? renewal-history { contract-id: contract-id, renewal-count: renewal-count })
)

(define-read-only (is-in-renewal-window (contract-id uint))
  (match (get-renewal-info contract-id)
    renewal-info
    (and
      (get is-active renewal-info)
      (>= stacks-block-height (- (get next-renewal-date renewal-info) (get renewal-window renewal-info)))
      (<= stacks-block-height (get next-renewal-date renewal-info))
    )
    false
  )
)

(define-read-only (is-contract-expired (contract-id uint))
  (match (get-renewal-info contract-id)
    renewal-info
    (and
      (get is-active renewal-info)
      (> stacks-block-height (get next-renewal-date renewal-info))
    )
    false
  )
)

(define-public (setup-renewal (contract-id uint) (renewal-period uint) (renewal-window uint) (auto-renew bool) (max-renewals uint) (renewal-fee uint))
  (begin
    (asserts! (is-none (get-renewal-info contract-id)) err-renewal-already-exists)
    (asserts! (> renewal-period u0) err-invalid-renewal-terms)
    (asserts! (< renewal-window renewal-period) err-invalid-renewal-terms)
    
    (map-set contract-renewals
      { contract-id: contract-id }
      {
        renewal-period: renewal-period,
        renewal-window: renewal-window,
        auto-renew: auto-renew,
        max-renewals: max-renewals,
        current-renewals: u0,
        next-renewal-date: (+ stacks-block-height renewal-period),
        renewal-fee: renewal-fee,
        is-active: true
      }
    )
    (ok contract-id)
  )
)

(define-public (renew-contract (contract-id uint) (new-terms (buff 32)))
  (let ((renewal-info (unwrap! (get-renewal-info contract-id) err-renewal-not-found)))
    (asserts! (is-in-renewal-window contract-id) err-renewal-window-closed)
    (asserts! (< (get current-renewals renewal-info) (get max-renewals renewal-info)) err-invalid-renewal-terms)
    
    (if (> (get renewal-fee renewal-info) u0)
      (try! (stx-transfer? (get renewal-fee renewal-info) tx-sender (as-contract tx-sender)))
      true
    )
    
    (map-set renewal-history
      { contract-id: contract-id, renewal-count: (+ (get current-renewals renewal-info) u1) }
      {
        renewed-at: stacks-block-height,
        renewed-by: tx-sender,
        previous-terms: 0x00,
        new-terms: new-terms
      }
    )
    
    (map-set contract-renewals
      { contract-id: contract-id }
      (merge renewal-info {
        current-renewals: (+ (get current-renewals renewal-info) u1),
        next-renewal-date: (+ stacks-block-height (get renewal-period renewal-info))
      })
    )
    (ok true)
  )
)


(define-map contract-disputes
  { contract-id: uint }
  {
    dispute-id: uint,
    initiated-by: principal,
    reason: (string-ascii 200),
    created-at: uint,
    voting-deadline: uint,
    status: (string-ascii 10),
    resolution: (optional (string-ascii 20))
  }
)

(define-map dispute-votes
  { dispute-id: uint, voter: principal }
  { vote: (string-ascii 10), voted-at: uint }
)

(define-map dispute-tallies
  { dispute-id: uint }
  { approve-count: uint, reject-count: uint, total-eligible: uint }
)

(define-read-only (get-dispute (contract-id uint))
  (map-get? contract-disputes { contract-id: contract-id })
)

(define-read-only (get-vote (dispute-id uint) (voter principal))
  (map-get? dispute-votes { dispute-id: dispute-id, voter: voter })
)

(define-read-only (get-dispute-tally (dispute-id uint))
  (default-to { approve-count: u0, reject-count: u0, total-eligible: u0 }
    (map-get? dispute-tallies { dispute-id: dispute-id }))
)

(define-read-only (is-voting-active (dispute-id uint) (contract-id uint))
  (match (get-dispute contract-id)
    dispute-data
    (and
      (is-eq (get status dispute-data) "active")
      (<= stacks-block-height (get voting-deadline dispute-data))
    )
    false
  )
)

(define-public (raise-dispute (contract-id uint) (reason (string-ascii 200)))
  (let (
    (contract-data (unwrap! (get-contract contract-id) err-not-found))
    (new-dispute-id (+ (var-get dispute-id-nonce) u1))
    (parties-count (get-contract-parties-count contract-id))
  )
    (asserts! (is-party-to-contract contract-id tx-sender) err-unauthorized)
    (asserts! (is-eq (get status contract-data) "executed") err-invalid-status)
    (asserts! (is-none (get-dispute contract-id)) err-dispute-already-exists)
    (asserts! (> (len reason) u0) err-invalid-input)
    
    (map-set contract-disputes
      { contract-id: contract-id }
      {
        dispute-id: new-dispute-id,
        initiated-by: tx-sender,
        reason: reason,
        created-at: stacks-block-height,
        voting-deadline: (+ stacks-block-height u1440),
        status: "active",
        resolution: none
      }
    )
    
    (map-set dispute-tallies
      { dispute-id: new-dispute-id }
      { approve-count: u0, reject-count: u0, total-eligible: parties-count }
    )
    
    (var-set dispute-id-nonce new-dispute-id)
    (ok new-dispute-id)
  )
)

(define-public (vote-on-dispute (contract-id uint) (vote (string-ascii 10)))
  (let (
    (dispute-data (unwrap! (get-dispute contract-id) err-dispute-not-found))
    (dispute-id (get dispute-id dispute-data))
    (current-tally (get-dispute-tally dispute-id))
  )
    (asserts! (is-party-to-contract contract-id tx-sender) err-unauthorized)
    (asserts! (is-voting-active dispute-id contract-id) err-voting-period-ended)
    (asserts! (is-none (get-vote dispute-id tx-sender)) err-already-voted)
    (asserts! (or (is-eq vote "approve") (is-eq vote "reject")) err-invalid-input)
    
    (map-set dispute-votes
      { dispute-id: dispute-id, voter: tx-sender }
      { vote: vote, voted-at: stacks-block-height }
    )
    
    (map-set dispute-tallies
      { dispute-id: dispute-id }
      (if (is-eq vote "approve")
        (merge current-tally { approve-count: (+ (get approve-count current-tally) u1) })
        (merge current-tally { reject-count: (+ (get reject-count current-tally) u1) })
      )
    )
    (ok true)
  )
)

(define-public (resolve-dispute (contract-id uint))
  (let (
    (dispute-data (unwrap! (get-dispute contract-id) err-dispute-not-found))
    (dispute-id (get dispute-id dispute-data))
    (tally (get-dispute-tally dispute-id))
    (majority-threshold (/ (get total-eligible tally) u2))
  )
    (asserts! (> stacks-block-height (get voting-deadline dispute-data)) err-voting-period-ended)
    (asserts! (is-eq (get status dispute-data) "active") err-dispute-closed)
    
    (let ((resolution (if (> (get approve-count tally) majority-threshold) "upheld" "dismissed")))
      (map-set contract-disputes
        { contract-id: contract-id }
        (merge dispute-data { status: "resolved", resolution: (some resolution) })
      )
      (ok resolution)
    )
  )
)


(define-map contract-deadlines
  { contract-id: uint, deadline-id: uint }
  {
    title: (string-ascii 50),
    description: (string-ascii 200),
    deadline-block: uint,
    responsible-party: principal,
    is-met: bool,
    met-at: (optional uint),
    priority: (string-ascii 10),
    created-by: principal
  }
)

(define-map deadline-counters
  { contract-id: uint }
  { count: uint }
)

(define-read-only (get-deadline (contract-id uint) (deadline-id uint))
  (map-get? contract-deadlines { contract-id: contract-id, deadline-id: deadline-id })
)

(define-read-only (get-deadline-count (contract-id uint))
  (default-to { count: u0 } (map-get? deadline-counters { contract-id: contract-id }))
)

(define-read-only (is-deadline-passed (contract-id uint) (deadline-id uint))
  (match (get-deadline contract-id deadline-id)
    deadline-data (> stacks-block-height (get deadline-block deadline-data))
    false
  )
)

(define-read-only (is-deadline-approaching (contract-id uint) (deadline-id uint) (warning-blocks uint))
  (match (get-deadline contract-id deadline-id)
    deadline-data 
    (and
      (<= stacks-block-height (get deadline-block deadline-data))
      (>= stacks-block-height (- (get deadline-block deadline-data) warning-blocks))
    )
    false
  )
)

(define-public (create-deadline 
  (contract-id uint)
  (title (string-ascii 50))
  (description (string-ascii 200))
  (deadline-block uint)
  (responsible-party principal)
  (priority (string-ascii 10))
)
  (let (
    (contract-data (unwrap! (get-contract contract-id) err-not-found))
    (current-count (get count (get-deadline-count contract-id)))
    (new-deadline-id (+ current-count u1))
  )
    (asserts! (is-party-to-contract contract-id tx-sender) err-unauthorized)
    (asserts! (> deadline-block stacks-block-height) err-invalid-input)
    (asserts! (> (len title) u0) err-invalid-input)
    
    (map-set contract-deadlines
      { contract-id: contract-id, deadline-id: new-deadline-id }
      {
        title: title,
        description: description,
        deadline-block: deadline-block,
        responsible-party: responsible-party,
        is-met: false,
        met-at: none,
        priority: priority,
        created-by: tx-sender
      }
    )
    
    (map-set deadline-counters
      { contract-id: contract-id }
      { count: new-deadline-id }
    )
    (ok new-deadline-id)
  )
)

(define-public (mark-deadline-met (contract-id uint) (deadline-id uint))
  (let ((deadline-data (unwrap! (get-deadline contract-id deadline-id) err-not-found)))
    (asserts! (is-party-to-contract contract-id tx-sender) err-unauthorized)
    (asserts! (not (get is-met deadline-data)) err-invalid-status)
    
    (map-set contract-deadlines
      { contract-id: contract-id, deadline-id: deadline-id }
      (merge deadline-data { is-met: true, met-at: (some stacks-block-height) })
    )
    (ok true)
  )
)

(define-data-var template-id-nonce uint u0)

(define-map contract-templates
  { template-id: uint }
  {
    name: (string-ascii 50),
    contract-type: (string-ascii 20),
    default-jurisdiction: (string-ascii 50),
    default-expiry-blocks: (optional uint),
    content-template-hash: (buff 32),
    creator: principal,
    is-public: bool,
    created-at: uint,
    usage-count: uint
  }
)

(define-map template-access
  { template-id: uint, user: principal }
  { can-use: bool }
)

(define-read-only (get-template (template-id uint))
  (map-get? contract-templates { template-id: template-id })
)

(define-read-only (can-use-template (template-id uint) (user principal))
  (match (get-template template-id)
    template-data
    (or
      (get is-public template-data)
      (is-eq (get creator template-data) user)
      (match (map-get? template-access { template-id: template-id, user: user })
        access-data (get can-use access-data)
        false
      )
    )
    false
  )
)

(define-public (create-template
  (name (string-ascii 50))
  (contract-type (string-ascii 20))
  (default-jurisdiction (string-ascii 50))
  (default-expiry-blocks (optional uint))
  (content-template-hash (buff 32))
  (is-public bool)
)
  (let ((new-template-id (+ (var-get template-id-nonce) u1)))
    (asserts! (> (len name) u0) err-invalid-input)
    
    (map-set contract-templates
      { template-id: new-template-id }
      {
        name: name,
        contract-type: contract-type,
        default-jurisdiction: default-jurisdiction,
        default-expiry-blocks: default-expiry-blocks,
        content-template-hash: content-template-hash,
        creator: tx-sender,
        is-public: is-public,
        created-at: stacks-block-height,
        usage-count: u0
      }
    )
    (var-set template-id-nonce new-template-id)
    (ok new-template-id)
  )
)

(define-public (instantiate-from-template
  (template-id uint)
  (title (string-ascii 100))
  (parties (list 10 principal))
  (content-hash (buff 32))
)
  (let ((template-data (unwrap! (get-template template-id) err-not-found)))
    (asserts! (can-use-template template-id tx-sender) err-unauthorized)
    
    (map-set contract-templates
      { template-id: template-id }
      (merge template-data { usage-count: (+ (get usage-count template-data) u1) })
    )
    
    (create-contract
      (get contract-type template-data)
      title
      content-hash
      parties
      (get default-jurisdiction template-data)
      (get default-expiry-blocks template-data)
      false
    )
  )
)