(define-constant err-template-not-found (err u300))
(define-constant err-template-already-exists (err u301))
(define-constant err-invalid-template (err u302))
(define-constant err-template-inactive (err u303))

(define-data-var template-id-nonce uint u0)

(define-map contract-templates
  { template-id: uint }
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    category: (string-ascii 30),
    creator: principal,
    min-parties: uint,
    max-parties: uint,
    required-fields: (list 10 (string-ascii 20)),
    is-active: bool,
    created-at: uint,
    usage-count: uint
  }
)

(define-map template-categories
  { category: (string-ascii 30) }
  { template-ids: (list 50 uint), total-templates: uint }
)

(define-map creator-templates
  { creator: principal }
  { template-ids: (list 20 uint) }
)

(define-read-only (get-template (template-id uint))
  (map-get? contract-templates { template-id: template-id })
)

(define-read-only (get-category-templates (category (string-ascii 30)))
  (default-to { template-ids: (list), total-templates: u0 }
    (map-get? template-categories { category: category }))
)

(define-read-only (get-creator-templates (creator principal))
  (default-to { template-ids: (list) }
    (map-get? creator-templates { creator: creator }))
)

(define-read-only (get-next-template-id)
  (+ (var-get template-id-nonce) u1)
)

(define-private (add-template-to-category (category (string-ascii 30)) (template-id uint))
  (let ((current-category (get-category-templates category)))
    (map-set template-categories
      { category: category }
      {
        template-ids: (unwrap! (as-max-len? (append (get template-ids current-category) template-id) u50) (err u999)),
        total-templates: (+ (get total-templates current-category) u1)
      }
    )
  )
)

(define-private (add-template-to-creator (creator principal) (template-id uint))
  (let ((current-templates (get creator-templates creator)))
    (map-set creator-templates
      { creator: creator }
      { template-ids: (unwrap! (as-max-len? (append (get template-ids current-templates) template-id) u20) (err u999)) }
    )
  )
)

(define-public (create-template
  (name (string-ascii 50))
  (description (string-ascii 200))
  (category (string-ascii 30))
  (min-parties uint)
  (max-parties uint)
  (required-fields (list 10 (string-ascii 20)))
)
  (let ((new-template-id (+ (var-get template-id-nonce) u1)))
    (asserts! (> (len name) u0) err-invalid-template)
    (asserts! (>= max-parties min-parties) err-invalid-template)
    (asserts! (> min-parties u0) err-invalid-template)
    
    (map-set contract-templates
      { template-id: new-template-id }
      {
        name: name,
        description: description,
        category: category,
        creator: tx-sender,
        min-parties: min-parties,
        max-parties: max-parties,
        required-fields: required-fields,
        is-active: true,
        created-at: stacks-block-height,
        usage-count: u0
      }
    )
    
    (try! (add-template-to-category category new-template-id))
    (try! (add-template-to-creator tx-sender new-template-id))
    (var-set template-id-nonce new-template-id)
    (ok new-template-id)
  )
)

(define-public (use-template (template-id uint))
  (let ((template (unwrap! (get-template template-id) err-template-not-found)))
    (asserts! (get is-active template) err-template-inactive)
    
    (map-set contract-templates
      { template-id: template-id }
      (merge template { usage-count: (+ (get usage-count template) u1) })
    )
    (ok template)
  )
)

(define-public (toggle-template-status (template-id uint))
  (let ((template (unwrap! (get-template template-id) err-template-not-found)))
    (asserts! (is-eq tx-sender (get creator template)) err-unauthorized)
    
    (map-set contract-templates
      { template-id: template-id }
      (merge template { is-active: (not (get is-active template)) })
    )
    (ok (not (get is-active template)))
  )
)
