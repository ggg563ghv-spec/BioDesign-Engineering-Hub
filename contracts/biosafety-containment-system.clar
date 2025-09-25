;; biosafety-containment-system
;; Monitoring and containment protocols with kill switches and tracking mechanisms

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_INVALID_PARAMS (err u400))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant ERR_SYSTEM_LOCKED (err u403))
(define-constant ERR_INVALID_STATUS (err u411))
(define-constant CRITICAL_RISK_THRESHOLD u8)
(define-constant MAX_CONTAINMENT_BREACH_TIME u24) ;; 24 hours

;; data vars
(define-data-var next-organism-id uint u1)
(define-data-var next-incident-id uint u1)
(define-data-var system-emergency-mode bool false)
(define-data-var total-organisms-tracked uint u0)
(define-data-var active-containment-breaches uint u0)
(define-data-var total-incidents uint u0)

;; data maps
(define-map tracked-organisms
  { organism-id: uint }
  {
    creator: principal,
    name: (string-ascii 64),
    genetic-circuit-id: (optional uint),
    risk-level: uint,
    containment-status: (string-ascii 16),
    location: (string-ascii 64),
    last-monitored: uint,
    kill-switch-active: bool,
    kill-switch-triggered: bool,
    population-estimate: uint,
    created-at: uint,
    containment-protocol: (string-ascii 32)
  }
)

(define-map kill-switches
  { organism-id: uint }
  {
    switch-type: (string-ascii 32),
    trigger-conditions: (list 5 (string-ascii 64)),
    activation-method: (string-ascii 32),
    effectiveness-rating: uint,
    backup-switches: uint,
    last-tested: uint,
    auto-trigger-enabled: bool,
    manual-override: bool
  }
)

(define-map monitoring-stations
  { station-id: uint }
  {
    location: (string-ascii 64),
    operator: principal,
    organisms-monitored: (list 20 uint),
    sensor-types: (list 10 (string-ascii 32)),
    last-report: uint,
    operational: bool,
    alert-threshold: uint,
    automated-response: bool
  }
)

(define-map safety-incidents
  { incident-id: uint }
  {
    organism-id: uint,
    incident-type: (string-ascii 32),
    severity: uint,
    description: (string-ascii 256),
    location: (string-ascii 64),
    reported-by: principal,
    reported-at: uint,
    resolved: bool,
    resolution-time: (optional uint),
    containment-actions: (list 5 (string-ascii 64))
  }
)

(define-map containment-protocols
  { protocol-id: uint }
  {
    name: (string-ascii 32),
    description: (string-ascii 256),
    risk-level: uint,
    containment-measures: (list 10 (string-ascii 64)),
    emergency-procedures: (list 5 (string-ascii 64)),
    required-equipment: (list 5 (string-ascii 32)),
    approval-status: (string-ascii 16),
    created-by: principal,
    usage-count: uint
  }
)

(define-map biosafety-certificates
  { certificate-id: uint }
  {
    holder: principal,
    certificate-type: (string-ascii 32),
    level: uint,
    valid-until: uint,
    issuing-authority: (string-ascii 64),
    verified: bool,
    restrictions: (list 5 (string-ascii 64))
  }
)

;; public functions

;; Register a new organism for tracking
(define-public (register-organism
    (name (string-ascii 64))
    (genetic-circuit-id (optional uint))
    (risk-level uint)
    (location (string-ascii 64))
    (population-estimate uint)
    (containment-protocol (string-ascii 32))
  )
  (let (
    (organism-id (var-get next-organism-id))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (not (var-get system-emergency-mode)) ERR_SYSTEM_LOCKED)
    (asserts! (<= risk-level u10) ERR_INVALID_PARAMS)
    (asserts! (>= risk-level u1) ERR_INVALID_PARAMS)
    (asserts! (> population-estimate u0) ERR_INVALID_PARAMS)
    
    ;; Register organism
    (map-set tracked-organisms
      { organism-id: organism-id }
      {
        creator: tx-sender,
        name: name,
        genetic-circuit-id: genetic-circuit-id,
        risk-level: risk-level,
        containment-status: "contained",
        location: location,
        last-monitored: current-time,
        kill-switch-active: false,
        kill-switch-triggered: false,
        population-estimate: population-estimate,
        created-at: current-time,
        containment-protocol: containment-protocol
      }
    )
    
    ;; Update counters
    (var-set next-organism-id (+ organism-id u1))
    (var-set total-organisms-tracked (+ (var-get total-organisms-tracked) u1))
    
    ;; Auto-trigger emergency mode for high-risk organisms
    (if (>= risk-level CRITICAL_RISK_THRESHOLD)
      (var-set system-emergency-mode true)
      true
    )
    
    (ok organism-id)
  )
)

;; Install kill switch for organism
(define-public (install-kill-switch
    (organism-id uint)
    (switch-type (string-ascii 32))
    (trigger-conditions (list 5 (string-ascii 64)))
    (activation-method (string-ascii 32))
    (effectiveness-rating uint)
    (backup-switches uint)
  )
  (let (
    (organism (unwrap! (map-get? tracked-organisms { organism-id: organism-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (is-eq tx-sender (get creator organism)) ERR_UNAUTHORIZED)
    (asserts! (<= effectiveness-rating u100) ERR_INVALID_PARAMS)
    (asserts! (>= effectiveness-rating u70) ERR_INVALID_PARAMS) ;; Minimum 70% effectiveness
    (asserts! (<= backup-switches u5) ERR_INVALID_PARAMS)
    
    ;; Install kill switch
    (map-set kill-switches
      { organism-id: organism-id }
      {
        switch-type: switch-type,
        trigger-conditions: trigger-conditions,
        activation-method: activation-method,
        effectiveness-rating: effectiveness-rating,
        backup-switches: backup-switches,
        last-tested: current-time,
        auto-trigger-enabled: true,
        manual-override: false
      }
    )
    
    ;; Update organism status
    (map-set tracked-organisms
      { organism-id: organism-id }
      (merge organism {
        kill-switch-active: true,
        last-monitored: current-time
      })
    )
    
    (ok true)
  )
)

;; Trigger kill switch
(define-public (trigger-kill-switch (organism-id uint) (emergency bool))
  (let (
    (organism (unwrap! (map-get? tracked-organisms { organism-id: organism-id }) ERR_NOT_FOUND))
    (kill-switch (unwrap! (map-get? kill-switches { organism-id: organism-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (or
      (is-eq tx-sender (get creator organism))
      (is-eq tx-sender CONTRACT_OWNER)
      emergency
    ) ERR_UNAUTHORIZED)
    (asserts! (get kill-switch-active organism) ERR_INVALID_STATUS)
    (asserts! (not (get kill-switch-triggered organism)) ERR_INVALID_STATUS)
    
    ;; Trigger kill switch
    (map-set tracked-organisms
      { organism-id: organism-id }
      (merge organism {
        kill-switch-triggered: true,
        containment-status: "terminated",
        last-monitored: current-time
      })
    )
    
    ;; Log incident if emergency trigger
    (if emergency
      (begin
        (report-incident organism-id "emergency-termination" u10 "Emergency kill switch activation" (get location organism))
        (var-set system-emergency-mode true)
      )
      true
    )
    
    (ok true)
  )
)

;; Report safety incident
(define-public (report-incident
    (organism-id uint)
    (incident-type (string-ascii 32))
    (severity uint)
    (description (string-ascii 256))
    (location (string-ascii 64))
  )
  (let (
    (incident-id (var-get next-incident-id))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (map-get? tracked-organisms { organism-id: organism-id }) ERR_NOT_FOUND)
    (asserts! (<= severity u10) ERR_INVALID_PARAMS)
    (asserts! (>= severity u1) ERR_INVALID_PARAMS)
    
    ;; Create incident report
    (map-set safety-incidents
      { incident-id: incident-id }
      {
        organism-id: organism-id,
        incident-type: incident-type,
        severity: severity,
        description: description,
        location: location,
        reported-by: tx-sender,
        reported-at: current-time,
        resolved: false,
        resolution-time: none,
        containment-actions: (list)
      }
    )
    
    ;; Update counters
    (var-set next-incident-id (+ incident-id u1))
    (var-set total-incidents (+ (var-get total-incidents) u1))
    
    ;; Auto-trigger containment breach if severe
    (if (>= severity u8)
      (begin
        (var-set active-containment-breaches (+ (var-get active-containment-breaches) u1))
        (var-set system-emergency-mode true)
      )
      true
    )
    
    (ok incident-id)
  )
)

;; Update organism monitoring status
(define-public (update-monitoring-status
    (organism-id uint)
    (containment-status (string-ascii 16))
    (population-estimate uint)
    (location (string-ascii 64))
  )
  (let (
    (organism (unwrap! (map-get? tracked-organisms { organism-id: organism-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (or
      (is-eq tx-sender (get creator organism))
      (is-eq tx-sender CONTRACT_OWNER)
    ) ERR_UNAUTHORIZED)
    (asserts! (> population-estimate u0) ERR_INVALID_PARAMS)
    
    ;; Update organism status
    (map-set tracked-organisms
      { organism-id: organism-id }
      (merge organism {
        containment-status: containment-status,
        population-estimate: population-estimate,
        location: location,
        last-monitored: current-time
      })
    )
    
    ;; Check for containment breach
    (if (is-eq containment-status "breached")
      (begin
        (var-set active-containment-breaches (+ (var-get active-containment-breaches) u1))
        (report-incident organism-id "containment-breach" u9 "Organism containment has been breached" location)
      )
      true
    )
    
    (ok true)
  )
)

;; Resolve safety incident
(define-public (resolve-incident
    (incident-id uint)
    (containment-actions (list 5 (string-ascii 64)))
  )
  (let (
    (incident (unwrap! (map-get? safety-incidents { incident-id: incident-id }) ERR_NOT_FOUND))
    (current-time (unwrap! (get-block-info? time (- u1 u1)) ERR_INVALID_STATUS))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (not (get resolved incident)) ERR_INVALID_STATUS)
    
    ;; Mark incident as resolved
    (map-set safety-incidents
      { incident-id: incident-id }
      (merge incident {
        resolved: true,
        resolution-time: (some current-time),
        containment-actions: containment-actions
      })
    )
    
    ;; Update breach counter if containment breach
    (if (is-eq (get incident-type incident) "containment-breach")
      (var-set active-containment-breaches (- (var-get active-containment-breaches) u1))
      true
    )
    
    (ok true)
  )
)

;; Create containment protocol
(define-public (create-containment-protocol
    (name (string-ascii 32))
    (description (string-ascii 256))
    (risk-level uint)
    (containment-measures (list 10 (string-ascii 64)))
    (emergency-procedures (list 5 (string-ascii 64)))
    (required-equipment (list 5 (string-ascii 32)))
  )
  (let (
    (protocol-id (var-get next-incident-id)) ;; Reuse counter
  )
    (asserts! (<= risk-level u10) ERR_INVALID_PARAMS)
    (asserts! (>= risk-level u1) ERR_INVALID_PARAMS)
    
    (map-set containment-protocols
      { protocol-id: protocol-id }
      {
        name: name,
        description: description,
        risk-level: risk-level,
        containment-measures: containment-measures,
        emergency-procedures: emergency-procedures,
        required-equipment: required-equipment,
        approval-status: "pending",
        created-by: tx-sender,
        usage-count: u0
      }
    )
    
    (ok protocol-id)
  )
)

;; read only functions

;; Get organism details
(define-read-only (get-organism (organism-id uint))
  (map-get? tracked-organisms { organism-id: organism-id })
)

;; Get kill switch details
(define-read-only (get-kill-switch (organism-id uint))
  (map-get? kill-switches { organism-id: organism-id })
)

;; Get incident details
(define-read-only (get-incident (incident-id uint))
  (map-get? safety-incidents { incident-id: incident-id })
)

;; Get containment protocol
(define-read-only (get-containment-protocol (protocol-id uint))
  (map-get? containment-protocols { protocol-id: protocol-id })
)

;; Get system status
(define-read-only (get-system-status)
  {
    total-organisms-tracked: (var-get total-organisms-tracked),
    active-containment-breaches: (var-get active-containment-breaches),
    total-incidents: (var-get total-incidents),
    system-emergency-mode: (var-get system-emergency-mode)
  }
)

;; Check if organism needs immediate attention
(define-read-only (needs-immediate-attention? (organism-id uint))
  (match (map-get? tracked-organisms { organism-id: organism-id })
    organism
      (let (
        (current-time (unwrap! (get-block-info? time (- u1 u1)) u0))
        (time-since-monitoring (- current-time (get last-monitored organism)))
      )
        (or
          (>= (get risk-level organism) CRITICAL_RISK_THRESHOLD)
          (> time-since-monitoring u3600) ;; 1 hour without monitoring
          (is-eq (get containment-status organism) "breached")
          (and (not (get kill-switch-active organism)) (>= (get risk-level organism) u6))
        )
      )
    false
  )
)

;; Get organisms by risk level
(define-read-only (count-organisms-by-risk (min-risk uint))
  ;; This would require iteration in a real implementation
  ;; Simplified version returns total count
  (var-get total-organisms-tracked)
)

;; Check containment effectiveness
(define-read-only (get-containment-effectiveness (organism-id uint))
  (match (map-get? kill-switches { organism-id: organism-id })
    kill-switch
      (let (
        (base-effectiveness (get effectiveness-rating kill-switch))
        (backup-bonus (* (get backup-switches kill-switch) u5))
      )
        (min (+ base-effectiveness backup-bonus) u100)
      )
    u0
  )
)

;; private functions

;; Auto-trigger emergency protocols for high-risk situations
(define-private (auto-trigger-emergency (organism-id uint))
  (let (
    (organism (unwrap! (map-get? tracked-organisms { organism-id: organism-id }) false))
  )
    (if (>= (get risk-level organism) CRITICAL_RISK_THRESHOLD)
      (begin
        (var-set system-emergency-mode true)
        true
      )
      false
    )
  )
)

