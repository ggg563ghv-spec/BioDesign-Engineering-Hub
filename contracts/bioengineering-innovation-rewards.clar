;; bioengineering-innovation-rewards
;; Token-based incentive system for safe synthetic biology innovations and environmental solutions

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_INVALID_PARAMS (err u400))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_ALREADY_CLAIMED (err u409))
(define-constant ERR_INVALID_STATUS (err u411))
(define-constant INNOVATION_BASE_REWARD u5000000) ;; 5 STX base reward
(define-constant SAFETY_COMPLIANCE_BONUS u2000000) ;; 2 STX safety bonus
(define-constant ENVIRONMENTAL_IMPACT_MULTIPLIER u3) ;; 3x multiplier for environmental solutions
(define-constant MIN_VALIDATION_SCORE u70) ;; Minimum 70% validation score for rewards

;; data vars
(define-data-var next-innovation-id uint u1)
(define-data-var next-reward-pool-id uint u1)
(define-data-var total-rewards-distributed uint u0)
(define-data-var total-innovations-rewarded uint u0)
(define-data-var reward-pool-balance uint u0)
(define-data-var rewards-paused bool false)

;; data maps
(define-map innovations
  { innovation-id: uint }
  {
    creator: principal,
    title: (string-ascii 64),
    description: (string-ascii 256),
    category: (string-ascii 32),
    innovation-type: (string-ascii 32),
    environmental-impact: uint,
    safety-score: uint,
    validation-score: uint,
    peer-review-count: uint,
    submission-date: uint,
    validation-date: (optional uint),
    reward-claimed: bool,
    reward-amount: uint,
    status: (string-ascii 16)
  }
)

(define-map innovation-metrics
  { innovation-id: uint }
  {
    carbon-reduction: uint,
    biodiversity-impact: uint,
    sustainability-rating: uint,
    risk-mitigation: uint,
    commercial-viability: uint,
    research-citations: uint,
    implementation-difficulty: uint,
    scalability-potential: uint
  }
)

(define-map peer-reviews
  { reviewer: principal, innovation-id: uint }
  {
    technical-score: uint,
    safety-score: uint,
    impact-score: uint,
    feasibility-score: uint,
    review-notes: (string-ascii 256),
    reviewed-at: uint,
    reviewer-expertise: (string-ascii 32)
  }
)

(define-map reward-pools
  { pool-id: uint }
  {
    pool-name: (string-ascii 32),
    description: (string-ascii 128),
    total-amount: uint,
    distributed-amount: uint,
    target-category: (string-ascii 32),
    deadline: uint,
    active: bool,
    created-by: principal,
    min-safety-score: uint,
    bonus-multiplier: uint
  }
)

(define-map researcher-profiles
  { researcher: principal }
  {
    reputation-score: uint,
    total-innovations: uint,
    total-rewards-earned: uint,
    specialization: (string-ascii 32),
    safety-compliance-rate: uint,
    peer-review-contribution: uint,
    environmental-focus: bool,
    verified-researcher: bool,
    joined-at: uint
  }
)

(define-map innovation-collaborators
  { innovation-id: uint, collaborator: principal }
  {
    contribution-type: (string-ascii 32),
    contribution-percentage: uint,
    role: (string-ascii 32),
    added-at: uint
  }
)

(define-map reward-claims
  { claim-id: uint }
  {
    innovation-id: uint,
    claimant: principal,
    amount-claimed: uint,
    claim-date: uint,
    pool-id: (optional uint),
    bonus-applied: uint,
    transaction-hash: (string-ascii 64)
  }
)

;; public functions

;; Submit innovation for rewards consideration
(define-public (submit-innovation
    (title (string-ascii 64))
    (description (string-ascii 256))
    (category (string-ascii 32))
    (innovation-type (string-ascii 32))
    (environmental-impact uint)
    (carbon-reduction uint)
    (biodiversity-impact uint)
    (sustainability-rating uint)
    (risk-mitigation uint)
    (commercial-viability uint)
    (scalability-potential uint)
  )
  (let (
    (innovation-id (var-get next-innovation-id))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (not (var-get rewards-paused)) ERR_UNAUTHORIZED)
    (asserts! (<= environmental-impact u10) ERR_INVALID_PARAMS)
    (asserts! (>= environmental-impact u1) ERR_INVALID_PARAMS)
    (asserts! (<= sustainability-rating u100) ERR_INVALID_PARAMS)
    (asserts! (<= risk-mitigation u100) ERR_INVALID_PARAMS)
    (asserts! (<= commercial-viability u100) ERR_INVALID_PARAMS)
    (asserts! (<= scalability-potential u100) ERR_INVALID_PARAMS)
    
    ;; Store innovation data
    (map-set innovations
      { innovation-id: innovation-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        category: category,
        innovation-type: innovation-type,
        environmental-impact: environmental-impact,
        safety-score: u0,
        validation-score: u0,
        peer-review-count: u0,
        submission-date: current-time,
        validation-date: none,
        reward-claimed: false,
        reward-amount: u0,
        status: "submitted"
      }
    )
    
    ;; Store metrics
    (map-set innovation-metrics
      { innovation-id: innovation-id }
      {
        carbon-reduction: carbon-reduction,
        biodiversity-impact: biodiversity-impact,
        sustainability-rating: sustainability-rating,
        risk-mitigation: risk-mitigation,
        commercial-viability: commercial-viability,
        research-citations: u0,
        implementation-difficulty: u0,
        scalability-potential: scalability-potential
      }
    )
    
    ;; Update counters
    (var-set next-innovation-id (+ innovation-id u1))
    
    ;; Update researcher profile
    (update-researcher-innovations tx-sender)
    
    (ok innovation-id)
  )
)

;; Submit peer review for innovation
(define-public (submit-peer-review
    (innovation-id uint)
    (technical-score uint)
    (safety-score uint)
    (impact-score uint)
    (feasibility-score uint)
    (review-notes (string-ascii 256))
    (reviewer-expertise (string-ascii 32))
  )
  (let (
    (innovation (unwrap! (map-get? innovations { innovation-id: innovation-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (not (is-eq tx-sender (get creator innovation))) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status innovation) "submitted") ERR_INVALID_STATUS)
    (asserts! (<= technical-score u100) ERR_INVALID_PARAMS)
    (asserts! (<= safety-score u100) ERR_INVALID_PARAMS)
    (asserts! (<= impact-score u100) ERR_INVALID_PARAMS)
    (asserts! (<= feasibility-score u100) ERR_INVALID_PARAMS)
    (asserts! (>= technical-score u1) ERR_INVALID_PARAMS)
    
    ;; Store review
    (map-set peer-reviews
      { reviewer: tx-sender, innovation-id: innovation-id }
      {
        technical-score: technical-score,
        safety-score: safety-score,
        impact-score: impact-score,
        feasibility-score: feasibility-score,
        review-notes: review-notes,
        reviewed-at: current-time,
        reviewer-expertise: reviewer-expertise
      }
    )
    
    ;; Update innovation review count
    (let (
      (new-review-count (+ (get peer-review-count innovation) u1))
      (avg-safety-score (calculate-average-safety-score innovation-id))
      (validation-score (calculate-validation-score innovation-id))
    )
      (map-set innovations
        { innovation-id: innovation-id }
        (merge innovation {
          peer-review-count: new-review-count,
          safety-score: avg-safety-score,
          validation-score: validation-score,
          status: (if (>= new-review-count u3) "reviewed" "submitted")
        })
      )
    )
    
    ;; Update reviewer contribution
    (update-reviewer-contribution tx-sender)
    
    (ok true)
  )
)

;; Validate and approve innovation for rewards
(define-public (validate-innovation (innovation-id uint) (approved bool))
  (let (
    (innovation (unwrap! (map-get? innovations { innovation-id: innovation-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status innovation) "reviewed") ERR_INVALID_STATUS)
    (asserts! (>= (get validation-score innovation) MIN_VALIDATION_SCORE) ERR_INVALID_PARAMS)
    
    ;; Calculate reward amount
    (let (
      (base-reward INNOVATION_BASE_REWARD)
      (safety-bonus (if (>= (get safety-score innovation) u80) SAFETY_COMPLIANCE_BONUS u0))
      (env-multiplier (if (>= (get environmental-impact innovation) u7) ENVIRONMENTAL_IMPACT_MULTIPLIER u1))
      (total-reward (* (+ base-reward safety-bonus) env-multiplier))
    )
      (map-set innovations
        { innovation-id: innovation-id }
        (merge innovation {
          status: (if approved "approved" "rejected"),
          validation-date: (some current-time),
          reward-amount: (if approved total-reward u0)
        })
      )
    )
    
    (ok approved)
  )
)

;; Claim innovation rewards
(define-public (claim-reward (innovation-id uint))
  (let (
    (innovation (unwrap! (map-get? innovations { innovation-id: innovation-id }) ERR_NOT_FOUND))
    (reward-amount (get reward-amount innovation))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (is-eq tx-sender (get creator innovation)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status innovation) "approved") ERR_INVALID_STATUS)
    (asserts! (not (get reward-claimed innovation)) ERR_ALREADY_CLAIMED)
    (asserts! (> reward-amount u0) ERR_INVALID_PARAMS)
    (asserts! (>= (var-get reward-pool-balance) reward-amount) ERR_INSUFFICIENT_BALANCE)
    
    ;; Transfer reward
    (try! (stx-transfer? reward-amount CONTRACT_OWNER tx-sender))
    
    ;; Update innovation status
    (map-set innovations
      { innovation-id: innovation-id }
      (merge innovation { reward-claimed: true })
    )
    
    ;; Update global counters
    (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
    (var-set total-innovations-rewarded (+ (var-get total-innovations-rewarded) u1))
    (var-set reward-pool-balance (- (var-get reward-pool-balance) reward-amount))
    
    ;; Update researcher profile
    (update-researcher-rewards tx-sender reward-amount)
    
    (ok reward-amount)
  )
)

;; Create specialized reward pool
(define-public (create-reward-pool
    (pool-name (string-ascii 32))
    (description (string-ascii 128))
    (total-amount uint)
    (target-category (string-ascii 32))
    (deadline uint)
    (min-safety-score uint)
    (bonus-multiplier uint)
  )
  (let (
    (pool-id (var-get next-reward-pool-id))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> total-amount u0) ERR_INVALID_PARAMS)
    (asserts! (<= min-safety-score u100) ERR_INVALID_PARAMS)
    (asserts! (>= min-safety-score u50) ERR_INVALID_PARAMS)
    (asserts! (<= bonus-multiplier u10) ERR_INVALID_PARAMS)
    (asserts! (>= bonus-multiplier u1) ERR_INVALID_PARAMS)
    
    (map-set reward-pools
      { pool-id: pool-id }
      {
        pool-name: pool-name,
        description: description,
        total-amount: total-amount,
        distributed-amount: u0,
        target-category: target-category,
        deadline: deadline,
        active: true,
        created-by: tx-sender,
        min-safety-score: min-safety-score,
        bonus-multiplier: bonus-multiplier
      }
    )
    
    ;; Update counter
    (var-set next-reward-pool-id (+ pool-id u1))
    
    ;; Add to total pool balance
    (var-set reward-pool-balance (+ (var-get reward-pool-balance) total-amount))
    
    (ok pool-id)
  )
)

;; Add collaborator to innovation
(define-public (add-collaborator
    (innovation-id uint)
    (collaborator principal)
    (contribution-type (string-ascii 32))
    (contribution-percentage uint)
    (role (string-ascii 32))
  )
  (let (
    (innovation (unwrap! (map-get? innovations { innovation-id: innovation-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (is-eq tx-sender (get creator innovation)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status innovation) "submitted") ERR_INVALID_STATUS)
    (asserts! (<= contribution-percentage u100) ERR_INVALID_PARAMS)
    (asserts! (>= contribution-percentage u1) ERR_INVALID_PARAMS)
    
    (map-set innovation-collaborators
      { innovation-id: innovation-id, collaborator: collaborator }
      {
        contribution-type: contribution-type,
        contribution-percentage: contribution-percentage,
        role: role,
        added-at: current-time
      }
    )
    
    (ok true)
  )
)

;; read only functions

;; Get innovation details
(define-read-only (get-innovation (innovation-id uint))
  (map-get? innovations { innovation-id: innovation-id })
)

;; Get innovation metrics
(define-read-only (get-innovation-metrics (innovation-id uint))
  (map-get? innovation-metrics { innovation-id: innovation-id })
)

;; Get peer review
(define-read-only (get-peer-review (reviewer principal) (innovation-id uint))
  (map-get? peer-reviews { reviewer: reviewer, innovation-id: innovation-id })
)

;; Get researcher profile
(define-read-only (get-researcher-profile (researcher principal))
  (map-get? researcher-profiles { researcher: researcher })
)

;; Get reward pool details
(define-read-only (get-reward-pool (pool-id uint))
  (map-get? reward-pools { pool-id: pool-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-rewards-distributed: (var-get total-rewards-distributed),
    total-innovations-rewarded: (var-get total-innovations-rewarded),
    reward-pool-balance: (var-get reward-pool-balance),
    rewards-paused: (var-get rewards-paused)
  }
)

;; Calculate potential reward for innovation
(define-read-only (calculate-potential-reward (innovation-id uint))
  (match (map-get? innovations { innovation-id: innovation-id })
    innovation
      (let (
        (base-reward INNOVATION_BASE_REWARD)
        (safety-bonus (if (>= (get safety-score innovation) u80) SAFETY_COMPLIANCE_BONUS u0))
        (env-multiplier (if (>= (get environmental-impact innovation) u7) ENVIRONMENTAL_IMPACT_MULTIPLIER u1))
      )
        (some (* (+ base-reward safety-bonus) env-multiplier))
      )
    none
  )
)

;; Check if innovation is eligible for rewards
(define-read-only (is-eligible-for-rewards? (innovation-id uint))
  (match (map-get? innovations { innovation-id: innovation-id })
    innovation
      (and
        (>= (get validation-score innovation) MIN_VALIDATION_SCORE)
        (>= (get peer-review-count innovation) u3)
        (is-eq (get status innovation) "approved")
        (not (get reward-claimed innovation))
      )
    false
  )
)

;; private functions

;; Calculate average safety score from reviews
(define-private (calculate-average-safety-score (innovation-id uint))
  ;; Simplified - would need iteration in real implementation
  u75 ;; Return default value
)

;; Calculate overall validation score
(define-private (calculate-validation-score (innovation-id uint))
  ;; Simplified - would aggregate all review scores
  u80 ;; Return default value
)

;; Update researcher innovation count
(define-private (update-researcher-innovations (researcher principal))
  (let (
    (current-profile (default-to
      {
        reputation-score: u100,
        total-innovations: u0,
        total-rewards-earned: u0,
        specialization: "general",
        safety-compliance-rate: u0,
        peer-review-contribution: u0,
        environmental-focus: false,
        verified-researcher: false,
        joined-at: (unwrap! (get-block-info? time (- u1 u1)) u0)
      }
      (map-get? researcher-profiles { researcher: researcher })
    ))
  )
    (map-set researcher-profiles
      { researcher: researcher }
      (merge current-profile {
        total-innovations: (+ (get total-innovations current-profile) u1),
        reputation-score: (+ (get reputation-score current-profile) u5)
      })
    )
  )
)

;; Update researcher rewards earned
(define-private (update-researcher-rewards (researcher principal) (amount uint))
  (let (
    (current-profile (default-to
      {
        reputation-score: u100,
        total-innovations: u0,
        total-rewards-earned: u0,
        specialization: "general",
        safety-compliance-rate: u0,
        peer-review-contribution: u0,
        environmental-focus: false,
        verified-researcher: false,
        joined-at: (unwrap! (get-block-info? time (- u1 u1)) u0)
      }
      (map-get? researcher-profiles { researcher: researcher })
    ))
  )
    (map-set researcher-profiles
      { researcher: researcher }
      (merge current-profile {
        total-rewards-earned: (+ (get total-rewards-earned current-profile) amount),
        reputation-score: (+ (get reputation-score current-profile) u20)
      })
    )
  )
)

;; Update reviewer contribution score
(define-private (update-reviewer-contribution (reviewer principal))
  (let (
    (current-profile (default-to
      {
        reputation-score: u100,
        total-innovations: u0,
        total-rewards-earned: u0,
        specialization: "general",
        safety-compliance-rate: u0,
        peer-review-contribution: u0,
        environmental-focus: false,
        verified-researcher: false,
        joined-at: (unwrap! (get-block-info? time (- u1 u1)) u0)
      }
      (map-get? researcher-profiles { researcher: reviewer })
    ))
  )
    (map-set researcher-profiles
      { researcher: reviewer }
      (merge current-profile {
        peer-review-contribution: (+ (get peer-review-contribution current-profile) u1),
        reputation-score: (+ (get reputation-score current-profile) u3)
      })
    )
  )
)

