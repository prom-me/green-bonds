# Green Bonds Smart Contract

## Overview

The Green Bonds smart contract is a carbon-backed bond issuance and trading platform built on the Stacks blockchain. It enables the creation, trading, and management of bonds backed by carbon credits, facilitating sustainable finance instruments on-chain.

## Features

### Bond Issuance
- Issue bonds backed by carbon credits
- Set custom face values, maturity dates, and interest rates
- Bonds are tied to the issuer's carbon credit balance

### Secondary Market Trading
- List bonds for sale at custom prices
- Purchase bonds from other holders
- Cancel active listings
- Platform fee applied to all trades

### Bond Redemption
- Redeem matured bonds for face value plus interest
- Carbon credits returned to original issuer upon redemption
- Automated interest calculation based on configured rates

### Carbon Credit Management
- Track carbon credit balances for all participants
- Credits locked when bonds are issued
- Credits released when bonds are redeemed

## Contract Constants

- **Minimum Bond Amount**: 1,000,000 micro-STX (1 STX)
- **Platform Fee**: 2% (configurable by owner)
- **Maximum Interest Rate**: 10,000 basis points (100%)

## Core Functions

### Public Functions

#### `issue-bond`
```clarity
(issue-bond (face-value uint) (carbon-credit-amount uint) (maturity-blocks uint) (interest-rate uint))
```
Creates a new carbon-backed bond. Requires sufficient carbon credits.

**Parameters:**
- `face-value`: Bond value in micro-STX
- `carbon-credit-amount`: Amount of carbon credits backing the bond
- `maturity-blocks`: Number of blocks until maturity
- `interest-rate`: Rate in basis points (500 = 5%)

**Returns:** Bond ID

#### `list-bond-for-sale`
```clarity
(list-bond-for-sale (bond-id uint) (price uint))
```
Lists a bond for sale on the secondary market.

#### `purchase-bond`
```clarity
(purchase-bond (bond-id uint) (seller principal))
```
Purchases a listed bond. Transfers STX to seller minus platform fee.

#### `cancel-listing`
```clarity
(cancel-listing (bond-id uint))
```
Cancels an active bond listing.

#### `redeem-bond`
```clarity
(redeem-bond (bond-id uint))
```
Redeems a matured bond for face value plus accrued interest.

#### `add-carbon-credits-to-account`
```clarity
(add-carbon-credits-to-account (account principal) (amount uint))
```
Adds carbon credits to an account. Owner-only function.

### Read-Only Functions

#### `get-bond`
```clarity
(get-bond (bond-id uint))
```
Returns complete bond information.

#### `get-carbon-balance`
```clarity
(get-carbon-balance (account principal))
```
Returns carbon credit balance for an account.

#### `get-bond-offer`
```clarity
(get-bond-offer (bond-id uint) (seller principal))
```
Returns active offer details for a bond.

#### `calculate-interest`
```clarity
(calculate-interest (principal-amount uint) (rate-basis-points uint))
```
Calculates interest payment based on principal and rate.

#### `is-bond-matured`
```clarity
(is-bond-matured (bond-id uint))
```
Checks if a bond has reached maturity.

## Data Structures

### Bond Structure
```clarity
{
    issuer: principal,
    face-value: uint,
    carbon-credits: uint,
    issue-date: uint,
    maturity-date: uint,
    interest-rate: uint,
    is-active: bool,
    is-redeemed: bool,
    holder: principal
}
```

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | err-owner-only | Action requires contract owner |
| u101 | err-not-found | Resource not found |
| u102 | err-unauthorized | Caller not authorized |
| u103 | err-invalid-amount | Invalid amount provided |
| u104 | err-insufficient-balance | Insufficient balance |
| u105 | err-bond-expired | Bond has expired |
| u106 | err-bond-not-mature | Bond not yet matured |
| u107 | err-bond-already-redeemed | Bond already redeemed |
| u108 | err-invalid-params | Invalid parameters |
| u109 | err-bond-not-active | Bond is not active |

## Usage Example

### Issuing a Bond
```clarity
;; Issue a bond worth 10 STX, backed by 100 carbon credits,
;; maturing in 1000 blocks with 5% interest
(contract-call? .green-bonds issue-bond u10000000 u100 u1000 u500)
```

### Trading a Bond
```clarity
;; List bond for sale at 11 STX
(contract-call? .green-bonds list-bond-for-sale u1 u11000000)

;; Purchase the bond
(contract-call? .green-bonds purchase-bond u1 'SP123...)
```

### Redeeming a Bond
```clarity
;; Redeem after maturity
(contract-call? .green-bonds redeem-bond u1)
```

## Platform Statistics

The contract tracks the following metrics:
- `total-bonds-issued`: Total number of bonds created
- `total-trades`: Number of successful bond trades
- `total-bonds-redeemed`: Number of bonds redeemed

## Administrative Functions

### `set-platform-fee`
Updates the platform trading fee (owner only, max 10%).

### `set-min-bond-amount`
Updates the minimum bond issuance amount (owner only).

## Security Considerations

- Only bond holders can list or redeem their bonds
- Carbon credits are locked during bond lifetime
- Platform fee cannot exceed 10%
- Interest rates capped at 100%
- Bonds cannot be redeemed before maturity
- Sellers must be current holders for trades to execute

## Development

This contract is written in Clarity for the Stacks blockchain and can be deployed using Clarinet.

### Testing
Use Clarinet to test contract functionality:
```bash
clarinet test
```

### Deployment
Deploy using Clarinet:
```bash
clarinet deploy
```