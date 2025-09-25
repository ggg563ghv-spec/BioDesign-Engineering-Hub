;; organism-behavior-simulator
;; Advanced prediction algorithms to simulate synthetic organism behavior before physical implementation

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_INVALID_PARAMS (err u400))
(define-constant ERR_SIMULATION_RUNNING (err u409))
(define-constant ERR_INSUFFICIENT_CREDITS (err u402))
(define-constant ERR_INVALID_STATUS (err u411))
(define-constant SIMULATION_COST_PER_HOUR u100000) ;; 0.1 STX per simulation hour
(define-constant MAX_SIMULATION_TIME u168) ;; 7 days maximum
(define-constant MIN_POPULATION_SIZE u10)
(define-constant MAX_POPULATION_SIZE u100000)

;; data vars
(define-data-var next-simulation-id uint u1)
(define-data-var total-simulations uint u0)
(define-data-var active-simulations uint u0)
(define-data-var simulator-paused bool false)
(define-data-var total-simulation-hours uint u0)

;; data maps
(define-map simulations
  { simulation-id: uint }
  {
    creator: principal,
    organism-name: (string-ascii 64),
    description: (string-ascii 256),
    status: (string-ascii 16),
    environment-type: (string-ascii 32),
    population-size: uint,
    simulation-duration: uint,
    created-at: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    cost-paid: uint,
    accuracy-score: (optional uint),
    confidence-level: (optional uint)
  }
)

(define-map simulation-parameters
  { simulation-id: uint }
  {
    genetic-circuit-id: (optional uint),
    nutrient-levels: (list 5 uint),
    temperature-range: { min: uint, max: uint },
    ph-range: { min: uint, max: uint },
    oxygen-level: uint,
    pressure: uint,
    light-conditions: (string-ascii 32),
    toxin-presence: bool,
    competition-species: (list 3 (string-ascii 32))
  }
)

(define-map simulation-results
  { simulation-id: uint }
  {
    growth-rate: uint,
    survival-rate: uint,
    reproduction-cycles: uint,
    metabolic-efficiency: uint,
    mutation-probability: uint,
    environmental-adaptation: uint,
    risk-assessment: uint,
    behavioral-patterns: (list 10 (string-ascii 32)),
    predicted-lifespan: uint,
    containment-effectiveness: uint
  }
)

(define-map user-simulation-history
  { user: principal }
  {
    total-simulations: uint,
    successful-predictions: uint,
    credits-spent: uint,
    accuracy-rating: uint,
    preferred-environments: (list 5 (string-ascii 32)),
    researcher-level: uint
  }
)

(define-map environment-templates
  { environment-id: uint }
  {
    name: (string-ascii 32),
    description: (string-ascii 128),
    difficulty-level: uint,
    cost-multiplier: uint,
    success-rate: uint,
    created-by: principal,
    usage-count: uint,
    validated: bool
  }
)

(define-map simulation-feedback
  { simulation-id: uint, reviewer: principal }
  {
    accuracy-rating: uint,
    usefulness-rating: uint,
    feedback-text: (string-ascii 256),
    real-world-comparison: (optional uint),
    submitted-at: uint
  }
)

;; public functions

;; Create a new organism behavior simulation
(define-public (create-simulation
    (organism-name (string-ascii 64))
    (description (string-ascii 256))
    (environment-type (string-ascii 32))
    (population-size uint)
    (simulation-duration uint)
    (genetic-circuit-id (optional uint))
    (nutrient-levels (list 5 uint))
    (temperature-range { min: uint, max: uint })
    (ph-range { min: uint, max: uint })
    (oxygen-level uint)
    (pressure uint)
    (light-conditions (string-ascii 32))
    (toxin-presence bool)
    (competition-species (list 3 (string-ascii 32)))
  )
  (let (
    (simulation-id (var-get next-simulation-id))
    (current-time u1)
    (total-cost (* simulation-duration SIMULATION_COST_PER_HOUR))
  )
    (asserts! (not (var-get simulator-paused)) ERR_UNAUTHORIZED)
    (asserts! (>= population-size MIN_POPULATION_SIZE) ERR_INVALID_PARAMS)
    (asserts! (<= population-size MAX_POPULATION_SIZE) ERR_INVALID_PARAMS)
    (asserts! (<= simulation-duration MAX_SIMULATION_TIME) ERR_INVALID_PARAMS)
    (asserts! (>= simulation-duration u1) ERR_INVALID_PARAMS)
    (asserts! (<= (get min temperature-range) (get max temperature-range)) ERR_INVALID_PARAMS)
    (asserts! (<= (get min ph-range) (get max ph-range)) ERR_INVALID_PARAMS)
    
    ;; Store simulation data
    (map-set simulations
      { simulation-id: simulation-id }
      {
        creator: tx-sender,
        organism-name: organism-name,
        description: description,
        status: "created",
        environment-type: environment-type,
        population-size: population-size,
        simulation-duration: simulation-duration,
        created-at: current-time,
        started-at: none,
        completed-at: none,
        cost-paid: total-cost,
        accuracy-score: none,
        confidence-level: none
      }
    )
    
    ;; Store parameters
    (map-set simulation-parameters
      { simulation-id: simulation-id }
      {
        genetic-circuit-id: genetic-circuit-id,
        nutrient-levels: nutrient-levels,
        temperature-range: temperature-range,
        ph-range: ph-range,
        oxygen-level: oxygen-level,
        pressure: pressure,
        light-conditions: light-conditions,
        toxin-presence: toxin-presence,
        competition-species: competition-species
      }
    )
    
    ;; Update counters
    (var-set next-simulation-id (+ simulation-id u1))
    (var-set total-simulations (+ (var-get total-simulations) u1))
    
    ;; Update user history
    (update-user-simulation-count tx-sender)
    
    (ok simulation-id)
  )
)

;; Start a simulation (requires payment)
(define-public (start-simulation (simulation-id uint))
  (let (
    (simulation (unwrap! (map-get? simulations { simulation-id: simulation-id }) ERR_NOT_FOUND))
    (cost (get cost-paid simulation))
    (current-time u1)
  )
    (asserts! (is-eq tx-sender (get creator simulation)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status simulation) "created") ERR_SIMULATION_RUNNING)
    (asserts! (not (var-get simulator-paused)) ERR_UNAUTHORIZED)
    
    ;; Transfer payment
    (try! (stx-transfer? cost tx-sender CONTRACT_OWNER))
    
    ;; Update simulation status
    (map-set simulations
      { simulation-id: simulation-id }
      (merge simulation {
        status: "running",
        started-at: (some current-time)
      })
    )
    
    ;; Update counters
    (var-set active-simulations (+ (var-get active-simulations) u1))
    (var-set total-simulation-hours (+ (var-get total-simulation-hours) (get simulation-duration simulation)))
    
    ;; Update user credits spent
    (update-user-credits-spent tx-sender cost)
    
    (ok true)
  )
)

;; Complete simulation with results (admin function)
(define-public (complete-simulation
    (simulation-id uint)
    (growth-rate uint)
    (survival-rate uint)
    (reproduction-cycles uint)
    (metabolic-efficiency uint)
    (mutation-probability uint)
    (environmental-adaptation uint)
    (risk-assessment uint)
    (behavioral-patterns (list 10 (string-ascii 32)))
    (predicted-lifespan uint)
    (containment-effectiveness uint)
    (accuracy-score uint)
    (confidence-level uint)
  )
  (let (
    (simulation (unwrap! (map-get? simulations { simulation-id: simulation-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status simulation) "running") ERR_INVALID_STATUS)
    (asserts! (<= accuracy-score u100) ERR_INVALID_PARAMS)
    (asserts! (<= confidence-level u100) ERR_INVALID_PARAMS)
    (asserts! (<= risk-assessment u10) ERR_INVALID_PARAMS)
    
    ;; Store results
    (map-set simulation-results
      { simulation-id: simulation-id }
      {
        growth-rate: growth-rate,
        survival-rate: survival-rate,
        reproduction-cycles: reproduction-cycles,
        metabolic-efficiency: metabolic-efficiency,
        mutation-probability: mutation-probability,
        environmental-adaptation: environmental-adaptation,
        risk-assessment: risk-assessment,
        behavioral-patterns: behavioral-patterns,
        predicted-lifespan: predicted-lifespan,
        containment-effectiveness: containment-effectiveness
      }
    )
    
    ;; Update simulation status
    (map-set simulations
      { simulation-id: simulation-id }
      (merge simulation {
        status: "completed",
        completed-at: (some current-time),
        accuracy-score: (some accuracy-score),
        confidence-level: (some confidence-level)
      })
    )
    
    ;; Update counters
    (var-set active-simulations (- (var-get active-simulations) u1))
    
    (ok true)
  )
)

;; Submit feedback on simulation accuracy
(define-public (submit-feedback
    (simulation-id uint)
    (accuracy-rating uint)
    (usefulness-rating uint)
    (feedback-text (string-ascii 256))
    (real-world-comparison (optional uint))
  )
  (let (
    (simulation (unwrap! (map-get? simulations { simulation-id: simulation-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (is-eq (get status simulation) "completed") ERR_INVALID_STATUS)
    (asserts! (<= accuracy-rating u5) ERR_INVALID_PARAMS)
    (asserts! (>= accuracy-rating u1) ERR_INVALID_PARAMS)
    (asserts! (<= usefulness-rating u5) ERR_INVALID_PARAMS)
    (asserts! (>= usefulness-rating u1) ERR_INVALID_PARAMS)
    
    ;; Store feedback
    (map-set simulation-feedback
      { simulation-id: simulation-id, reviewer: tx-sender }
      {
        accuracy-rating: accuracy-rating,
        usefulness-rating: usefulness-rating,
        feedback-text: feedback-text,
        real-world-comparison: real-world-comparison,
        submitted-at: current-time
      }
    )
    
    ;; Update user successful predictions if high rating
    (if (>= accuracy-rating u4)
      (update-user-successful-predictions (get creator simulation))
      true
    )
    
    (ok true)
  )
)

;; Create environment template
(define-public (create-environment-template
    (name (string-ascii 32))
    (description (string-ascii 128))
    (difficulty-level uint)
    (cost-multiplier uint)
  )
  (let (
    (env-id (var-get next-simulation-id)) ;; Reuse counter for simplicity
  )
    (asserts! (<= difficulty-level u10) ERR_INVALID_PARAMS)
    (asserts! (>= cost-multiplier u50) ERR_INVALID_PARAMS) ;; Min 50% of base cost
    (asserts! (<= cost-multiplier u500) ERR_INVALID_PARAMS) ;; Max 5x base cost
    
    (map-set environment-templates
      { environment-id: env-id }
      {
        name: name,
        description: description,
        difficulty-level: difficulty-level,
        cost-multiplier: cost-multiplier,
        success-rate: u0,
        created-by: tx-sender,
        usage-count: u0,
        validated: false
      }
    )
    
    (ok env-id)
  )
)

;; Cancel simulation (if not started)
(define-public (cancel-simulation (simulation-id uint))
  (let (
    (simulation (unwrap! (map-get? simulations { simulation-id: simulation-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get creator simulation)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status simulation) "created") ERR_INVALID_STATUS)
    
    (map-set simulations
      { simulation-id: simulation-id }
      (merge simulation { status: "cancelled" })
    )
    
    (ok true)
  )
)

;; read only functions

;; Get simulation details
(define-read-only (get-simulation (simulation-id uint))
  (map-get? simulations { simulation-id: simulation-id })
)

;; Get simulation parameters
(define-read-only (get-simulation-parameters (simulation-id uint))
  (map-get? simulation-parameters { simulation-id: simulation-id })
)

;; Get simulation results
(define-read-only (get-simulation-results (simulation-id uint))
  (map-get? simulation-results { simulation-id: simulation-id })
)

;; Get user simulation history
(define-read-only (get-user-history (user principal))
  (map-get? user-simulation-history { user: user })
)

;; Get environment template
(define-read-only (get-environment-template (environment-id uint))
  (map-get? environment-templates { environment-id: environment-id })
)

;; Get simulation feedback
(define-read-only (get-feedback (simulation-id uint) (reviewer principal))
  (map-get? simulation-feedback { simulation-id: simulation-id, reviewer: reviewer })
)

;; Get simulator statistics
(define-read-only (get-simulator-stats)
  {
    total-simulations: (var-get total-simulations),
    active-simulations: (var-get active-simulations),
    total-simulation-hours: (var-get total-simulation-hours),
    simulator-paused: (var-get simulator-paused)
  }
)

;; Calculate simulation cost
(define-read-only (calculate-cost (duration uint) (environment-multiplier uint))
  (let (
    (base-cost (* duration SIMULATION_COST_PER_HOUR))
    (multiplier (if (> environment-multiplier u0) environment-multiplier u100))
  )
    (/ (* base-cost multiplier) u100)
  )
)

;; Check if simulation is accessible by user
(define-read-only (can-access-simulation? (simulation-id uint) (user principal))
  (match (map-get? simulations { simulation-id: simulation-id })
    simulation
      (or 
        (is-eq user (get creator simulation))
        (is-eq user CONTRACT_OWNER)
      )
    false
  )
)

;; private functions

;; Update user simulation count
(define-private (update-user-simulation-count (user principal))
  (let (
    (current-history (default-to
      {
        total-simulations: u0,
        successful-predictions: u0,
        credits-spent: u0,
        accuracy-rating: u0,
        preferred-environments: (list),
        researcher-level: u1
      }
      (map-get? user-simulation-history { user: user })
    ))
  )
    (map-set user-simulation-history
      { user: user }
      (merge current-history {
        total-simulations: (+ (get total-simulations current-history) u1)
      })
    )
  )
)

;; Update user credits spent
(define-private (update-user-credits-spent (user principal) (amount uint))
  (let (
    (current-history (default-to
      {
        total-simulations: u0,
        successful-predictions: u0,
        credits-spent: u0,
        accuracy-rating: u0,
        preferred-environments: (list),
        researcher-level: u1
      }
      (map-get? user-simulation-history { user: user })
    ))
  )
    (map-set user-simulation-history
      { user: user }
      (merge current-history {
        credits-spent: (+ (get credits-spent current-history) amount)
      })
    )
  )
)

;; Update user successful predictions
(define-private (update-user-successful-predictions (user principal))
  (let (
    (current-history (default-to
      {
        total-simulations: u0,
        successful-predictions: u0,
        credits-spent: u0,
        accuracy-rating: u0,
        preferred-environments: (list),
        researcher-level: u1
      }
      (map-get? user-simulation-history { user: user })
    ))
  )
    (map-set user-simulation-history
      { user: user }
      (merge current-history {
        successful-predictions: (+ (get successful-predictions current-history) u1),
        researcher-level: (+ (get researcher-level current-history) u1)
      })
    )
  )
)

