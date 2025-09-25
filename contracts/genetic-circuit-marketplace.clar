;; genetic-circuit-marketplace
;; A decentralized marketplace for trading validated genetic circuits and biological programming modules

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_INVALID_PRICE (err u400))
(define-constant ERR_CIRCUIT_EXISTS (err u409))
(define-constant ERR_INSUFFICIENT_FUNDS (err u402))
(define-constant ERR_CIRCUIT_NOT_ACTIVE (err u410))
(define-constant ERR_INVALID_STATUS (err u411))
(define-constant MIN_PRICE u1000000) ;; 1 STX in microSTX
(define-constant MARKETPLACE_FEE_PERCENT u5) ;; 5% marketplace fee

;; data vars
(define-data-var next-circuit-id uint u1)
(define-data-var marketplace-paused bool false)
(define-data-var total-circuits uint u0)
(define-data-var total-sales uint u0)
(define-data-var platform-revenue uint u0)

;; data maps
(define-map circuits
  { circuit-id: uint }
  {
    creator: principal,
    name: (string-ascii 64),
    description: (string-ascii 256),
    category: (string-ascii 32),
    price: uint,
    validation-status: (string-ascii 16),
    active: bool,
    created-at: uint,
    updated-at: uint,
    sales-count: uint,
    rating-sum: uint,
    rating-count: uint
  }
)

(define-map circuit-metadata
  { circuit-id: uint }
  {
    genetic-components: (list 10 (string-ascii 64)),
    organism-target: (string-ascii 64),
    safety-level: uint,
    complexity-score: uint,
    documentation-hash: (string-ascii 64),
    license-type: (string-ascii 32)
  }
)

(define-map purchases
  { buyer: principal, circuit-id: uint }
  {
    purchased-at: uint,
    price-paid: uint,
    transaction-id: (string-ascii 64)
  }
)

(define-map user-profiles
  { user: principal }
  {
    reputation-score: uint,
    circuits-created: uint,
    circuits-purchased: uint,
    total-sales-volume: uint,
    verified-researcher: bool,
    joined-at: uint
  }
)

(define-map circuit-reviews
  { reviewer: principal, circuit-id: uint }
  {
    rating: uint,
    review-text: (string-ascii 256),
    reviewed-at: uint
  }
)

(define-map validator-approvals
  { validator: principal, circuit-id: uint }
  {
    approved: bool,
    validation-notes: (string-ascii 128),
    validated-at: uint
  }
)

;; public functions

;; Create a new genetic circuit listing
(define-public (create-circuit 
    (name (string-ascii 64))
    (description (string-ascii 256))
    (category (string-ascii 32))
    (price uint)
    (genetic-components (list 10 (string-ascii 64)))
    (organism-target (string-ascii 64))
    (safety-level uint)
    (complexity-score uint)
    (documentation-hash (string-ascii 64))
    (license-type (string-ascii 32))
  )
  (let (
    (circuit-id (var-get next-circuit-id))
    (current-time u1)
  )
    (asserts! (not (var-get marketplace-paused)) ERR_UNAUTHORIZED)
    (asserts! (>= price MIN_PRICE) ERR_INVALID_PRICE)
    (asserts! (<= safety-level u10) ERR_INVALID_STATUS)
    (asserts! (<= complexity-score u100) ERR_INVALID_STATUS)
    
    ;; Store circuit data
    (map-set circuits
      { circuit-id: circuit-id }
      {
        creator: tx-sender,
        name: name,
        description: description,
        category: category,
        price: price,
        validation-status: "pending",
        active: false,
        created-at: current-time,
        updated-at: current-time,
        sales-count: u0,
        rating-sum: u0,
        rating-count: u0
      }
    )
    
    ;; Store metadata
    (map-set circuit-metadata
      { circuit-id: circuit-id }
      {
        genetic-components: genetic-components,
        organism-target: organism-target,
        safety-level: safety-level,
        complexity-score: complexity-score,
        documentation-hash: documentation-hash,
        license-type: license-type
      }
    )
    
    ;; Update counters
    (var-set next-circuit-id (+ circuit-id u1))
    (var-set total-circuits (+ (var-get total-circuits) u1))
    
    ;; Update user profile
    (update-user-circuits-created tx-sender)
    
    (ok circuit-id)
  )
)

;; Purchase a genetic circuit
(define-public (purchase-circuit (circuit-id uint))
  (let (
    (circuit (unwrap! (map-get? circuits { circuit-id: circuit-id }) ERR_NOT_FOUND))
    (price (get price circuit))
    (creator (get creator circuit))
    (marketplace-fee (/ (* price MARKETPLACE_FEE_PERCENT) u100))
    (creator-payment (- price marketplace-fee))
    (current-time u1)
  )
    (asserts! (not (var-get marketplace-paused)) ERR_UNAUTHORIZED)
    (asserts! (get active circuit) ERR_CIRCUIT_NOT_ACTIVE)
    (asserts! (is-eq (get validation-status circuit) "approved") ERR_UNAUTHORIZED)
    (asserts! (not (is-eq tx-sender creator)) ERR_UNAUTHORIZED)
    
    ;; Check if already purchased
    (asserts! (is-none (map-get? purchases { buyer: tx-sender, circuit-id: circuit-id })) ERR_CIRCUIT_EXISTS)
    
    ;; Transfer payment
    (try! (stx-transfer? creator-payment tx-sender creator))
    (try! (stx-transfer? marketplace-fee tx-sender CONTRACT_OWNER))
    
    ;; Record purchase
    (map-set purchases
      { buyer: tx-sender, circuit-id: circuit-id }
      {
        purchased-at: current-time,
        price-paid: price,
        transaction-id: "pending"
      }
    )
    
    ;; Update circuit sales count
    (map-set circuits
      { circuit-id: circuit-id }
      (merge circuit { 
        sales-count: (+ (get sales-count circuit) u1),
        updated-at: current-time 
      })
    )
    
    ;; Update platform metrics
    (var-set total-sales (+ (var-get total-sales) u1))
    (var-set platform-revenue (+ (var-get platform-revenue) marketplace-fee))
    
    ;; Update user profiles
    (update-user-purchase-history tx-sender price)
    (update-creator-sales-volume creator price)
    
    (ok true)
  )
)

;; Submit circuit review and rating
(define-public (review-circuit (circuit-id uint) (rating uint) (review-text (string-ascii 256)))
  (let (
    (circuit (unwrap! (map-get? circuits { circuit-id: circuit-id }) ERR_NOT_FOUND))
    (current-time u1)
    (purchase (unwrap! (map-get? purchases { buyer: tx-sender, circuit-id: circuit-id }) ERR_UNAUTHORIZED))
  )
    (asserts! (<= rating u5) ERR_INVALID_STATUS)
    (asserts! (>= rating u1) ERR_INVALID_STATUS)
    
    ;; Store review
    (map-set circuit-reviews
      { reviewer: tx-sender, circuit-id: circuit-id }
      {
        rating: rating,
        review-text: review-text,
        reviewed-at: current-time
      }
    )
    
    ;; Update circuit rating
    (map-set circuits
      { circuit-id: circuit-id }
      (merge circuit {
        rating-sum: (+ (get rating-sum circuit) rating),
        rating-count: (+ (get rating-count circuit) u1),
        updated-at: current-time
      })
    )
    
    (ok true)
  )
)

;; Admin function to validate circuits
(define-public (validate-circuit (circuit-id uint) (approved bool) (notes (string-ascii 128)))
  (let (
    (circuit (unwrap! (map-get? circuits { circuit-id: circuit-id }) ERR_NOT_FOUND))
    (current-time u1)
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Update validation status
    (map-set circuits
      { circuit-id: circuit-id }
      (merge circuit {
        validation-status: (if approved "approved" "rejected"),
        active: approved,
        updated-at: current-time
      })
    )
    
    ;; Record validator approval
    (map-set validator-approvals
      { validator: tx-sender, circuit-id: circuit-id }
      {
        approved: approved,
        validation-notes: notes,
        validated-at: current-time
      }
    )
    
    (ok approved)
  )
)

;; Update circuit price
(define-public (update-circuit-price (circuit-id uint) (new-price uint))
  (let (
    (circuit (unwrap! (map-get? circuits { circuit-id: circuit-id }) ERR_NOT_FOUND))
    (current-time u1)
  )
    (asserts! (is-eq tx-sender (get creator circuit)) ERR_UNAUTHORIZED)
    (asserts! (>= new-price MIN_PRICE) ERR_INVALID_PRICE)
    
    (map-set circuits
      { circuit-id: circuit-id }
      (merge circuit {
        price: new-price,
        updated-at: current-time
      })
    )
    
    (ok true)
  )
)

;; read only functions

;; Get circuit details
(define-read-only (get-circuit (circuit-id uint))
  (map-get? circuits { circuit-id: circuit-id })
)

;; Get circuit metadata
(define-read-only (get-circuit-metadata (circuit-id uint))
  (map-get? circuit-metadata { circuit-id: circuit-id })
)

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles { user: user })
)

;; Get purchase record
(define-read-only (get-purchase (buyer principal) (circuit-id uint))
  (map-get? purchases { buyer: buyer, circuit-id: circuit-id })
)

;; Get circuit review
(define-read-only (get-review (reviewer principal) (circuit-id uint))
  (map-get? circuit-reviews { reviewer: reviewer, circuit-id: circuit-id })
)

;; Calculate circuit average rating
(define-read-only (get-circuit-rating (circuit-id uint))
  (match (map-get? circuits { circuit-id: circuit-id })
    circuit-data
      (let (
        (rating-sum (get rating-sum circuit-data))
        (rating-count (get rating-count circuit-data))
      )
        (if (> rating-count u0)
          (some (/ rating-sum rating-count))
          none
        )
      )
    none
  )
)

;; Get marketplace stats
(define-read-only (get-marketplace-stats)
  {
    total-circuits: (var-get total-circuits),
    total-sales: (var-get total-sales),
    platform-revenue: (var-get platform-revenue),
    marketplace-paused: (var-get marketplace-paused)
  }
)

;; Check if user has purchased circuit
(define-read-only (has-purchased? (buyer principal) (circuit-id uint))
  (is-some (map-get? purchases { buyer: buyer, circuit-id: circuit-id }))
)

;; private functions

;; Update user circuits created count
(define-private (update-user-circuits-created (user principal))
  (let (
    (current-profile (default-to 
      { 
        reputation-score: u100,
        circuits-created: u0,
        circuits-purchased: u0,
        total-sales-volume: u0,
        verified-researcher: false,
        joined-at: u1
      }
      (map-get? user-profiles { user: user })
    ))
  )
    (map-set user-profiles
      { user: user }
      (merge current-profile {
        circuits-created: (+ (get circuits-created current-profile) u1)
      })
    )
  )
)

;; Update user purchase history
(define-private (update-user-purchase-history (user principal) (amount uint))
  (let (
    (current-profile (default-to
      {
        reputation-score: u100,
        circuits-created: u0,
        circuits-purchased: u0,
        total-sales-volume: u0,
        verified-researcher: false,
        joined-at: u1
      }
      (map-get? user-profiles { user: user })
    ))
  )
    (map-set user-profiles
      { user: user }
      (merge current-profile {
        circuits-purchased: (+ (get circuits-purchased current-profile) u1)
      })
    )
  )
)

;; Update creator sales volume
(define-private (update-creator-sales-volume (creator principal) (amount uint))
  (let (
    (current-profile (default-to
      {
        reputation-score: u100,
        circuits-created: u0,
        circuits-purchased: u0,
        total-sales-volume: u0,
        verified-researcher: false,
        joined-at: u1
      }
      (map-get? user-profiles { user: creator })
    ))
  )
    (map-set user-profiles
      { user: creator }
      (merge current-profile {
        total-sales-volume: (+ (get total-sales-volume current-profile) amount),
        reputation-score: (+ (get reputation-score current-profile) u10)
      })
    )
  )
)

