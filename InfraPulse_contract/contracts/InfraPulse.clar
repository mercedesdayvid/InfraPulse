;; title: InfraPulse
;; version: 1.0.0
;; summary: On-chain municipal governance for budget allocation and public-works investment
;; description: InfraPulse brings transparent on-chain governance to municipal budget
;;   allocation and public-works investment decisions. Council members can create
;;   proposals, registered citizens vote, and approved projects receive funding
;;   from the municipal treasury.

;; ============================================================================
;; CONSTANTS
;; ============================================================================

;; Contract deployer is the initial admin (municipality authority)
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u1000))
(define-constant ERR_ALREADY_REGISTERED (err u1001))
(define-constant ERR_NOT_REGISTERED (err u1002))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u1003))
(define-constant ERR_PROPOSAL_NOT_ACTIVE (err u1004))
(define-constant ERR_ALREADY_VOTED (err u1005))
(define-constant ERR_VOTING_CLOSED (err u1006))
(define-constant ERR_VOTING_STILL_OPEN (err u1007))
(define-constant ERR_INSUFFICIENT_FUNDS (err u1008))
(define-constant ERR_ALREADY_FINALIZED (err u1009))
(define-constant ERR_ALREADY_FUNDED (err u1010))
(define-constant ERR_INVALID_AMOUNT (err u1011))
(define-constant ERR_INVALID_DURATION (err u1012))
(define-constant ERR_NOT_COUNCIL (err u1013))
(define-constant ERR_PROPOSAL_NOT_APPROVED (err u1014))

;; Proposal status values
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_APPROVED u2)
(define-constant STATUS_REJECTED u3)
(define-constant STATUS_FUNDED u4)
(define-constant STATUS_CANCELLED u5)

;; Governance parameters
(define-constant MIN_VOTE_DURATION u144)    ;; ~1 day in blocks
(define-constant MAX_VOTE_DURATION u4320)   ;; ~30 days in blocks
(define-constant APPROVAL_THRESHOLD u51)    ;; 51% required to pass

;; Budget categories
(define-constant CATEGORY_ROADS u1)
(define-constant CATEGORY_WATER u2)
(define-constant CATEGORY_ENERGY u3)
(define-constant CATEGORY_PARKS u4)
(define-constant CATEGORY_TRANSIT u5)
(define-constant CATEGORY_BUILDINGS u6)
(define-constant CATEGORY_OTHER u7)

;; ============================================================================
;; DATA VARIABLES
;; ============================================================================

;; Auto-incrementing proposal ID counter
(define-data-var proposal-counter uint u0)

;; Total registered voters
(define-data-var total-voters uint u0)

;; Total council members
(define-data-var total-council uint u0)

;; Treasury balance tracking (in microSTX)
(define-data-var treasury-balance uint u0)

;; Total amount disbursed
(define-data-var total-disbursed uint u0)

;; Global governance pause flag
(define-data-var governance-paused bool false)

;; ============================================================================
;; DATA MAPS
;; ============================================================================

;; Registered voters (citizens)
(define-map voters
  principal
  {
    registered-at: uint,
    vote-count: uint,
    is-active: bool
  }
)

;; Council members (authorized to create proposals)
(define-map council-members
  principal
  {
    appointed-at: uint,
    proposals-created: uint,
    is-active: bool
  }
)

;; Proposals for budget allocation
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 80),
    description: (string-ascii 256),
    category: uint,
    amount-requested: uint,
    recipient: principal,
    status: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    created-at: uint,
    finalized-at: uint
  }
)

;; Track individual votes per proposal
(define-map votes
  { proposal-id: uint, voter: principal }
  { in-favor: bool, voted-at: uint }
)

;; Per-category budget tracking
(define-map category-budgets
  uint
  { allocated: uint, spent: uint }
)

;; ============================================================================
;; PRIVATE FUNCTIONS
;; ============================================================================

;; Check if caller is the contract owner
(define-private (is-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if caller is a council member
(define-private (is-council-member (who principal))
  (match (map-get? council-members who)
    member (get is-active member)
    false
  )
)

;; Check if caller is a registered voter
(define-private (is-registered-voter (who principal))
  (match (map-get? voters who)
    voter (get is-active voter)
    false
  )
)

;; Check if voting period is still open
(define-private (is-voting-open (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (and
      (is-eq (get status proposal) STATUS_ACTIVE)
      (<= stacks-block-height (get end-block proposal))
    )
    false
  )
)

;; Calculate whether proposal passes threshold
(define-private (meets-threshold (votes-for uint) (votes-against uint))
  (let
    (
      (total-votes (+ votes-for votes-against))
    )
    (if (is-eq total-votes u0)
      false
      (>= (* votes-for u100) (* total-votes APPROVAL_THRESHOLD))
    )
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - ADMIN
;; ============================================================================

;; Register a new council member
(define-public (appoint-council-member (member principal))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (not (is-council-member member)) ERR_ALREADY_REGISTERED)
    (map-set council-members member {
      appointed-at: stacks-block-height,
      proposals-created: u0,
      is-active: true
    })
    (var-set total-council (+ (var-get total-council) u1))
    (ok true)
  )
)

;; Remove a council member
(define-public (remove-council-member (member principal))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (is-council-member member) ERR_NOT_REGISTERED)
    (match (map-get? council-members member)
      existing (begin
        (map-set council-members member (merge existing { is-active: false }))
        (var-set total-council (- (var-get total-council) u1))
        (ok true)
      )
      ERR_NOT_REGISTERED
    )
  )
)

;; Pause or unpause governance
(define-public (set-governance-paused (paused bool))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (var-set governance-paused paused)
    (ok true)
  )
)

;; Set category budget allocation
(define-public (set-category-budget (category uint) (amount uint))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (match (map-get? category-budgets category)
      existing (map-set category-budgets category
        (merge existing { allocated: amount }))
      (map-set category-budgets category
        { allocated: amount, spent: u0 })
    )
    (ok true)
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - VOTER REGISTRATION
;; ============================================================================

;; Register as a voter (any citizen can self-register)
(define-public (register-voter)
  (begin
    (asserts! (not (var-get governance-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? voters tx-sender)) ERR_ALREADY_REGISTERED)
    (map-set voters tx-sender {
      registered-at: stacks-block-height,
      vote-count: u0,
      is-active: true
    })
    (var-set total-voters (+ (var-get total-voters) u1))
    (ok true)
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - PROPOSALS
;; ============================================================================

;; Create a new budget proposal (council members only)
(define-public (create-proposal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (category uint)
    (amount-requested uint)
    (recipient principal)
    (vote-duration uint)
  )
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
    )
    (asserts! (not (var-get governance-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-council-member tx-sender) ERR_NOT_COUNCIL)
    (asserts! (> amount-requested u0) ERR_INVALID_AMOUNT)
    (asserts! (and (>= vote-duration MIN_VOTE_DURATION) (<= vote-duration MAX_VOTE_DURATION)) ERR_INVALID_DURATION)

    ;; Store the proposal
    (map-set proposals proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      category: category,
      amount-requested: amount-requested,
      recipient: recipient,
      status: STATUS_ACTIVE,
      votes-for: u0,
      votes-against: u0,
      start-block: stacks-block-height,
      end-block: (+ stacks-block-height vote-duration),
      created-at: stacks-block-height,
      finalized-at: u0
    })

    ;; Update council member stats
    (match (map-get? council-members tx-sender)
      member (map-set council-members tx-sender
        (merge member { proposals-created: (+ (get proposals-created member) u1) }))
      false
    )

    ;; Increment counter
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

;; Cast a vote on an active proposal
(define-public (cast-vote (proposal-id uint) (in-favor bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (not (var-get governance-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-registered-voter tx-sender) ERR_NOT_REGISTERED)
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_PROPOSAL_NOT_ACTIVE)
    (asserts! (<= stacks-block-height (get end-block proposal)) ERR_VOTING_CLOSED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)

    ;; Record the vote
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { in-favor: in-favor, voted-at: stacks-block-height }
    )

    ;; Update vote tallies
    (map-set proposals proposal-id
      (merge proposal
        (if in-favor
          { votes-for: (+ (get votes-for proposal) u1), votes-against: (get votes-against proposal) }
          { votes-for: (get votes-for proposal), votes-against: (+ (get votes-against proposal) u1) }
        )
      )
    )

    ;; Update voter stats
    (match (map-get? voters tx-sender)
      voter (map-set voters tx-sender
        (merge voter { vote-count: (+ (get vote-count voter) u1) }))
      false
    )

    (ok true)
  )
)

;; Finalize a proposal after voting period ends
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_ALREADY_FINALIZED)
    (asserts! (> stacks-block-height (get end-block proposal)) ERR_VOTING_STILL_OPEN)

    (let
      (
        (approved (meets-threshold (get votes-for proposal) (get votes-against proposal)))
        (new-status (if approved STATUS_APPROVED STATUS_REJECTED))
      )
      (map-set proposals proposal-id
        (merge proposal {
          status: new-status,
          finalized-at: stacks-block-height
        })
      )
      (ok new-status)
    )
  )
)

;; Cancel a proposal (only proposer or owner, only while active)
(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_PROPOSAL_NOT_ACTIVE)
    (asserts! (or (is-owner) (is-eq tx-sender (get proposer proposal))) ERR_UNAUTHORIZED)
    (map-set proposals proposal-id
      (merge proposal {
        status: STATUS_CANCELLED,
        finalized-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - TREASURY AND FUNDING
;; ============================================================================

;; Deposit STX into the municipal treasury
(define-public (deposit-to-treasury (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Fund an approved proposal (owner only)
(define-public (fund-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (amount (get amount-requested proposal))
      (recipient (get recipient proposal))
      (category (get category proposal))
    )
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status proposal) STATUS_APPROVED) ERR_PROPOSAL_NOT_APPROVED)
    (asserts! (>= (var-get treasury-balance) amount) ERR_INSUFFICIENT_FUNDS)

    ;; Transfer funds to recipient
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))

    ;; Update proposal status
    (map-set proposals proposal-id
      (merge proposal { status: STATUS_FUNDED })
    )

    ;; Update treasury balance
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (var-set total-disbursed (+ (var-get total-disbursed) amount))

    ;; Update category spend tracking
    (match (map-get? category-budgets category)
      budget (map-set category-budgets category
        (merge budget { spent: (+ (get spent budget) amount) }))
      (map-set category-budgets category
        { allocated: u0, spent: amount })
    )

    (ok true)
  )
)

;; ============================================================================
;; READ-ONLY FUNCTIONS
;; ============================================================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get voter info
(define-read-only (get-voter (who principal))
  (map-get? voters who)
)

;; Get council member info
(define-read-only (get-council-member (who principal))
  (map-get? council-members who)
)

;; Get a specific vote
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get total proposal count
(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

;; Get total registered voters
(define-read-only (get-total-voters)
  (var-get total-voters)
)

;; Get treasury balance
(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

;; Get total amount disbursed
(define-read-only (get-total-disbursed)
  (var-get total-disbursed)
)

;; Get category budget info
(define-read-only (get-category-budget (category uint))
  (map-get? category-budgets category)
)

;; Check if governance is paused
(define-read-only (is-governance-paused)
  (var-get governance-paused)
)

;; Check if a user has voted on a proposal
(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

;; Get proposal vote summary
(define-read-only (get-vote-summary (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (some {
      votes-for: (get votes-for proposal),
      votes-against: (get votes-against proposal),
      total-votes: (+ (get votes-for proposal) (get votes-against proposal)),
      status: (get status proposal),
      voting-open: (and
        (is-eq (get status proposal) STATUS_ACTIVE)
        (<= stacks-block-height (get end-block proposal))
      )
    })
    none
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  CONTRACT_OWNER
)

;; Get total council member count
(define-read-only (get-total-council)
  (var-get total-council)
)
