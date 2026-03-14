# InfraPulse

**On-chain municipal governance for budget allocation and public-works investment**

InfraPulse brings transparent on-chain governance to municipal budget allocation and public-works investment decisions. Built on the Stacks blockchain using the Clarity smart contract language, it enables council members to create proposals, registered citizens to vote, and approved projects to receive funding from a municipal treasury.

---

## Table of Contents

- [Features](#features)
- [Architecture Overview](#architecture-overview)
- [Getting Started](#getting-started)
  - [Prerequisites](#prerequisites)
  - [Installation](#installation)
- [Contract Reference](#contract-reference)
  - [Constants](#constants)
  - [Admin Functions](#admin-functions)
  - [Voter Registration](#voter-registration)
  - [Proposal Functions](#proposal-functions)
  - [Treasury and Funding](#treasury-and-funding)
  - [Read-Only Functions](#read-only-functions)
- [Governance Lifecycle](#governance-lifecycle)
- [Error Codes](#error-codes)
- [Deployment](#deployment)
  - [Testnet](#testnet)
  - [Mainnet](#mainnet)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Features

- **Council-based proposal creation**: Only appointed council members may submit budget proposals, ensuring accountability.
- **Open voter registration**: Any citizen can self-register as a voter when governance is active.
- **Time-bound voting periods**: Each proposal has a configurable voting window between 144 blocks (~1 day) and 4,320 blocks (~30 days).
- **Threshold-based approval**: Proposals require at least 51% of votes in favor to pass.
- **On-chain treasury management**: STX deposits, balance tracking, and disbursements are handled entirely on-chain.
- **Budget categorization**: Seven infrastructure categories (Roads, Water, Energy, Parks, Transit, Buildings, Other) with per-category allocation and spend tracking.
- **Governance pause mechanism**: The contract owner can pause all governance operations in case of emergency.
- **Proposal cancellation**: Proposers and the contract owner can cancel active proposals.
- **Full auditability**: All votes, proposals, funding events, and state changes are recorded on-chain.

---

## Architecture Overview

InfraPulse uses a role-based access model with three tiers:

| Role | Capabilities |
|------|-------------|
| **Contract Owner** | Appoint/remove council members, fund approved proposals, set category budgets, pause governance |
| **Council Member** | Create budget proposals, cancel own proposals |
| **Registered Voter** | Cast one vote per proposal (for or against) |

Data is organized across four maps:

- `voters` -- Registered citizen records
- `council-members` -- Appointed council member records
- `proposals` -- Budget proposal details and vote tallies
- `votes` -- Individual vote records keyed by proposal ID and voter principal

---

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0 or later
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for deployment)
- Node.js 18+ (optional, for integration testing)

### Installation

1. Create a new Clarinet project:

```bash
clarinet new infrapulse
cd infrapulse
```

2. Place the contract source file at:

```
contracts/infrapulse.clar
```

3. Register the contract in `Clarinet.toml`:

```toml
[contracts.infrapulse]
path = "contracts/infrapulse.clar"
clarity_version = 2
epoch = 2.5
```

4. Validate the contract syntax:

```bash
clarinet check
```

5. Launch a local console for interactive testing:

```bash
clarinet console
```

---

## Contract Reference

### Constants

#### Governance Parameters

| Constant | Value | Description |
|----------|-------|-------------|
| `MIN_VOTE_DURATION` | `u144` | Minimum voting window (~1 day in blocks) |
| `MAX_VOTE_DURATION` | `u4320` | Maximum voting window (~30 days in blocks) |
| `APPROVAL_THRESHOLD` | `u51` | Percentage of votes required to approve a proposal |

#### Proposal Statuses

| Constant | Value | Meaning |
|----------|-------|---------|
| `STATUS_ACTIVE` | `u1` | Proposal is open for voting |
| `STATUS_APPROVED` | `u2` | Proposal passed the vote threshold |
| `STATUS_REJECTED` | `u3` | Proposal failed the vote threshold |
| `STATUS_FUNDED` | `u4` | Approved proposal has been disbursed |
| `STATUS_CANCELLED` | `u5` | Proposal was cancelled before finalization |

#### Budget Categories

| Constant | Value |
|----------|-------|
| `CATEGORY_ROADS` | `u1` |
| `CATEGORY_WATER` | `u2` |
| `CATEGORY_ENERGY` | `u3` |
| `CATEGORY_PARKS` | `u4` |
| `CATEGORY_TRANSIT` | `u5` |
| `CATEGORY_BUILDINGS` | `u6` |
| `CATEGORY_OTHER` | `u7` |

---

### Admin Functions

These functions are restricted to the contract owner (the principal that deployed the contract).

#### `appoint-council-member`

```clarity
(define-public (appoint-council-member (member principal)) (response bool uint))
```

Registers a new council member, granting them the ability to create proposals.

| Parameter | Type | Description |
|-----------|------|-------------|
| `member` | `principal` | The address to appoint as a council member |

**Authorization**: Contract owner only.

---

#### `remove-council-member`

```clarity
(define-public (remove-council-member (member principal)) (response bool uint))
```

Deactivates a council member, revoking their proposal creation privileges. Does not delete their historical record.

| Parameter | Type | Description |
|-----------|------|-------------|
| `member` | `principal` | The council member address to remove |

**Authorization**: Contract owner only.

---

#### `set-governance-paused`

```clarity
(define-public (set-governance-paused (paused bool)) (response bool uint))
```

Toggles the global governance pause flag. When paused, voter registration, proposal creation, and voting are all disabled.

| Parameter | Type | Description |
|-----------|------|-------------|
| `paused` | `bool` | `true` to pause, `false` to resume |

**Authorization**: Contract owner only.

---

#### `set-category-budget`

```clarity
(define-public (set-category-budget (category uint) (amount uint)) (response bool uint))
```

Sets or updates the allocated budget for a given infrastructure category.

| Parameter | Type | Description |
|-----------|------|-------------|
| `category` | `uint` | Category identifier (u1 through u7) |
| `amount` | `uint` | Budget allocation in microSTX |

**Authorization**: Contract owner only.

---

### Voter Registration

#### `register-voter`

```clarity
(define-public (register-voter) (response bool uint))
```

Self-registration for citizens. Any principal can call this function once to become a registered voter. Requires that governance is not paused.

**Parameters**: None (uses `tx-sender`).

---

### Proposal Functions

#### `create-proposal`

```clarity
(define-public (create-proposal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (category uint)
    (amount-requested uint)
    (recipient principal)
    (vote-duration uint)
) (response uint uint))
```

Creates a new budget allocation proposal. The voting period begins immediately at the current block height.

| Parameter | Type | Description |
|-----------|------|-------------|
| `title` | `string-ascii 80` | Short title for the proposal |
| `description` | `string-ascii 256` | Detailed description of the proposed project |
| `category` | `uint` | Infrastructure category (u1-u7) |
| `amount-requested` | `uint` | Funding amount in microSTX (must be > 0) |
| `recipient` | `principal` | Address that will receive funds if approved |
| `vote-duration` | `uint` | Voting window in blocks (144-4320) |

**Returns**: The new proposal ID on success.

**Authorization**: Active council members only.

---

#### `cast-vote`

```clarity
(define-public (cast-vote (proposal-id uint) (in-favor bool)) (response bool uint))
```

Casts a vote on an active proposal. Each registered voter may vote exactly once per proposal.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | `uint` | The ID of the proposal to vote on |
| `in-favor` | `bool` | `true` to vote for, `false` to vote against |

**Authorization**: Registered voters only.

---

#### `finalize-proposal`

```clarity
(define-public (finalize-proposal (proposal-id uint)) (response uint uint))
```

Finalizes a proposal after its voting period has ended. Determines whether the proposal is approved or rejected based on the 51% threshold. Can be called by anyone.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | `uint` | The ID of the proposal to finalize |

**Returns**: The new status (`u2` for approved, `u3` for rejected).

---

#### `cancel-proposal`

```clarity
(define-public (cancel-proposal (proposal-id uint)) (response bool uint))
```

Cancels an active proposal before it is finalized. Only the original proposer or the contract owner may cancel.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | `uint` | The ID of the proposal to cancel |

**Authorization**: Original proposer or contract owner.

---

### Treasury and Funding

#### `deposit-to-treasury`

```clarity
(define-public (deposit-to-treasury (amount uint)) (response bool uint))
```

Transfers STX from the caller to the contract's municipal treasury. Anyone may deposit.

| Parameter | Type | Description |
|-----------|------|-------------|
| `amount` | `uint` | Amount in microSTX to deposit (must be > 0) |

---

#### `fund-proposal`

```clarity
(define-public (fund-proposal (proposal-id uint)) (response bool uint))
```

Disburses the requested amount from the treasury to the proposal's designated recipient. Updates the treasury balance, total disbursed counter, and per-category spend tracking.

| Parameter | Type | Description |
|-----------|------|-------------|
| `proposal-id` | `uint` | The ID of the approved proposal to fund |

**Authorization**: Contract owner only. Proposal must have `STATUS_APPROVED`.

---

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|-----------|---------|-------------|
| `get-proposal` | `proposal-id: uint` | `optional {tuple}` | Full proposal details |
| `get-voter` | `who: principal` | `optional {tuple}` | Voter registration record |
| `get-council-member` | `who: principal` | `optional {tuple}` | Council member record |
| `get-vote` | `proposal-id: uint, voter: principal` | `optional {tuple}` | Individual vote record |
| `get-proposal-count` | -- | `uint` | Total number of proposals created |
| `get-total-voters` | -- | `uint` | Total number of registered voters |
| `get-treasury-balance` | -- | `uint` | Current treasury balance in microSTX |
| `get-total-disbursed` | -- | `uint` | Cumulative amount disbursed in microSTX |
| `get-category-budget` | `category: uint` | `optional {tuple}` | Allocated and spent amounts for a category |
| `is-governance-paused` | -- | `bool` | Whether governance operations are paused |
| `has-voted` | `proposal-id: uint, voter: principal` | `bool` | Whether a voter has voted on a given proposal |
| `get-vote-summary` | `proposal-id: uint` | `optional {tuple}` | Aggregated vote counts, status, and whether voting is open |
| `get-contract-owner` | -- | `principal` | The contract owner address |
| `get-total-council` | -- | `uint` | Total number of active council members |

---

## Governance Lifecycle

The following outlines the end-to-end lifecycle of a budget proposal:

1. **Setup**: The contract owner appoints council members using `appoint-council-member`.
2. **Treasury funding**: Any party deposits STX into the treasury via `deposit-to-treasury`.
3. **Budget allocation**: The contract owner sets per-category budgets with `set-category-budget`.
4. **Voter registration**: Citizens register themselves by calling `register-voter`.
5. **Proposal creation**: A council member calls `create-proposal` with the project details and a voting duration.
6. **Voting period**: Registered voters call `cast-vote` during the proposal's voting window (between `start-block` and `end-block`).
7. **Finalization**: After the voting window closes, anyone calls `finalize-proposal`. The contract applies the 51% threshold to determine approval or rejection.
8. **Funding**: For approved proposals, the contract owner calls `fund-proposal` to disburse STX from the treasury to the designated recipient.

```
[Appoint Council] -> [Deposit Treasury] -> [Create Proposal] -> [Vote] -> [Finalize] -> [Fund]
```

---

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| `u1000` | `ERR_UNAUTHORIZED` | Caller lacks required permissions or governance is paused |
| `u1001` | `ERR_ALREADY_REGISTERED` | Voter or council member is already registered |
| `u1002` | `ERR_NOT_REGISTERED` | Voter or council member is not registered |
| `u1003` | `ERR_PROPOSAL_NOT_FOUND` | No proposal exists with the given ID |
| `u1004` | `ERR_PROPOSAL_NOT_ACTIVE` | Proposal is not in the active status |
| `u1005` | `ERR_ALREADY_VOTED` | Voter has already voted on this proposal |
| `u1006` | `ERR_VOTING_CLOSED` | The voting period has ended |
| `u1007` | `ERR_VOTING_STILL_OPEN` | The voting period has not yet ended |
| `u1008` | `ERR_INSUFFICIENT_FUNDS` | Treasury lacks sufficient balance to fund the proposal |
| `u1009` | `ERR_ALREADY_FINALIZED` | Proposal has already been finalized |
| `u1010` | `ERR_ALREADY_FUNDED` | Proposal has already been funded |
| `u1011` | `ERR_INVALID_AMOUNT` | Amount must be greater than zero |
| `u1012` | `ERR_INVALID_DURATION` | Vote duration is outside the allowed range |
| `u1013` | `ERR_NOT_COUNCIL` | Caller is not an active council member |
| `u1014` | `ERR_PROPOSAL_NOT_APPROVED` | Proposal has not been approved |

---

## Deployment

### Testnet

1. Configure your testnet deployment in `settings/Testnet.toml`:

```toml
[network]
name = "testnet"
stacks_node_rpc_address = "https://api.testnet.hiro.so"
deployment_fee_rate = 10

[accounts.deployer]
mnemonic = "<your-testnet-mnemonic>"
```

2. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

3. Review the generated plan at `deployments/default.testnet-plan.yaml`.

4. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

5. Verify the contract was deployed successfully using the Stacks Explorer at `https://explorer.hiro.so/?chain=testnet`.

### Mainnet

1. Configure your mainnet deployment in `settings/Mainnet.toml`:

```toml
[network]
name = "mainnet"
stacks_node_rpc_address = "https://api.hiro.so"
deployment_fee_rate = 10

[accounts.deployer]
mnemonic = "<your-mainnet-mnemonic>"
```

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

**Important**: The deployer address becomes the permanent `CONTRACT_OWNER` with full administrative privileges. Ensure this is a secure, multisig-controlled address for production deployments.

---

## Security Considerations

- **Immutable owner**: The `CONTRACT_OWNER` is set to `tx-sender` at deployment time and cannot be changed. Plan accordingly.
- **Single-vote enforcement**: Each voter may cast exactly one vote per proposal. Votes cannot be changed after submission.
- **No delegation**: The contract does not support vote delegation or weighted voting.
- **Treasury custody**: All deposited STX are held by the contract principal. Only the contract owner can authorize disbursements via `fund-proposal`.
- **Governance pause**: The pause mechanism halts voter registration, proposal creation, and voting. It does not prevent the owner from funding already-approved proposals.
- **Category budgets are advisory**: The `set-category-budget` function tracks allocations and spending, but does not enforce hard caps. The owner can fund proposals regardless of category budget limits.
- **Block height timing**: Voting windows are measured in Stacks block heights, not wall-clock time. Block times may vary.

---

## License

This project is provided as-is. See the repository for license details.