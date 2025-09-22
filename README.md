# AssetBridge

A cross-chain AMM liquidity pool for Bitcoin asset tokenization on Stacks blockchain, enabling seamless trading of Bitcoin-backed assets with automated market making capabilities and cross-chain bridge functionality.

## Overview

AssetBridge is a decentralized exchange protocol built on the Stacks blockchain using Clarity smart contracts. It provides automated market making (AMM) functionality for Bitcoin-backed assets, allowing users to trade, provide liquidity, and bridge assets across different chains.

## Features

- **Automated Market Making (AMM)**: Constant product formula-based liquidity pools for efficient token swapping
- **Liquidity Provision**: Users can add and remove liquidity to earn trading fees
- **Cross-chain Bridge**: Deposit and withdraw assets across different blockchain networks
- **SIP-010 Token Support**: Full compatibility with Stacks Improvement Proposal 010 fungible token standard
- **Fee Management**: Configurable trading fees (default 0.3%) and protocol fees
- **Access Control**: Token authorization system and emergency pause functionality
- **Slippage Protection**: Minimum output amounts to protect against unfavorable trades
- **Precision Handling**: Scaled arithmetic for accurate calculations

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity 2.0
- **Epoch**: 2.5
- **Token Standard**: SIP-010 Fungible Token Trait
- **Default Trading Fee**: 0.3% (30 basis points)
- **Protocol Fee**: 0.05% (configurable, max 1%)
- **Minimum Liquidity**: 1,000 units
- **Scaling Factor**: 1,000,000 (for precision)

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Stacks smart contract development environment
- [Node.js](https://nodejs.org/) (v16 or higher)
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd AssetBridge
```

2. Navigate to the contract directory:
```bash
cd AssetBridge_contract
```

3. Install dependencies:
```bash
npm install
```

4. Check contract syntax:
```bash
clarinet check
```

5. Run tests:
```bash
npm test
```

## Usage Examples

### Creating a Liquidity Pool

```clarity
(contract-call? .AssetBridge create-pool
  .token-a
  .token-b
  u1000000  ;; 1,000,000 units of token A
  u2000000  ;; 2,000,000 units of token B
)
```

### Adding Liquidity

```clarity
(contract-call? .AssetBridge add-liquidity
  .token-a
  .token-b
  u500000   ;; Amount of token A
  u1000000  ;; Amount of token B
  u750000   ;; Minimum liquidity tokens expected
)
```

### Swapping Tokens

```clarity
(contract-call? .AssetBridge swap
  .token-a      ;; Input token
  .token-b      ;; Output token
  u100000       ;; Input amount
  u95000        ;; Minimum output amount (slippage protection)
)
```

### Removing Liquidity

```clarity
(contract-call? .AssetBridge remove-liquidity
  .token-a
  .token-b
  u500000   ;; Liquidity tokens to burn
  u450000   ;; Minimum token A to receive
  u900000   ;; Minimum token B to receive
)
```

### Bridge Operations

```clarity
;; Deposit tokens for cross-chain transfer
(contract-call? .AssetBridge bridge-deposit
  .token-a
  u1000000              ;; Amount to bridge
  "ethereum"            ;; Target chain
  0x1234567890abcdef... ;; Transaction ID
)
```

## Contract Functions

### Public Functions

#### Pool Management
- `create-pool(token-a, token-b, amount-a, amount-b)` - Initialize a new liquidity pool
- `add-liquidity(token-a, token-b, amount-a, amount-b, min-liquidity)` - Add liquidity to existing pool
- `remove-liquidity(token-a, token-b, liquidity, min-amount-a, min-amount-b)` - Remove liquidity from pool

#### Trading
- `swap(token-in, token-out, amount-in, min-amount-out)` - Swap tokens using AMM

#### Bridge Operations
- `bridge-deposit(token, amount, target-chain, tx-id)` - Deposit tokens for cross-chain transfer

#### Administrative
- `authorize-token(token)` - Authorize a token for use in pools (owner only)
- `set-protocol-fee(new-fee)` - Set protocol fee rate (owner only, max 1%)
- `toggle-pause()` - Emergency pause/unpause contract (owner only)

### Read-Only Functions

- `get-pool(token-a, token-b)` - Get pool information
- `get-user-liquidity(user, token-a, token-b)` - Get user's liquidity position
- `get-swap-quote(token-a, token-b, amount-in)` - Calculate swap output amount
- `is-token-authorized(token)` - Check if token is authorized
- `get-total-pools()` - Get total number of pools
- `is-paused()` - Check if contract is paused
- `get-protocol-fee-rate()` - Get current protocol fee rate

## Deployment Guide

### Local Development

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy the contract:
```clarity
::deploy_contracts
```

3. Interact with the contract:
```clarity
(contract-call? .AssetBridge get-total-pools)
```

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deploy --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deploy --mainnet
```

## Security Considerations

### Access Control
- Contract owner has privileged functions (token authorization, fee setting, pause)
- Only authorized tokens can be used in pools
- Emergency pause functionality to halt operations

### Economic Security
- Slippage protection prevents sandwich attacks
- Minimum liquidity requirements prevent manipulation
- Fee mechanism provides sustainable incentives

### Technical Security
- Input validation on all public functions
- Overflow protection using Clarity's built-in safety features
- Atomic operations ensure state consistency

### Best Practices
- Always check token authorization before creating pools
- Use slippage protection when swapping or providing liquidity
- Monitor for unusual trading patterns
- Keep private keys secure for administrative functions

### Known Limitations
- Pools require manual token authorization
- No automatic price oracles (relies on AMM pricing)
- Bridge operations require external validation
- Limited to Stacks blockchain ecosystem

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| 100 | ERR_UNAUTHORIZED | Caller not authorized for operation |
| 101 | ERR_INSUFFICIENT_BALANCE | Insufficient token balance |
| 102 | ERR_INVALID_AMOUNT | Invalid amount provided |
| 103 | ERR_POOL_NOT_FOUND | Requested pool does not exist |
| 104 | ERR_SLIPPAGE_TOO_HIGH | Output below minimum threshold |
| 105 | ERR_INSUFFICIENT_LIQUIDITY | Not enough liquidity for operation |
| 106 | ERR_INVALID_TOKEN | Token not authorized |
| 107 | ERR_POOL_ALREADY_EXISTS | Pool already exists for token pair |
| 108 | ERR_MIN_LIQUIDITY_NOT_MET | Initial liquidity below minimum |

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

This project is licensed under the ISC License.

## Contact

For questions, issues, or contributions, please refer to the project's issue tracker or contact the development team.