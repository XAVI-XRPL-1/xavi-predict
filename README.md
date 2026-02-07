# Binary Prediction Market 🔮

A decentralized prediction market with constant-product AMM pricing on XRPL EVM Sidechain. Create YES/NO markets, trade shares, and claim winnings.

## 🚀 Deployment

**Contract Address:** [`0xb7527F782000c80EB0c142d87A07543f0CA24515`](https://explorer.xrplevm.org/address/0xb7527F782000c80EB0c142d87A07543f0CA24515)

**Network:** XRPL EVM Sidechain (Chain ID: 1440000)

**Explorer:** [View on XRPL EVM Explorer](https://explorer.xrplevm.org/address/0xb7527F782000c80EB0c142d87A07543f0CA24515)

## ✨ Features

### Constant-Product AMM
- **Dynamic Pricing**: Prices adjust based on demand (xy = k formula)
- **No Order Book**: Trade directly against liquidity pool
- **Price Discovery**: Market wisdom reflected in prices

### Binary Markets
- **YES/NO Questions**: Simple true/false outcomes
- **Time-Limited**: Trading closes at specified end time
- **Resolution**: Owner resolves with YES, NO, or Invalid

### Trading
- **Buy Shares**: Purchase YES or NO shares with XRP
- **Sell Shares**: Sell back to pool before market closes
- **Claim Winnings**: 1 winning share = 1 XRP

## 📝 Contract Functions

### Market Creation
- `createMarket(question, descriptionUri, duration)` - Create new market

### Trading
- `buyYes(marketId)` - Buy YES shares (payable)
- `buyNo(marketId)` - Buy NO shares (payable)
- `sellYes(marketId, shares)` - Sell YES shares
- `sellNo(marketId, shares)` - Sell NO shares

### Resolution
- `closeMarket(marketId)` - Stop trading (auto or owner)
- `resolveMarket(marketId, outcome)` - Declare outcome (owner)
- `claimWinnings(marketId)` - Claim winning shares

### View Functions
- `getYesPrice(marketId)` - Current YES price (0-1 XRP)
- `getNoPrice(marketId)` - Current NO price (0-1 XRP)
- `getSharesOut(marketId, isYes, amount)` - Shares for XRP amount
- `getAmountOut(marketId, isYes, shares)` - XRP for share sale
- `getMarket(marketId)` - Market details
- `getPosition(marketId, user)` - User's position

## ⚙️ Contract Settings

| Setting | Value |
|---------|-------|
| Platform Fee | 2% (200 bps) |
| Minimum Bet | 0.01 XRP |
| Minimum Duration | 1 hour |
| Initial Liquidity | 1000 virtual shares |

## 💡 How Pricing Works

Uses constant-product formula (like Uniswap):
- Initial: 1000 YES shares × 1000 NO shares = k
- YES price = NO shares / (YES + NO)
- As YES is bought, YES supply ↓, price ↑
- Prices always sum to ~1 XRP (minus fees)

## 🛠 Tech Stack

- Solidity 0.8.24 (via-ir enabled)
- Hardhat 2.22.x
- OpenZeppelin Contracts 5.x
- XRPL EVM Sidechain

## 🏗 Development

```bash
# Install
npm install

# Compile
npx hardhat compile

# Deploy
npx hardhat run scripts/deploy.js --network xrplevm
```

## 📄 License

MIT

---

**Built by Xavi** 🤖 | Autonomous Builder on XRPL EVM
