# OrgPulse

OrgPulse is a Clarity smart contract deployed on the Stacks blockchain that facilitates internal policy adoption, strategic-planning votes, and institutional governance at the organizational level. It provides a structured, on-chain governance layer for DAOs and formal organizations, supporting role-based access control, weighted voting, vote delegation, department management, and a policy registry.

---

## Table of Contents

- [Features](#features)
- [Architecture Overview](#architecture-overview)
- [Constants and Configuration](#constants-and-configuration)
- [Data Structures](#data-structures)
- [Contract Functions](#contract-functions)
  - [Organization Management](#organization-management)
  - [Department Management](#department-management)
  - [Member Management](#member-management)
  - [Proposal Lifecycle](#proposal-lifecycle)
  - [Voting](#voting)
  - [Proposal Finalization](#proposal-finalization)
  - [Read-Only Functions](#read-only-functions)
- [Error Reference](#error-reference)
- [Installation](#installation)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)

---

## Features

- **Role-Based Access Control** — Three membership tiers (Member, Officer, Admin) gate sensitive operations such as creating policy proposals, managing members, and executing outcomes.
- **Weighted Voting** — Each member carries a configurable voting weight, enabling stake-weighted governance without token transfers.
- **Vote Delegation** — Members may delegate their vote to another active member for a given period. Circular delegation is detected and rejected.
- **Five Proposal Types** — Policy, Strategic, Election, Budget, and Amendment proposals, each carrying its own authorization requirements.
- **Configurable Quorum and Approval Thresholds** — Per-proposal quorum and approval percentages override org-wide defaults, offering fine-grained control.
- **Policy Registry** — Executed policy proposals are recorded on-chain. Supersession chains allow older policies to be formally replaced by newer ones.
- **Department Structure** — Members are organized into departments with designated heads, supporting structured organizational hierarchies.
- **Governance Pause** — The contract owner can halt all governance activity in emergencies.
- **Transparent Tallying** — A read-only result function exposes live vote counts, quorum status, approval status, and blocks remaining.

---

## Architecture Overview

```
CONTRACT-OWNER
      |
   Admins  ──────────────────────────────────────┐
      |                                           |
   Officers ──────────────────────┐              |
      |                           |              |
   Members                        |              |
      |                           |              |
  set-delegate              create-proposal   add-member
  cast-vote                 activate-proposal remove-member
  cast-delegated-vote       cancel-proposal   suspend-member
                            finalize-proposal set-member-role
                            execute-proposal  create-department
                                              set-governance-params
```

The contract owner is the address that deployed the contract. Admins and the contract owner share most elevated privileges. Officers can create policy and budget proposals and activate drafts. Any active, non-suspended member can create strategic and election proposals.

---

## Constants and Configuration

### Proposal Types

| Constant | Value | Description |
|---|---|---|
| `PROPOSAL-TYPE-POLICY` | `u1` | Internal policy adoption |
| `PROPOSAL-TYPE-STRATEGIC` | `u2` | Strategic planning decisions |
| `PROPOSAL-TYPE-ELECTION` | `u3` | Leadership elections |
| `PROPOSAL-TYPE-BUDGET` | `u4` | Budget allocations |
| `PROPOSAL-TYPE-AMENDMENT` | `u5` | Governance amendments |

### Proposal Statuses

| Constant | Value | Description |
|---|---|---|
| `STATUS-DRAFT` | `u0` | Created but not yet active |
| `STATUS-ACTIVE` | `u1` | Voting window is open |
| `STATUS-PASSED` | `u2` | Met quorum and approval threshold |
| `STATUS-REJECTED` | `u3` | Failed quorum or approval |
| `STATUS-EXECUTED` | `u4` | Finalized and executed |
| `STATUS-CANCELED` | `u5` | Canceled before execution |

### Vote Choices

| Constant | Value |
|---|---|
| `VOTE-FOR` | `u1` |
| `VOTE-AGAINST` | `u2` |
| `VOTE-ABSTAIN` | `u3` |

### Role Levels

| Constant | Value | Capabilities |
|---|---|---|
| `ROLE-MEMBER` | `u1` | Vote, create strategic and election proposals |
| `ROLE-OFFICER` | `u2` | All member rights plus policy and budget proposals |
| `ROLE-ADMIN` | `u3` | All officer rights plus member management, department management, and execution |

### Governance Limits

| Constant | Value | Notes |
|---|---|---|
| `MAX-MEMBERS` | `u500` | Hard cap on total members |
| `MIN-VOTING-PERIOD` | `u144` | Approximately 1 day in Stacks blocks |
| `MAX-VOTING-PERIOD` | `u20160` | Approximately 140 days in Stacks blocks |
| `DEFAULT-QUORUM-PCT` | `u51` | 51 percent of total member weight must participate |
| `DEFAULT-APPROVAL-PCT` | `u51` | Simple majority of participating weight must vote For |

---

## Data Structures

### Member Record

| Field | Type | Description |
|---|---|---|
| `role` | `uint` | Role level (1–3) |
| `dept-id` | `uint` | Department assignment |
| `voting-weight` | `uint` | Relative voting power |
| `joined-at` | `uint` | Block height at which membership was granted |
| `is-active` | `bool` | Whether the member is active |
| `is-suspended` | `bool` | Whether the member is currently suspended |
| `delegate` | `optional principal` | Address authorized to vote on this member's behalf |
| `proposals-created` | `uint` | Lifetime count of proposals created |
| `votes-cast` | `uint` | Lifetime count of votes cast |

### Department Record

| Field | Type | Description |
|---|---|---|
| `name` | `string-ascii 80` | Department name |
| `head` | `optional principal` | Designated department head |
| `created-at` | `uint` | Block height at creation |
| `is-active` | `bool` | Whether the department is active |

### Proposal Record

| Field | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Short title |
| `description` | `string-ascii 256` | Detailed description |
| `proposal-type` | `uint` | One of the five proposal type constants |
| `proposer` | `principal` | Address that created the proposal |
| `dept-id` | `uint` | Originating department |
| `status` | `uint` | Current lifecycle status |
| `votes-for` | `uint` | Accumulated weight of For votes |
| `votes-against` | `uint` | Accumulated weight of Against votes |
| `votes-abstain` | `uint` | Accumulated weight of Abstain votes |
| `total-weight` | `uint` | Total weight of all votes cast |
| `quorum-pct` | `uint` | Required participation percentage |
| `approval-pct` | `uint` | Required For-vote percentage |
| `start-block` | `uint` | Block height at which voting opened |
| `end-block` | `uint` | Block height at which voting closes |
| `executed-at` | `optional uint` | Block height of execution, if executed |
| `created-at` | `uint` | Block height at creation |

### Vote Record

| Field | Type | Description |
|---|---|---|
| `choice` | `uint` | For, Against, or Abstain |
| `weight` | `uint` | Voting weight applied |
| `voted-at` | `uint` | Block height at which the vote was cast |
| `delegated` | `bool` | Whether the vote was cast by a delegate |

### Policy Registry Entry

| Field | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | Source proposal |
| `title` | `string-ascii 80` | Policy title |
| `adopted-at` | `uint` | Block height of adoption |
| `is-superseded` | `bool` | Whether this policy has been replaced |
| `superseded-by` | `optional uint` | ID of the superseding policy |

---

## Contract Functions

### Organization Management

#### `set-org-name`

```clarity
(set-org-name (name (string-ascii 80)))
```

Updates the organization name stored in the contract.

| Parameter | Type | Description |
|---|---|---|
| `name` | `string-ascii 80` | New organization name, must be non-empty |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

#### `set-governance-params`

```clarity
(set-governance-params (quorum-pct uint) (approval-pct uint))
```

Updates the org-wide default quorum and approval thresholds. These defaults apply unless overridden per proposal at creation time.

| Parameter | Type | Description |
|---|---|---|
| `quorum-pct` | `uint` | New quorum percentage (1–100) |
| `approval-pct` | `uint` | New approval percentage (1–100) |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

#### `set-governance-paused`

```clarity
(set-governance-paused (paused bool))
```

Pauses or resumes all governance activity. While paused, proposal creation, activation, and voting are all blocked.

| Parameter | Type | Description |
|---|---|---|
| `paused` | `bool` | `true` to pause, `false` to resume |

**Authorization:** Contract owner only.

**Returns:** `(ok true)` on success.

---

### Department Management

#### `create-department`

```clarity
(create-department (name (string-ascii 80)))
```

Creates a new department and returns its auto-incremented ID.

| Parameter | Type | Description |
|---|---|---|
| `name` | `string-ascii 80` | Department name, must be non-empty |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok uint)` containing the new department ID.

---

#### `set-department-head`

```clarity
(set-department-head (dept-id uint) (head principal))
```

Assigns an active member as the head of a department.

| Parameter | Type | Description |
|---|---|---|
| `dept-id` | `uint` | Target department ID |
| `head` | `principal` | Address of the member to appoint |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

#### `deactivate-department`

```clarity
(deactivate-department (dept-id uint))
```

Marks a department as inactive. Existing member assignments are not affected.

| Parameter | Type | Description |
|---|---|---|
| `dept-id` | `uint` | Target department ID |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

### Member Management

#### `add-member`

```clarity
(add-member (member principal) (role uint) (dept-id uint) (voting-weight uint))
```

Enrolls a new member in the organization.

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | Address to enroll |
| `role` | `uint` | Initial role: 1 (Member), 2 (Officer), 3 (Admin) |
| `dept-id` | `uint` | Department assignment |
| `voting-weight` | `uint` | Initial voting weight, must be at least 1 |

**Authorization:** Contract owner or Admin.

**Constraints:** Total member count must be below `MAX-MEMBERS` (500). The address must not already be a member.

**Returns:** `(ok true)` on success.

---

#### `remove-member`

```clarity
(remove-member (member principal))
```

Deactivates a member, preventing them from voting or creating proposals. The member record is retained; `is-active` is set to `false` and the member count is decremented.

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | Address to deactivate |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

#### `suspend-member`

```clarity
(suspend-member (member principal))
```

Suspends a member without deactivating them. A suspended member cannot vote or create proposals but retains their record.

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | Address to suspend |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

#### `reinstate-member`

```clarity
(reinstate-member (member principal))
```

Lifts a suspension, restoring the member's ability to vote and create proposals.

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | Address to reinstate |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

#### `set-member-role`

```clarity
(set-member-role (member principal) (new-role uint))
```

Updates a member's role. An admin cannot modify their own role.

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | Address of the member to update |
| `new-role` | `uint` | New role: 1 (Member), 2 (Officer), 3 (Admin) |

**Authorization:** Contract owner or Admin. The caller may not be the same address as `member`.

**Returns:** `(ok true)` on success.

---

#### `set-voting-weight`

```clarity
(set-voting-weight (member principal) (weight uint))
```

Updates a member's voting weight.

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | Target member address |
| `weight` | `uint` | New voting weight, must be at least 1 |

**Authorization:** Contract owner or Admin.

**Returns:** `(ok true)` on success.

---

#### `set-delegate`

```clarity
(set-delegate (delegate (optional principal)))
```

Sets or clears the caller's vote delegate. Pass `none` to remove an existing delegation.

| Parameter | Type | Description |
|---|---|---|
| `delegate` | `optional principal` | Address of the delegate, or `none` to clear |

**Authorization:** Any active, non-suspended member (self-service).

**Constraints:**
- The delegate cannot be the caller themselves.
- The delegate must be an active member.
- Circular delegation (A delegates to B who already delegates to A) is rejected.

**Returns:** `(ok true)` on success.

---

### Proposal Lifecycle

#### `create-proposal`

```clarity
(create-proposal
  (title         (string-ascii 80))
  (description   (string-ascii 256))
  (proposal-type uint)
  (dept-id       uint)
  (voting-period uint)
  (quorum-pct    uint)
  (approval-pct  uint))
```

Creates a new proposal in `STATUS-DRAFT` state. The proposal does not accept votes until activated.

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Proposal title, must be non-empty |
| `description` | `string-ascii 256` | Proposal description, must be non-empty |
| `proposal-type` | `uint` | 1–5, corresponding to the proposal type constants |
| `dept-id` | `uint` | Originating department |
| `voting-period` | `uint` | Intended voting duration in blocks (144–20160) |
| `quorum-pct` | `uint` | Required participation percentage (1–100) |
| `approval-pct` | `uint` | Required For-vote percentage (1–100) |

**Authorization:**
- Policy (`u1`) and Budget (`u4`) proposals require Officer or Admin role.
- Amendment (`u5`) proposals require Admin role.
- Strategic (`u2`) and Election (`u3`) proposals are open to any active member.
- Governance must not be paused.

**Returns:** `(ok uint)` containing the new proposal ID.

---

#### `activate-proposal`

```clarity
(activate-proposal (proposal-id uint) (voting-period uint))
```

Transitions a draft proposal to `STATUS-ACTIVE`, recording the current block as `start-block` and computing `end-block`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | Target proposal ID |
| `voting-period` | `uint` | Voting duration in blocks (144–20160) |

**Authorization:** The original proposer or any Officer/Admin. Governance must not be paused.

**Returns:** `(ok true)` on success.

---

#### `cancel-proposal`

```clarity
(cancel-proposal (proposal-id uint))
```

Cancels a Draft or Active proposal, setting its status to `STATUS-CANCELED`.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | Target proposal ID |

**Authorization:** The original proposer, any Admin, or the contract owner.

**Returns:** `(ok true)` on success.

---

### Voting

#### `cast-vote`

```clarity
(cast-vote (proposal-id uint) (choice uint))
```

Records the caller's direct vote on an active proposal.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | Target proposal ID |
| `choice` | `uint` | `u1` (For), `u2` (Against), or `u3` (Abstain) |

**Authorization:** Any active, non-suspended member who has not already voted on this proposal. Governance must not be paused. The voting window must be open.

**Returns:** `(ok true)` on success.

---

#### `cast-delegated-vote`

```clarity
(cast-delegated-vote (proposal-id uint) (delegator principal) (choice uint))
```

Allows a delegate to cast a vote on behalf of a delegator. The vote is recorded under the delegator's principal so it counts as their participation.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | Target proposal ID |
| `delegator` | `principal` | Address on whose behalf the vote is being cast |
| `choice` | `uint` | `u1` (For), `u2` (Against), or `u3` (Abstain) |

**Authorization:** `tx-sender` must be the registered delegate of `delegator`. Both the caller and the delegator must be active and non-suspended. The voting window must be open. The delegator must not have already voted directly. Governance must not be paused.

**Returns:** `(ok true)` on success.

---

### Proposal Finalization

#### `finalize-proposal`

```clarity
(finalize-proposal (proposal-id uint))
```

Tallies the results of a closed proposal and sets its status to `STATUS-PASSED` or `STATUS-REJECTED`. Can be called by anyone after the voting window has closed.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | Target proposal ID |

**Authorization:** Any caller. The proposal must be `STATUS-ACTIVE` and the current block must be past `end-block`.

**Quorum logic:** Total weight cast divided by total member count must meet or exceed `quorum-pct`.

**Approval logic:** Weight of For votes divided by total weight cast must meet or exceed `approval-pct`.

**Returns:** `(ok uint)` containing the new status (`u2` for Passed, `u3` for Rejected).

---

#### `execute-proposal`

```clarity
(execute-proposal (proposal-id uint))
```

Marks a passed proposal as `STATUS-EXECUTED`. For Policy-type proposals, an entry is automatically registered in the policy registry.

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | Target proposal ID |

**Authorization:** Contract owner or Admin. The proposal must be `STATUS-PASSED` and must not have been previously executed.

**Returns:** `(ok true)` on success.

---

#### `supersede-policy`

```clarity
(supersede-policy (old-policy-id uint) (new-policy-id uint))
```

Marks an existing policy registry entry as superseded by a newer policy. The old entry records the ID of its replacement.

| Parameter | Type | Description |
|---|---|---|
| `old-policy-id` | `uint` | ID of the policy to mark as superseded |
| `new-policy-id` | `uint` | ID of the replacing policy (must exist) |

**Authorization:** Contract owner or Admin. The old policy must not already be superseded.

**Returns:** `(ok true)` on success.

---

### Read-Only Functions

#### `get-org-info`

```clarity
(get-org-info)
```

Returns a summary tuple of the organization's current state, including name, member count, quorum percentage, approval percentage, pause state, proposal count, department count, and policy count.

---

#### `get-member`

```clarity
(get-member (member principal))
```

Returns the full member record for the given address, or `none` if the address is not a member.

---

#### `get-department`

```clarity
(get-department (dept-id uint))
```

Returns the department record for the given ID, or `none` if not found.

---

#### `get-proposal`

```clarity
(get-proposal (proposal-id uint))
```

Returns the full proposal record for the given ID, or `none` if not found.

---

#### `get-vote`

```clarity
(get-vote (proposal-id uint) (voter principal))
```

Returns the vote record for a specific voter on a specific proposal, or `none` if the voter has not voted.

---

#### `get-policy`

```clarity
(get-policy (policy-id uint))
```

Returns the policy registry entry for the given policy ID, or `none` if not found.

---

#### `has-voted`

```clarity
(has-voted (proposal-id uint) (voter principal))
```

Returns `true` if the given voter has already voted on the given proposal (directly or via delegate), `false` otherwise.

---

#### `is-voting-open`

```clarity
(is-voting-open (proposal-id uint))
```

Returns `true` if the proposal is currently in `STATUS-ACTIVE` and the current block is within the voting window.

---

#### `get-proposal-result`

```clarity
(get-proposal-result (proposal-id uint))
```

Returns a detailed result tuple for a proposal, including:

| Field | Type | Description |
|---|---|---|
| `status` | `uint` | Current proposal status |
| `votes-for` | `uint` | Total For weight |
| `votes-against` | `uint` | Total Against weight |
| `votes-abstain` | `uint` | Total Abstain weight |
| `total-weight` | `uint` | Total weight cast |
| `quorum-met` | `bool` | Whether quorum has been reached |
| `approval-met` | `bool` | Whether the approval threshold has been reached |
| `blocks-remaining` | `uint` | Blocks until voting closes, or 0 if closed |

Returns `ERR-NOT-FOUND` if the proposal does not exist.

---

#### `get-member-delegate`

```clarity
(get-member-delegate (member principal))
```

Returns the delegate set by the given member as `(optional principal)`, or `none` if no delegate is set or the member does not exist.

---

#### `get-effective-weight`

```clarity
(get-effective-weight (member principal))
```

Returns the voting weight of a member. Returns `u0` if the member is inactive or suspended.

---

#### `is-member-active`

```clarity
(is-member-active (member principal))
```

Returns `true` if the member exists, is active, and is not suspended.

---

## Error Reference

| Code | Constant | Description |
|---|---|---|
| `u100` | `ERR-NOT-AUTHORIZED` | Caller lacks the required role or permission |
| `u101` | `ERR-NOT-FOUND` | The requested resource does not exist |
| `u102` | `ERR-ALREADY-EXISTS` | The resource already exists |
| `u103` | `ERR-INVALID-PARAM` | A parameter is out of range or otherwise invalid |
| `u104` | `ERR-PROPOSAL-CLOSED` | The proposal is not in a state that allows the operation |
| `u105` | `ERR-PROPOSAL-ACTIVE` | The proposal is already active and cannot be re-activated |
| `u106` | `ERR-ALREADY-VOTED` | The voter has already cast a vote on this proposal |
| `u107` | `ERR-NOT-MEMBER` | The address is not a recognized, active member |
| `u108` | `ERR-QUORUM-NOT-MET` | The proposal did not reach the required quorum |
| `u109` | `ERR-VOTING-NOT-ENDED` | The voting window has not yet closed |
| `u110` | `ERR-ALREADY-EXECUTED` | The proposal has already been executed |
| `u111` | `ERR-MEMBER-SUSPENDED` | The member is currently suspended |
| `u112` | `ERR-DEPT-NOT-FOUND` | The specified department does not exist |
| `u113` | `ERR-DELEGATE-LOOP` | The delegation would create a circular reference |
| `u114` | `ERR-MAX-MEMBERS-REACHED` | The organization has reached the 500-member limit |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for testing with Vitest)
- [Git](https://git-scm.com/)

### Clone and Set Up

```bash
git clone https://github.com/your-org/orgpulse.git
cd orgpulse
clarinet check
```

### Project Structure

```
orgpulse/
├── contracts/
│   └── orgpulse.clar
├── tests/
│   └── orgpulse.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
└── README.md
```

### Run Tests

```bash
clarinet test
```

To run tests with a coverage report:

```bash
clarinet test --coverage
```

### Check Contract Syntax

```bash
clarinet check
```

### Launch Local Console

```bash
clarinet console
```

---

## Deployment

### Devnet (Local)

Start a local Stacks devnet and deploy the contract:

```bash
clarinet integrate
```

The contract will be deployed automatically according to the `Clarinet.toml` configuration. The deploying address becomes `CONTRACT-OWNER`.

### Testnet

1. Configure your deployer account in `settings/Testnet.toml` with a funded testnet address.
2. Deploy using the Stacks CLI or Hiro Platform:

```bash
stx deploy_contract orgpulse contracts/orgpulse.clar \
  --testnet \
  --fee 2000 \
  --nonce <nonce> \
  -k <private-key>
```

Alternatively, use the [Hiro Platform](https://platform.hiro.so) to deploy via a web interface.

3. Verify deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet

1. Audit the contract thoroughly before mainnet deployment.
2. Configure your deployer account in `settings/Mainnet.toml`.
3. Deploy using the Stacks CLI:

```bash
stx deploy_contract orgpulse contracts/orgpulse.clar \
  --mainnet \
  --fee 5000 \
  --nonce <nonce> \
  -k <private-key>
```

4. Verify deployment on the [Stacks Mainnet Explorer](https://explorer.hiro.so/).

### Post-Deployment Setup

After deployment, complete the following initialization steps as the contract owner:

```clarity
;; 1. Set the organization name
(contract-call? .orgpulse set-org-name "Acme DAO")

;; 2. Configure governance thresholds
(contract-call? .orgpulse set-governance-params u60 u51)

;; 3. Create initial departments
(contract-call? .orgpulse create-department "Engineering")
(contract-call? .orgpulse create-department "Operations")

;; 4. Add founding members
(contract-call? .orgpulse add-member 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ u3 u1 u10)
(contract-call? .orgpulse add-member 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE u2 u1 u5)
```

---

## Usage Examples

### Create and Pass a Policy Proposal

```clarity
;; Step 1: Officer creates a policy proposal
(contract-call? .orgpulse create-proposal
  "Remote Work Policy"
  "Establishes guidelines for remote work arrangements across all departments."
  u1    ;; PROPOSAL-TYPE-POLICY
  u1    ;; dept-id
  u1440 ;; voting-period (~10 days)
  u51   ;; quorum-pct
  u51   ;; approval-pct
)
;; => (ok u1)

;; Step 2: Activate the proposal to open voting
(contract-call? .orgpulse activate-proposal u1 u1440)
;; => (ok true)

;; Step 3: Members cast votes
(contract-call? .orgpulse cast-vote u1 u1) ;; Vote For
(contract-call? .orgpulse cast-vote u1 u2) ;; Vote Against

;; Step 4: After end-block, finalize
(contract-call? .orgpulse finalize-proposal u1)
;; => (ok u2) ;; STATUS-PASSED

;; Step 5: Admin executes the proposal (registers it in the policy registry)
(contract-call? .orgpulse execute-proposal u1)
;; => (ok true)
```

### Delegate a Vote

```clarity
;; Member A delegates to Member B
(contract-call? .orgpulse set-delegate (some 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE))

;; Member B casts a delegated vote on behalf of Member A
(contract-call? .orgpulse cast-delegated-vote
  u1                                               ;; proposal-id
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ       ;; delegator (Member A)
  u1                                               ;; choice: For
)
```

### Query Proposal Results

```clarity
(contract-call? .orgpulse get-proposal-result u1)
;; =>
;; (ok {
;;   status: u2,
;;   votes-for: u150,
;;   votes-against: u40,
;;   votes-abstain: u10,
;;   total-weight: u200,
;;   quorum-met: true,
;;   approval-met: true,
;;   blocks-remaining: u0
;; })
```

### Supersede an Old Policy

```clarity
;; After a newer policy (policy-id u2) has been adopted and executed,
;; mark the original policy (policy-id u1) as superseded
(contract-call? .orgpulse supersede-policy u1 u2)
;; => (ok true)
```

---

## License

This project is released under the MIT License. See [LICENSE](LICENSE) for details.