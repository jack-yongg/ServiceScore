# ServiceScore

A decentralized service provider reputation oracle built on the Stacks blockchain using Clarity smart contracts. ServiceScore measures reliability, quality consistency, and customer feedback with service-category specific scoring weightings, providing transparent and immutable reputation data for service providers.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Considerations](#security-considerations)
- [License](#license)

## Overview

ServiceScore provides a decentralized reputation system for service providers across different service categories. The system calculates weighted reputation scores based on three key metrics:

1. **Reliability Score** - Based on successful service completion rates
2. **Quality Score** - Based on consistency of service quality (oracle-fed data)
3. **Feedback Score** - Based on customer reviews and ratings

Each service category can have customized weightings for these metrics, allowing for industry-specific reputation calculations.

## Features

- **Service Category Management**: Create and manage service categories with customizable scoring weights
- **Provider Registration**: Service providers can register under specific categories
- **Oracle-Based Reliability Tracking**: Authorized oracles can record service completions and update quality metrics
- **Customer Reviews**: Customers can submit detailed reviews with ratings for reliability, quality, and overall feedback
- **Weighted Score Calculation**: Automatic calculation of weighted scores based on category-specific weightings
- **Comprehensive Reporting**: Full reputation reports combining all metrics and scores
- **Access Control**: Owner-only administrative functions and oracle authorization system
- **Score Precision**: Scores stored with 0.01% precision (0-10000 scale representing 0-100%)

## Technical Specifications

| Specification | Details |
|---------------|---------|
| Blockchain | Stacks |
| Smart Contract Language | Clarity |
| Contract Version | 1.0.0 |
| Score Range | 0-10000 (representing 0.00% - 100.00%) |
| Score Precision | 100 (2 decimal places) |
| Weight System | Must sum to 100 per category |

### Data Structures

**Service Categories**
- Unique ID, name, reliability/quality/feedback weights, active status

**Providers**
- Category ID, registration block, total/successful services, active status

**Provider Scores**
- Reliability, quality, feedback scores, weighted score, total reviews, last updated block

**Customer Reviews**
- Individual ratings per metric, optional comment hash, timestamp

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for deployment)
- Node.js (optional, for integration testing)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ServiceScore.git
cd ServiceScore
```

2. Install Clarinet if not already installed:
```bash
brew install clarinet
# or
curl -L https://github.com/hirosystems/clarinet/releases/download/v2.0.0/clarinet-linux-x64.tar.gz | tar xz
```

3. Verify the installation:
```bash
cd ServiceScore_contract
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Usage Examples

### Creating a Service Category (Admin Only)

```clarity
;; Create a category for "Home Services" with weights:
;; - Reliability: 40%
;; - Quality: 35%
;; - Feedback: 25%
(contract-call? .ServiceScore create-category "Home Services" u40 u35 u25)
```

### Registering as a Provider

```clarity
;; Register as a provider in category ID 1
(contract-call? .ServiceScore register-provider u1)
```

### Submitting a Customer Review

```clarity
;; Submit a review for a provider
;; Ratings are on 0-10000 scale (e.g., 8500 = 85.00%)
(contract-call? .ServiceScore submit-review
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; provider address
    u8500   ;; reliability rating (85%)
    u9000   ;; quality rating (90%)
    u8000   ;; feedback rating (80%)
    none    ;; optional comment hash
)
```

### Recording Service Completion (Oracle Only)

```clarity
;; Record a successful service completion
(contract-call? .ServiceScore record-service-completion
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; provider
    true  ;; successful
)
```

### Querying Provider Reputation

```clarity
;; Get the weighted score (0-10000)
(contract-call? .ServiceScore get-weighted-score 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Get score as percentage (0-100)
(contract-call? .ServiceScore get-score-percentage 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Get full reputation report
(contract-call? .ServiceScore get-provider-reputation-report 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## Contract Functions Documentation

### Administrative Functions

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `add-oracle` | `oracle: principal` | Owner | Authorize a principal as a data oracle |
| `remove-oracle` | `oracle: principal` | Owner | Revoke oracle authorization |
| `create-category` | `name, reliability-weight, quality-weight, feedback-weight` | Owner | Create a new service category |
| `update-category-weights` | `category-id, reliability-weight, quality-weight, feedback-weight` | Owner | Update category scoring weights |
| `deactivate-category` | `category-id` | Owner | Deactivate a service category |

### Provider Functions

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `register-provider` | `category-id: uint` | Public | Register as a provider in a category |
| `deactivate-provider` | None | Provider | Deactivate own provider account |

### Oracle Functions

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `record-service-completion` | `provider: principal, successful: bool` | Oracle/Owner | Record service completion for a provider |
| `update-quality-score` | `provider: principal, quality-score: uint` | Oracle/Owner | Update provider's quality score |

### Customer Functions

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `submit-review` | `provider, reliability-rating, quality-rating, feedback-rating, comment-hash` | Public | Submit a review for a provider |

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-category` | `category-id` | Category data | Get service category details |
| `get-category-id-by-name` | `name` | Category ID | Look up category by name |
| `get-provider` | `provider` | Provider data | Get provider profile |
| `get-provider-scores` | `provider` | Score data | Get all provider scores |
| `get-weighted-score` | `provider` | uint | Get weighted score (0-10000) |
| `get-score-percentage` | `provider` | uint | Get score as percentage (0-100) |
| `get-review` | `provider, reviewer` | Review data | Get specific customer review |
| `has-customer-reviewed` | `provider, reviewer` | bool | Check if customer has reviewed |
| `get-total-categories` | None | uint | Get total category count |
| `get-total-providers` | None | uint | Get total provider count |
| `is-oracle` | `oracle` | bool | Check if principal is authorized oracle |
| `get-provider-reputation-report` | `provider` | Full report | Get comprehensive reputation report |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `ERR-NOT-AUTHORIZED` | Caller not authorized for this action |
| u101 | `ERR-PROVIDER-NOT-FOUND` | Provider does not exist |
| u102 | `ERR-CATEGORY-NOT-FOUND` | Category does not exist |
| u103 | `ERR-INVALID-SCORE` | Score value out of valid range |
| u104 | `ERR-PROVIDER-EXISTS` | Provider already registered |
| u105 | `ERR-CATEGORY-EXISTS` | Category name already exists |
| u106 | `ERR-INVALID-WEIGHT` | Weights do not sum to 100 |
| u107 | `ERR-SELF-REVIEW` | Cannot review own services |
| u108 | `ERR-ALREADY-REVIEWED` | Customer has already reviewed this provider |
| u109 | `ERR-INVALID-CATEGORY` | Category is not active |

## Deployment Guide

### Local Development (Devnet)

1. Start the Clarinet console:
```bash
cd ServiceScore_contract
clarinet console
```

2. Test contract functions interactively in the REPL.

### Testnet Deployment

1. Configure your Stacks wallet in Clarinet.toml

2. Deploy to testnet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

3. Verify deployment on the [Stacks Explorer](https://explorer.stacks.co/?chain=testnet)

### Mainnet Deployment

1. Ensure thorough testing on testnet

2. Update deployment configuration:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully

4. Deploy to mainnet:
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. Add authorized oracles:
```clarity
(contract-call? .ServiceScore add-oracle 'SP_ORACLE_ADDRESS)
```

2. Create initial service categories:
```clarity
(contract-call? .ServiceScore create-category "Technology" u30 u40 u30)
(contract-call? .ServiceScore create-category "Healthcare" u50 u30 u20)
(contract-call? .ServiceScore create-category "Consulting" u25 u35 u40)
```

## Security Considerations

### Access Control

- **Contract Owner**: The deploying address becomes the immutable contract owner with exclusive access to administrative functions
- **Oracle Authorization**: Only the owner can add/remove oracles; oracles can only update reliability and quality metrics
- **Provider Self-Management**: Providers can only modify their own registration status

### Input Validation

- All scores are validated against MIN-SCORE (0) and MAX-SCORE (10000)
- Category weights must sum exactly to 100
- Self-reviews are prevented to avoid reputation manipulation
- Duplicate reviews from the same customer are blocked

### Design Considerations

- **Immutable Reviews**: Once submitted, reviews cannot be modified or deleted
- **No Score Deletion**: Provider scores are permanent and auditable
- **Block Height Timestamps**: All timestamps use Stacks block height for consistency
- **Comment Hashing**: Only comment hashes are stored on-chain; actual comments stored off-chain

### Recommendations

1. **Oracle Security**: Carefully vet and monitor oracle addresses; consider multi-sig for oracle operations
2. **Category Design**: Plan category weights carefully as they affect all providers in that category
3. **Rate Limiting**: Consider implementing rate limits for reviews in production environments
4. **Off-Chain Integration**: Implement secure off-chain storage for comment content linked by hash
5. **Monitoring**: Set up monitoring for unusual review patterns or oracle activity

### Known Limitations

- Providers cannot change categories after registration
- No mechanism for dispute resolution or review challenges
- Weighted scores are recalculated on each update (gas considerations for high-volume scenarios)

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

For questions or support, please open an issue in the repository.
