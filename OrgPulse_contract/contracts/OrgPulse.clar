;; OrgPulse - Organizational Governance Contract
;; Facilitates internal policy adoption, strategic-planning votes,
;; and institutional governance at the org level.

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-NOT-FOUND             (err u101))
(define-constant ERR-ALREADY-EXISTS        (err u102))
(define-constant ERR-INVALID-PARAM         (err u103))
(define-constant ERR-PROPOSAL-CLOSED       (err u104))
(define-constant ERR-PROPOSAL-ACTIVE       (err u105))
(define-constant ERR-ALREADY-VOTED         (err u106))
(define-constant ERR-NOT-MEMBER            (err u107))
(define-constant ERR-QUORUM-NOT-MET        (err u108))
(define-constant ERR-VOTING-NOT-ENDED      (err u109))
(define-constant ERR-ALREADY-EXECUTED      (err u110))
(define-constant ERR-MEMBER-SUSPENDED      (err u111))
(define-constant ERR-DEPT-NOT-FOUND        (err u112))
(define-constant ERR-DELEGATE-LOOP         (err u113))
(define-constant ERR-MAX-MEMBERS-REACHED   (err u114))

;; Proposal types
(define-constant PROPOSAL-TYPE-POLICY    u1)
(define-constant PROPOSAL-TYPE-STRATEGIC u2)
(define-constant PROPOSAL-TYPE-ELECTION  u3)
(define-constant PROPOSAL-TYPE-BUDGET    u4)
(define-constant PROPOSAL-TYPE-AMENDMENT u5)

;; Proposal statuses
(define-constant STATUS-DRAFT    u0)
(define-constant STATUS-ACTIVE   u1)
(define-constant STATUS-PASSED   u2)
(define-constant STATUS-REJECTED u3)
(define-constant STATUS-EXECUTED u4)
(define-constant STATUS-CANCELED u5)

;; Vote choices
(define-constant VOTE-FOR     u1)
(define-constant VOTE-AGAINST u2)
(define-constant VOTE-ABSTAIN u3)

;; Role levels
(define-constant ROLE-MEMBER  u1)
(define-constant ROLE-OFFICER u2)
(define-constant ROLE-ADMIN   u3)

;; Limits
(define-constant MAX-MEMBERS           u500)
(define-constant MIN-VOTING-PERIOD     u144)    ;; ~1 day in blocks
(define-constant MAX-VOTING-PERIOD     u20160)  ;; ~140 days in blocks
(define-constant DEFAULT-QUORUM-PCT    u51)     ;; 51 percent
(define-constant DEFAULT-APPROVAL-PCT  u51)     ;; simple majority

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var proposal-nonce     uint u0)
(define-data-var department-nonce   uint u0)
(define-data-var member-count       uint u0)
(define-data-var org-name           (string-ascii 80) "OrgPulse DAO")
(define-data-var org-quorum-pct     uint DEFAULT-QUORUM-PCT)
(define-data-var org-approval-pct   uint DEFAULT-APPROVAL-PCT)
(define-data-var governance-paused  bool false)
(define-data-var policy-nonce       uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Members
(define-map members
  { member: principal }
  {
    role:              uint,
    dept-id:           uint,
    voting-weight:     uint,
    joined-at:         uint,
    is-active:         bool,
    is-suspended:      bool,
    delegate:          (optional principal),
    proposals-created: uint,
    votes-cast:        uint
  }
)

;; Departments
(define-map departments
  { dept-id: uint }
  {
    name:       (string-ascii 80),
    head:       (optional principal),
    created-at: uint,
    is-active:  bool
  }
)

;; Proposals
(define-map proposals
  { proposal-id: uint }
  {
    title:          (string-ascii 80),
    description:    (string-ascii 256),
    proposal-type:  uint,
    proposer:       principal,
    dept-id:        uint,
    status:         uint,
    votes-for:      uint,
    votes-against:  uint,
    votes-abstain:  uint,
    total-weight:   uint,
    quorum-pct:     uint,
    approval-pct:   uint,
    start-block:    uint,
    end-block:      uint,
    executed-at:    (optional uint),
    created-at:     uint
  }
)

;; Vote records - tracks whether an address has voted on a proposal
(define-map vote-records
  { proposal-id: uint, voter: principal }
  {
    choice:    uint,
    weight:    uint,
    voted-at:  uint,
    delegated: bool
  }
)

;; Policy registry - stores passed policy proposals
(define-map policy-registry
  { policy-id: uint }
  {
    proposal-id:   uint,
    title:         (string-ascii 80),
    adopted-at:    uint,
    is-superseded: bool,
    superseded-by: (optional uint)
  }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (get-member-role (who principal))
  (match (map-get? members { member: who })
    m (get role m)
    u0
  )
)

(define-private (is-admin (who principal))
  (>= (get-member-role who) ROLE-ADMIN)
)

(define-private (is-officer-or-above (who principal))
  (>= (get-member-role who) ROLE-OFFICER)
)

(define-private (is-active-member (who principal))
  (match (map-get? members { member: who })
    m (and (get is-active m) (not (get is-suspended m)))
    false
  )
)

(define-private (get-voting-weight (who principal))
  (match (map-get? members { member: who })
    m (if (and (get is-active m) (not (get is-suspended m)))
          (get voting-weight m)
          u0)
    u0
  )
)

(define-private (proposal-is-voting-open (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    p (and
        (is-eq (get status p) STATUS-ACTIVE)
        (>= stacks-block-height (get start-block p))
        (<= stacks-block-height (get end-block p)))
    false
  )
)

;; Returns true if numerator/denominator >= pct/100
(define-private (pct-of (numerator uint) (denominator uint) (pct uint))
  (if (is-eq denominator u0)
    false
    (>= (* numerator u100) (* denominator pct))
  )
)

;; ============================================================
;; ORGANIZATION MANAGEMENT
;; ============================================================

;; Update organization name (admin only)
(define-public (set-org-name (name (string-ascii 80)))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (var-set org-name name)
    (ok true)
  )
)

;; Update org-wide quorum and approval thresholds (admin only)
(define-public (set-governance-params (quorum-pct uint) (approval-pct uint))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= quorum-pct u1) (<= quorum-pct u100)) ERR-INVALID-PARAM)
    (asserts! (and (>= approval-pct u1) (<= approval-pct u100)) ERR-INVALID-PARAM)
    (var-set org-quorum-pct quorum-pct)
    (var-set org-approval-pct approval-pct)
    (ok true)
  )
)

;; Pause / unpause governance (contract owner only)
(define-public (set-governance-paused (paused bool))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set governance-paused paused)
    (ok true)
  )
)

;; ============================================================
;; DEPARTMENT MANAGEMENT
;; ============================================================

(define-public (create-department (name (string-ascii 80)))
  (let
    (
      (dept-id (+ (var-get department-nonce) u1))
    )
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (map-set departments
      { dept-id: dept-id }
      {
        name:       name,
        head:       none,
        created-at: stacks-block-height,
        is-active:  true
      }
    )
    (var-set department-nonce dept-id)
    (ok dept-id)
  )
)

(define-public (set-department-head (dept-id uint) (head principal))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? departments { dept-id: dept-id })) ERR-DEPT-NOT-FOUND)
    (asserts! (is-active-member head) ERR-NOT-MEMBER)
    (map-set departments
      { dept-id: dept-id }
      (merge (unwrap-panic (map-get? departments { dept-id: dept-id }))
             { head: (some head) })
    )
    (ok true)
  )
)

(define-public (deactivate-department (dept-id uint))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? departments { dept-id: dept-id })) ERR-DEPT-NOT-FOUND)
    (map-set departments
      { dept-id: dept-id }
      (merge (unwrap-panic (map-get? departments { dept-id: dept-id }))
             { is-active: false })
    )
    (ok true)
  )
)

;; ============================================================
;; MEMBER MANAGEMENT
;; ============================================================

;; Add a new member (admin or contract owner)
(define-public (add-member
    (member principal)
    (role uint)
    (dept-id uint)
    (voting-weight uint))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? members { member: member })) ERR-ALREADY-EXISTS)
    (asserts! (< (var-get member-count) MAX-MEMBERS) ERR-MAX-MEMBERS-REACHED)
    (asserts! (and (>= role ROLE-MEMBER) (<= role ROLE-ADMIN)) ERR-INVALID-PARAM)
    (asserts! (>= voting-weight u1) ERR-INVALID-PARAM)
    (map-set members
      { member: member }
      {
        role:              role,
        dept-id:           dept-id,
        voting-weight:     voting-weight,
        joined-at:         stacks-block-height,
        is-active:         true,
        is-suspended:      false,
        delegate:          none,
        proposals-created: u0,
        votes-cast:        u0
      }
    )
    (var-set member-count (+ (var-get member-count) u1))
    (ok true)
  )
)

;; Deactivate a member
(define-public (remove-member (member principal))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? members { member: member })) ERR-NOT-FOUND)
    (map-set members
      { member: member }
      (merge (unwrap-panic (map-get? members { member: member }))
             { is-active: false })
    )
    (var-set member-count (- (var-get member-count) u1))
    (ok true)
  )
)

;; Suspend a member (prevents voting and proposals)
(define-public (suspend-member (member principal))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? members { member: member })) ERR-NOT-FOUND)
    (map-set members
      { member: member }
      (merge (unwrap-panic (map-get? members { member: member }))
             { is-suspended: true })
    )
    (ok true)
  )
)

;; Reinstate a suspended member
(define-public (reinstate-member (member principal))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? members { member: member })) ERR-NOT-FOUND)
    (map-set members
      { member: member }
      (merge (unwrap-panic (map-get? members { member: member }))
             { is-suspended: false })
    )
    (ok true)
  )
)

;; Update member role (admin only; cannot self-modify role)
(define-public (set-member-role (member principal) (new-role uint))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq member tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? members { member: member })) ERR-NOT-FOUND)
    (asserts! (and (>= new-role ROLE-MEMBER) (<= new-role ROLE-ADMIN)) ERR-INVALID-PARAM)
    (map-set members
      { member: member }
      (merge (unwrap-panic (map-get? members { member: member }))
             { role: new-role })
    )
    (ok true)
  )
)

;; Update member voting weight (admin only)
(define-public (set-voting-weight (member principal) (weight uint))
  (begin
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? members { member: member })) ERR-NOT-FOUND)
    (asserts! (>= weight u1) ERR-INVALID-PARAM)
    (map-set members
      { member: member }
      (merge (unwrap-panic (map-get? members { member: member }))
             { voting-weight: weight })
    )
    (ok true)
  )
)

;; A member sets their vote delegate (one level only to prevent loops)
(define-public (set-delegate (delegate (optional principal)))
  (let ((caller-data (unwrap! (map-get? members { member: tx-sender }) ERR-NOT-MEMBER)))
    (asserts! (get is-active caller-data) ERR-NOT-MEMBER)
    (asserts! (not (get is-suspended caller-data)) ERR-MEMBER-SUSPENDED)
    (match delegate
      d (begin
          (asserts! (not (is-eq d tx-sender)) ERR-DELEGATE-LOOP)
          (asserts! (is-active-member d) ERR-NOT-MEMBER)
          ;; Ensure proposed delegate does not already delegate back to caller
          (asserts!
            (match (map-get? members { member: d })
              dm (not (is-eq (default-to tx-sender (get delegate dm)) tx-sender))
              true)
            ERR-DELEGATE-LOOP)
          true)
      true
    )
    (map-set members
      { member: tx-sender }
      (merge caller-data { delegate: delegate })
    )
    (ok true)
  )
)

;; ============================================================
;; PROPOSAL LIFECYCLE
;; ============================================================

;; Create a proposal
;; - Policy and budget proposals require officer role or above
;; - Amendment proposals require admin role
;; - All other proposal types are open to any active member
(define-public (create-proposal
    (title         (string-ascii 80))
    (description   (string-ascii 256))
    (proposal-type uint)
    (dept-id       uint)
    (voting-period uint)
    (quorum-pct    uint)
    (approval-pct  uint))
  (let
    (
      (proposal-id  (+ (var-get proposal-nonce) u1))
      (caller-data  (unwrap! (map-get? members { member: tx-sender }) ERR-NOT-MEMBER))
    )
    (asserts! (not (var-get governance-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active caller-data) ERR-NOT-MEMBER)
    (asserts! (not (get is-suspended caller-data)) ERR-MEMBER-SUSPENDED)
    (asserts!
      (if (or (is-eq proposal-type PROPOSAL-TYPE-POLICY)
              (is-eq proposal-type PROPOSAL-TYPE-BUDGET))
        (is-officer-or-above tx-sender)
        true)
      ERR-NOT-AUTHORIZED)
    (asserts!
      (if (is-eq proposal-type PROPOSAL-TYPE-AMENDMENT)
        (is-admin tx-sender)
        true)
      ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (asserts! (> (len description) u0) ERR-INVALID-PARAM)
    (asserts! (and (>= proposal-type u1) (<= proposal-type u5)) ERR-INVALID-PARAM)
    (asserts! (and (>= voting-period MIN-VOTING-PERIOD) (<= voting-period MAX-VOTING-PERIOD))
              ERR-INVALID-PARAM)
    (asserts! (and (>= quorum-pct u1) (<= quorum-pct u100)) ERR-INVALID-PARAM)
    (asserts! (and (>= approval-pct u1) (<= approval-pct u100)) ERR-INVALID-PARAM)
    (map-set proposals
      { proposal-id: proposal-id }
      {
        title:         title,
        description:   description,
        proposal-type: proposal-type,
        proposer:      tx-sender,
        dept-id:       dept-id,
        status:        STATUS-DRAFT,
        votes-for:     u0,
        votes-against: u0,
        votes-abstain: u0,
        total-weight:  u0,
        quorum-pct:    quorum-pct,
        approval-pct:  approval-pct,
        start-block:   u0,
        end-block:     u0,
        executed-at:   none,
        created-at:    stacks-block-height
      }
    )
    (map-set members
      { member: tx-sender }
      (merge caller-data
             { proposals-created: (+ (get proposals-created caller-data) u1) })
    )
    (var-set proposal-nonce proposal-id)
    (ok proposal-id)
  )
)

;; Activate a draft proposal, starting the voting window
(define-public (activate-proposal (proposal-id uint) (voting-period uint))
  (let
    (
      (p (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    )
    (asserts! (not (var-get governance-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status p) STATUS-DRAFT) ERR-PROPOSAL-ACTIVE)
    (asserts!
      (or (is-eq tx-sender (get proposer p))
          (is-officer-or-above tx-sender))
      ERR-NOT-AUTHORIZED)
    (asserts! (and (>= voting-period MIN-VOTING-PERIOD) (<= voting-period MAX-VOTING-PERIOD))
              ERR-INVALID-PARAM)
    (map-set proposals
      { proposal-id: proposal-id }
      (merge p
             {
               status:      STATUS-ACTIVE,
               start-block: stacks-block-height,
               end-block:   (+ stacks-block-height voting-period)
             })
    )
    (ok true)
  )
)

;; Cancel a proposal (proposer, admin, or contract owner)
(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (p (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    )
    (asserts!
      (or (is-eq tx-sender (get proposer p))
          (is-admin tx-sender)
          (is-contract-owner))
      ERR-NOT-AUTHORIZED)
    (asserts!
      (or (is-eq (get status p) STATUS-DRAFT)
          (is-eq (get status p) STATUS-ACTIVE))
      ERR-PROPOSAL-CLOSED)
    (map-set proposals
      { proposal-id: proposal-id }
      (merge p { status: STATUS-CANCELED })
    )
    (ok true)
  )
)

;; ============================================================
;; VOTING
;; ============================================================

;; Cast a direct vote on an active proposal
(define-public (cast-vote (proposal-id uint) (choice uint))
  (let
    (
      (p          (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (member-d   (unwrap! (map-get? members { member: tx-sender }) ERR-NOT-MEMBER))
      (weight     (get-voting-weight tx-sender))
    )
    (asserts! (not (var-get governance-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active member-d) ERR-NOT-MEMBER)
    (asserts! (not (get is-suspended member-d)) ERR-MEMBER-SUSPENDED)
    (asserts! (proposal-is-voting-open proposal-id) ERR-PROPOSAL-CLOSED)
    (asserts! (and (>= choice VOTE-FOR) (<= choice VOTE-ABSTAIN)) ERR-INVALID-PARAM)
    (asserts! (is-none (map-get? vote-records { proposal-id: proposal-id, voter: tx-sender }))
              ERR-ALREADY-VOTED)
    (asserts! (> weight u0) ERR-NOT-MEMBER)
    (map-set vote-records
      { proposal-id: proposal-id, voter: tx-sender }
      {
        choice:    choice,
        weight:    weight,
        voted-at:  stacks-block-height,
        delegated: false
      }
    )
    (map-set proposals
      { proposal-id: proposal-id }
      (merge p
             {
               votes-for:     (if (is-eq choice VOTE-FOR)
                                  (+ (get votes-for p) weight)
                                  (get votes-for p)),
               votes-against: (if (is-eq choice VOTE-AGAINST)
                                  (+ (get votes-against p) weight)
                                  (get votes-against p)),
               votes-abstain: (if (is-eq choice VOTE-ABSTAIN)
                                  (+ (get votes-abstain p) weight)
                                  (get votes-abstain p)),
               total-weight:  (+ (get total-weight p) weight)
             })
    )
    (map-set members
      { member: tx-sender }
      (merge member-d { votes-cast: (+ (get votes-cast member-d) u1) })
    )
    (ok true)
  )
)

;; Cast a delegated vote on behalf of a delegator
;; The tx-sender must be the delegator's registered delegate
(define-public (cast-delegated-vote
    (proposal-id uint)
    (delegator   principal)
    (choice      uint))
  (let
    (
      (p           (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
      (deleg-data  (unwrap! (map-get? members { member: delegator }) ERR-NOT-MEMBER))
      (delegate-d  (unwrap! (map-get? members { member: tx-sender }) ERR-NOT-MEMBER))
      (weight      (get-voting-weight delegator))
    )
    (asserts! (not (var-get governance-paused)) ERR-NOT-AUTHORIZED)
    ;; tx-sender must be the delegator's chosen delegate
    (asserts! (is-eq (some tx-sender) (get delegate deleg-data)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active delegate-d) ERR-NOT-MEMBER)
    (asserts! (not (get is-suspended delegate-d)) ERR-MEMBER-SUSPENDED)
    (asserts! (get is-active deleg-data) ERR-NOT-MEMBER)
    (asserts! (not (get is-suspended deleg-data)) ERR-MEMBER-SUSPENDED)
    (asserts! (proposal-is-voting-open proposal-id) ERR-PROPOSAL-CLOSED)
    (asserts! (and (>= choice VOTE-FOR) (<= choice VOTE-ABSTAIN)) ERR-INVALID-PARAM)
    ;; Delegator must not have already voted directly
    (asserts! (is-none (map-get? vote-records { proposal-id: proposal-id, voter: delegator }))
              ERR-ALREADY-VOTED)
    (asserts! (> weight u0) ERR-NOT-MEMBER)
    ;; Record under delegator's principal so it counts as their vote
    (map-set vote-records
      { proposal-id: proposal-id, voter: delegator }
      {
        choice:    choice,
        weight:    weight,
        voted-at:  stacks-block-height,
        delegated: true
      }
    )
    (map-set proposals
      { proposal-id: proposal-id }
      (merge p
             {
               votes-for:     (if (is-eq choice VOTE-FOR)
                                  (+ (get votes-for p) weight)
                                  (get votes-for p)),
               votes-against: (if (is-eq choice VOTE-AGAINST)
                                  (+ (get votes-against p) weight)
                                  (get votes-against p)),
               votes-abstain: (if (is-eq choice VOTE-ABSTAIN)
                                  (+ (get votes-abstain p) weight)
                                  (get votes-abstain p)),
               total-weight:  (+ (get total-weight p) weight)
             })
    )
    (ok true)
  )
)

;; ============================================================
;; PROPOSAL FINALIZATION
;; ============================================================

;; Tally and finalize a proposal after its voting window has closed
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (p (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq (get status p) STATUS-ACTIVE) ERR-PROPOSAL-CLOSED)
    (asserts! (> stacks-block-height (get end-block p)) ERR-VOTING-NOT-ENDED)
    (let
      (
        (total-w   (get total-weight p))
        (for-w     (get votes-for p))
        ;; Quorum is measured against the total active member count (equal-weight baseline)
        (quorum-ok (pct-of total-w (var-get member-count) (get quorum-pct p)))
        (passed    (and quorum-ok
                        (pct-of for-w total-w (get approval-pct p))))
        (new-status (if passed STATUS-PASSED STATUS-REJECTED))
      )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge p { status: new-status })
      )
      (ok new-status)
    )
  )
)

;; Execute a passed proposal
;; For policy-type proposals, an entry is added to the policy registry
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (p (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-NOT-FOUND))
    )
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status p) STATUS-PASSED) ERR-PROPOSAL-CLOSED)
    (asserts! (is-none (get executed-at p)) ERR-ALREADY-EXECUTED)
    (if (is-eq (get proposal-type p) PROPOSAL-TYPE-POLICY)
      (let ((policy-id (+ (var-get policy-nonce) u1)))
        (map-set policy-registry
          { policy-id: policy-id }
          {
            proposal-id:   proposal-id,
            title:         (get title p),
            adopted-at:    stacks-block-height,
            is-superseded: false,
            superseded-by: none
          }
        )
        (var-set policy-nonce policy-id)
      )
      true
    )
    (map-set proposals
      { proposal-id: proposal-id }
      (merge p
             {
               status:      STATUS-EXECUTED,
               executed-at: (some stacks-block-height)
             })
    )
    (ok true)
  )
)

;; Mark an existing policy as superseded by a newer one
(define-public (supersede-policy (old-policy-id uint) (new-policy-id uint))
  (let
    (
      (old-p (unwrap! (map-get? policy-registry { policy-id: old-policy-id }) ERR-NOT-FOUND))
    )
    (asserts! (or (is-contract-owner) (is-admin tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? policy-registry { policy-id: new-policy-id })) ERR-NOT-FOUND)
    (asserts! (not (get is-superseded old-p)) ERR-ALREADY-EXISTS)
    (map-set policy-registry
      { policy-id: old-policy-id }
      (merge old-p
             {
               is-superseded: true,
               superseded-by: (some new-policy-id)
             })
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-org-info)
  {
    name:           (var-get org-name),
    member-count:   (var-get member-count),
    quorum-pct:     (var-get org-quorum-pct),
    approval-pct:   (var-get org-approval-pct),
    paused:         (var-get governance-paused),
    proposal-count: (var-get proposal-nonce),
    dept-count:     (var-get department-nonce),
    policy-count:   (var-get policy-nonce)
  }
)

(define-read-only (get-member (member principal))
  (map-get? members { member: member })
)

(define-read-only (get-department (dept-id uint))
  (map-get? departments { dept-id: dept-id })
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? vote-records { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policy-registry { policy-id: policy-id })
)

(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? vote-records { proposal-id: proposal-id, voter: voter }))
)

(define-read-only (is-voting-open (proposal-id uint))
  (proposal-is-voting-open proposal-id)
)

;; Returns a detailed breakdown of a proposal's current tally
(define-read-only (get-proposal-result (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    p (let
        (
          (total-w   (get total-weight p))
          (for-w     (get votes-for p))
          (against-w (get votes-against p))
          (abstain-w (get votes-abstain p))
        )
        (ok {
          status:           (get status p),
          votes-for:        for-w,
          votes-against:    against-w,
          votes-abstain:    abstain-w,
          total-weight:     total-w,
          quorum-met:       (pct-of total-w (var-get member-count) (get quorum-pct p)),
          approval-met:     (if (> total-w u0)
                               (pct-of for-w total-w (get approval-pct p))
                               false),
          blocks-remaining: (if (>= stacks-block-height (get end-block p))
                               u0
                               (- (get end-block p) stacks-block-height))
        })
      )
    ERR-NOT-FOUND
  )
)

(define-read-only (get-member-delegate (member principal))
  (match (map-get? members { member: member })
    m (get delegate m)
    none
  )
)

(define-read-only (get-effective-weight (member principal))
  (get-voting-weight member)
)

(define-read-only (is-member-active (member principal))
  (is-active-member member)
)
