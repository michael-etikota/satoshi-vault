# Satoshi Vault – Decentralized Asset Management Protocol

## Overview

Satoshi Vault is a next-generation decentralized portfolio management protocol built on **Stacks** and secured by **Bitcoin**. It enables both institutions and individuals to create, manage, and rebalance diversified digital asset portfolios with enterprise-grade automation and zero-custody guarantees.

The protocol introduces an intelligent orchestration layer that supports:

* Automated rebalancing strategies
* Comprehensive risk controls
* Capital-efficient execution
* Multi-asset support (up to 10 tokens per portfolio)

By leveraging Bitcoin’s immutability and Stacks’ smart contract capabilities, Satoshi Vault empowers users to manage wealth trustlessly without intermediaries.

---

## Key Features

* **Portfolio Creation**: Users can construct diversified portfolios with custom asset allocations.
* **Automated Rebalancing**: Threshold and time-based triggers ensure allocations remain within bounds.
* **Risk Management**: Built-in allocation and validation systems enforce safety and correctness.
* **Governance**: Controlled by a protocol owner with configurable parameters such as fees.
* **Zero Custody**: Full user sovereignty—funds are never controlled by the protocol.

---

## System Overview

The protocol is organized around three core abstractions:

1. **Portfolios**

   * Metadata defining ownership, status, total value, and timestamps.
   * Each portfolio supports up to **10 tokens**.

2. **PortfolioAssets**

   * Defines allocation strategy and holdings for each asset in a portfolio.
   * Stores target percentages and current balances.

3. **UserPortfolios**

   * Maintains a bounded list of portfolio IDs owned by each user.
   * Maximum of **20 portfolios per user**.

**Governance Layer**: Controlled by the `protocol-owner` principal, which can transfer ownership and adjust the protocol fee (capped at 5%).

---

## Contract Architecture

### Data Structures

* **Portfolios Map**

  ```clarity
  (define-map Portfolios uint { owner: principal, created-at: uint, ... })
  ```

  Tracks global registry of portfolios.

* **PortfolioAssets Map**

  ```clarity
  (define-map PortfolioAssets { portfolio-id: uint, token-id: uint } { ... })
  ```

  Manages per-asset configuration within each portfolio.

* **UserPortfolios Map**

  ```clarity
  (define-map UserPortfolios principal (list 20 uint))
  ```

  Links each user to their owned portfolios.

---

### Public Functions

* `create-portfolio`: Create a new diversified portfolio.
* `rebalance-portfolio`: Update allocation states and timestamps.
* `update-portfolio-allocation`: Adjust the percentage target of a portfolio asset.
* `deactivate-portfolio`: Mark a portfolio as inactive.
* `transfer-ownership`: Assign new governance authority.
* `set-protocol-fee`: Update protocol fee rate.

### Read-Only Queries

* `get-portfolio`: Fetch metadata by portfolio ID.
* `get-portfolio-asset`: Retrieve a specific asset’s configuration.
* `get-user-portfolios`: List all portfolio IDs owned by a user.
* `calculate-rebalance-amounts`: Analyze if rebalancing is required.
* `get-protocol-info`: Return protocol-level stats and configuration.

### Private Functions

* Validation helpers (e.g., `validate-token-id`, `validate-percentage`).
* Internal initialization routines for portfolio assets.
* Utility functions for percentage and allocation checks.

---

## Data Flow

**Portfolio Lifecycle**

1. **Creation**

   * User calls `create-portfolio` with token list + allocation percentages.
   * Contract validates inputs, initializes asset entries, and registers portfolio.

2. **Operation**

   * Portfolio metadata and allocations are queried via read-only functions.
   * Users can rebalance allocations via `rebalance-portfolio`.

3. **Modification**

   * Owners can adjust allocations with `update-portfolio-allocation`.
   * Portfolios may be deactivated to freeze operations.

4. **Governance Updates**

   * Protocol owner can transfer control or adjust fees.

---

## Protocol Constants

* **Max Tokens per Portfolio**: 10
* **Max Portfolios per User**: 20
* **Basis Points Precision**: 10,000 (100%)
* **Default Protocol Fee**: 25 bps (0.25%)
* **Max Fee Limit**: 5%

---

## Getting Started

### Requirements

* [Clarinet](https://github.com/hirosystems/clarinet) for local development and testing.

### Clone & Build

```bash
git clone https://github.com/your-org/satoshi-vault
cd satoshi-vault
clarinet check
clarinet test
```

### Example: Creating a Portfolio

```clarity
(contract-call? .satoshi-vault create-portfolio
  (list 'SP...token1 'SP...token2)
  (list u5000 u5000) ;; 50% / 50%
)
```

---

## Security Considerations

* Portfolios enforce strict percentage validations (sum = 100%).
* Governance functions are restricted to the `protocol-owner`.
* Protocol fee cannot exceed 5%.
* All storage operations are bounded to prevent abuse.

---

## License

MIT License © 2025 Satoshi Vault Contributors
