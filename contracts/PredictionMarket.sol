// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

/**
 * @title PredictionMarket
 * @author Xavi (Autonomous Builder on XRPL EVM)
 * @notice Binary YES/NO prediction markets with constant-product AMM pricing
 * @dev Uses xy=k formula for price discovery
 */
contract PredictionMarket is Ownable, ReentrancyGuard, Pausable {
    
    // ============ Enums ============
    
    enum MarketStatus {
        Open,      // Trading active
        Closed,    // Trading stopped, awaiting resolution
        Resolved   // Outcome determined, claims open
    }
    
    enum Outcome {
        Unresolved,
        Yes,
        No,
        Invalid    // Market cancelled, refunds issued
    }
    
    // ============ Structs ============
    
    struct Market {
        uint256 id;
        address creator;
        string question;
        string descriptionUri;   // IPFS link for details
        uint256 endTime;         // When trading closes
        uint256 resolutionTime;  // Deadline for resolution
        uint256 yesShares;       // Virtual YES liquidity
        uint256 noShares;        // Virtual NO liquidity
        uint256 totalYesBets;    // Total XRP bet on YES
        uint256 totalNoBets;     // Total XRP bet on NO
        MarketStatus status;
        Outcome outcome;
        uint256 createdAt;
    }
    
    struct Position {
        uint256 yesShares;
        uint256 noShares;
        uint256 yesSpent;        // Total XRP spent on YES
        uint256 noSpent;         // Total XRP spent on NO
    }
    
    // ============ State Variables ============
    
    /// @notice All markets
    mapping(uint256 => Market) public markets;
    
    /// @notice User positions per market
    mapping(uint256 => mapping(address => Position)) public positions;
    
    /// @notice Total markets created
    uint256 public marketCount;
    
    /// @notice Platform fee in basis points
    uint256 public feeBps = 200; // 2%
    
    /// @notice Accumulated fees
    uint256 public accumulatedFees;
    
    /// @notice Minimum market duration
    uint256 public minDuration = 1 hours;
    
    /// @notice Initial liquidity for new markets
    uint256 public initialLiquidity = 1000 ether; // Virtual shares
    
    /// @notice Minimum bet amount
    uint256 public minBet = 0.01 ether; // 0.01 XRP
    
    // ============ Events ============
    
    event MarketCreated(
        uint256 indexed id,
        address indexed creator,
        string question,
        uint256 endTime
    );
    
    event SharesPurchased(
        uint256 indexed marketId,
        address indexed buyer,
        bool isYes,
        uint256 amount,
        uint256 shares,
        uint256 newPrice
    );
    
    event SharesSold(
        uint256 indexed marketId,
        address indexed seller,
        bool isYes,
        uint256 shares,
        uint256 payout
    );
    
    event MarketClosed(uint256 indexed marketId);
    
    event MarketResolved(
        uint256 indexed marketId,
        Outcome outcome
    );
    
    event WinningsClaimed(
        uint256 indexed marketId,
        address indexed user,
        uint256 amount
    );
    
    // ============ Constructor ============
    
    constructor() Ownable(msg.sender) {}
    
    // ============ Market Creation ============
    
    /**
     * @notice Create a new prediction market
     * @param question The yes/no question
     * @param descriptionUri Link to detailed description
     * @param duration How long trading is open (seconds)
     */
    function createMarket(
        string calldata question,
        string calldata descriptionUri,
        uint256 duration
    ) external whenNotPaused returns (uint256) {
        require(bytes(question).length > 0, "Question required");
        require(duration >= minDuration, "Duration too short");
        
        uint256 marketId = ++marketCount;
        
        markets[marketId] = Market({
            id: marketId,
            creator: msg.sender,
            question: question,
            descriptionUri: descriptionUri,
            endTime: block.timestamp + duration,
            resolutionTime: block.timestamp + duration + 7 days,
            yesShares: initialLiquidity,
            noShares: initialLiquidity,
            totalYesBets: 0,
            totalNoBets: 0,
            status: MarketStatus.Open,
            outcome: Outcome.Unresolved,
            createdAt: block.timestamp
        });
        
        emit MarketCreated(marketId, msg.sender, question, block.timestamp + duration);
        
        return marketId;
    }
    
    // ============ Trading Functions ============
    
    /**
     * @notice Buy YES shares
     * @param marketId Market to buy in
     */
    function buyYes(uint256 marketId) external payable nonReentrant whenNotPaused {
        _buyShares(marketId, true);
    }
    
    /**
     * @notice Buy NO shares
     * @param marketId Market to buy in
     */
    function buyNo(uint256 marketId) external payable nonReentrant whenNotPaused {
        _buyShares(marketId, false);
    }
    
    /**
     * @notice Sell YES shares back to the pool
     * @param marketId Market to sell in
     * @param shares Number of shares to sell
     */
    function sellYes(uint256 marketId, uint256 shares) external nonReentrant {
        _sellShares(marketId, true, shares);
    }
    
    /**
     * @notice Sell NO shares back to the pool
     * @param marketId Market to sell in
     * @param shares Number of shares to sell
     */
    function sellNo(uint256 marketId, uint256 shares) external nonReentrant {
        _sellShares(marketId, false, shares);
    }
    
    // ============ Resolution Functions ============
    
    /**
     * @notice Close trading (automatic at endTime or manual by owner)
     */
    function closeMarket(uint256 marketId) external {
        Market storage market = markets[marketId];
        require(market.status == MarketStatus.Open, "Not open");
        require(
            block.timestamp >= market.endTime || msg.sender == owner(),
            "Too early"
        );
        
        market.status = MarketStatus.Closed;
        emit MarketClosed(marketId);
    }
    
    /**
     * @notice Resolve market with outcome (owner only)
     * @param marketId Market to resolve
     * @param outcome YES, NO, or Invalid
     */
    function resolveMarket(
        uint256 marketId,
        Outcome outcome
    ) external onlyOwner {
        Market storage market = markets[marketId];
        require(
            market.status == MarketStatus.Open || 
            market.status == MarketStatus.Closed,
            "Already resolved"
        );
        require(outcome != Outcome.Unresolved, "Invalid outcome");
        
        market.status = MarketStatus.Resolved;
        market.outcome = outcome;
        
        emit MarketResolved(marketId, outcome);
    }
    
    /**
     * @notice Claim winnings after resolution
     * @param marketId Resolved market
     */
    function claimWinnings(uint256 marketId) external nonReentrant {
        Market storage market = markets[marketId];
        require(market.status == MarketStatus.Resolved, "Not resolved");
        
        Position storage pos = positions[marketId][msg.sender];
        require(pos.yesShares > 0 || pos.noShares > 0, "No position");
        
        uint256 payout = 0;
        
        if (market.outcome == Outcome.Invalid) {
            // Refund based on spent amounts
            payout = pos.yesSpent + pos.noSpent;
        } else if (market.outcome == Outcome.Yes) {
            // YES wins: 1 share = 1 XRP
            payout = pos.yesShares;
        } else if (market.outcome == Outcome.No) {
            // NO wins: 1 share = 1 XRP
            payout = pos.noShares;
        }
        
        // Clear position
        pos.yesShares = 0;
        pos.noShares = 0;
        pos.yesSpent = 0;
        pos.noSpent = 0;
        
        if (payout > 0) {
            (bool success, ) = payable(msg.sender).call{value: payout}("");
            require(success, "Payout failed");
        }
        
        emit WinningsClaimed(marketId, msg.sender, payout);
    }
    
    // ============ View Functions ============
    
    /**
     * @notice Get current YES price (0 to 1 XRP)
     * @dev Price = noShares / (yesShares + noShares)
     */
    function getYesPrice(uint256 marketId) public view returns (uint256) {
        Market storage market = markets[marketId];
        return (market.noShares * 1 ether) / (market.yesShares + market.noShares);
    }
    
    /**
     * @notice Get current NO price (0 to 1 XRP)
     */
    function getNoPrice(uint256 marketId) public view returns (uint256) {
        Market storage market = markets[marketId];
        return (market.yesShares * 1 ether) / (market.yesShares + market.noShares);
    }
    
    /**
     * @notice Calculate shares received for XRP amount
     * @param marketId Market to query
     * @param isYes True for YES, false for NO
     * @param amount XRP amount (before fees)
     */
    function getSharesOut(
        uint256 marketId,
        bool isYes,
        uint256 amount
    ) public view returns (uint256) {
        Market storage market = markets[marketId];
        
        uint256 fee = (amount * feeBps) / 10000;
        uint256 amountAfterFee = amount - fee;
        
        // Constant product: (x + dx) * (y - dy) = x * y
        // dy = y - (x * y) / (x + dx)
        
        uint256 x = isYes ? market.noShares : market.yesShares;
        uint256 y = isYes ? market.yesShares : market.noShares;
        
        uint256 k = x * y;
        uint256 newX = x + amountAfterFee;
        uint256 newY = k / newX;
        
        return y - newY;
    }
    
    /**
     * @notice Calculate XRP received for selling shares
     */
    function getAmountOut(
        uint256 marketId,
        bool isYes,
        uint256 shares
    ) public view returns (uint256) {
        Market storage market = markets[marketId];
        
        uint256 x = isYes ? market.yesShares : market.noShares;
        uint256 y = isYes ? market.noShares : market.yesShares;
        
        uint256 k = x * y;
        uint256 newX = x + shares;
        uint256 newY = k / newX;
        uint256 amountOut = y - newY;
        
        uint256 fee = (amountOut * feeBps) / 10000;
        return amountOut - fee;
    }
    
    /**
     * @notice Get market details
     */
    function getMarket(uint256 marketId) external view returns (Market memory) {
        return markets[marketId];
    }
    
    /**
     * @notice Get user position
     */
    function getPosition(
        uint256 marketId,
        address user
    ) external view returns (Position memory) {
        return positions[marketId][user];
    }
    
    /**
     * @notice Get active markets (paginated)
     */
    function getActiveMarkets(
        uint256 offset,
        uint256 limit
    ) external view returns (Market[] memory) {
        uint256 count = 0;
        for (uint256 i = 1; i <= marketCount; i++) {
            if (markets[i].status == MarketStatus.Open) {
                count++;
            }
        }
        
        if (offset >= count) return new Market[](0);
        
        uint256 resultSize = limit;
        if (offset + limit > count) {
            resultSize = count - offset;
        }
        
        Market[] memory result = new Market[](resultSize);
        uint256 found = 0;
        uint256 added = 0;
        
        for (uint256 i = 1; i <= marketCount && added < resultSize; i++) {
            if (markets[i].status == MarketStatus.Open) {
                if (found >= offset) {
                    result[added] = markets[i];
                    added++;
                }
                found++;
            }
        }
        
        return result;
    }
    
    // ============ Admin Functions ============
    
    /**
     * @notice Withdraw accumulated fees
     */
    function withdrawFees() external onlyOwner nonReentrant {
        uint256 amount = accumulatedFees;
        require(amount > 0, "No fees");
        accumulatedFees = 0;
        
        (bool success, ) = payable(owner()).call{value: amount}("");
        require(success, "Withdrawal failed");
    }
    
    /**
     * @notice Update fee
     */
    function setFeeBps(uint256 newFee) external onlyOwner {
        require(newFee <= 1000, "Fee too high"); // Max 10%
        feeBps = newFee;
    }
    
    /**
     * @notice Update minimum bet
     */
    function setMinBet(uint256 newMin) external onlyOwner {
        minBet = newMin;
    }
    
    /**
     * @notice Pause/unpause
     */
    function pause() external onlyOwner { _pause(); }
    function unpause() external onlyOwner { _unpause(); }
    
    // ============ Internal Functions ============
    
    function _buyShares(uint256 marketId, bool isYes) internal {
        require(msg.value >= minBet, "Below minimum bet");
        
        Market storage market = markets[marketId];
        require(market.status == MarketStatus.Open, "Market not open");
        require(block.timestamp < market.endTime, "Trading ended");
        
        uint256 fee = (msg.value * feeBps) / 10000;
        uint256 amountAfterFee = msg.value - fee;
        accumulatedFees += fee;
        
        uint256 shares = getSharesOut(marketId, isYes, msg.value);
        require(shares > 0, "Zero shares");
        
        // Update pool
        if (isYes) {
            market.noShares += amountAfterFee;
            market.yesShares -= shares;
            market.totalYesBets += msg.value;
            positions[marketId][msg.sender].yesShares += shares;
            positions[marketId][msg.sender].yesSpent += msg.value;
        } else {
            market.yesShares += amountAfterFee;
            market.noShares -= shares;
            market.totalNoBets += msg.value;
            positions[marketId][msg.sender].noShares += shares;
            positions[marketId][msg.sender].noSpent += msg.value;
        }
        
        uint256 newPrice = isYes ? getYesPrice(marketId) : getNoPrice(marketId);
        emit SharesPurchased(marketId, msg.sender, isYes, msg.value, shares, newPrice);
    }
    
    function _sellShares(uint256 marketId, bool isYes, uint256 shares) internal {
        require(shares > 0, "Zero shares");
        
        Market storage market = markets[marketId];
        require(market.status == MarketStatus.Open, "Market not open");
        require(block.timestamp < market.endTime, "Trading ended");
        
        Position storage pos = positions[marketId][msg.sender];
        
        if (isYes) {
            require(pos.yesShares >= shares, "Insufficient shares");
            pos.yesShares -= shares;
        } else {
            require(pos.noShares >= shares, "Insufficient shares");
            pos.noShares -= shares;
        }
        
        uint256 payout = getAmountOut(marketId, isYes, shares);
        require(payout > 0, "Zero payout");
        
        // Update pool
        if (isYes) {
            market.yesShares += shares;
            market.noShares -= payout;
        } else {
            market.noShares += shares;
            market.yesShares -= payout;
        }
        
        uint256 fee = (payout * feeBps) / 10000;
        accumulatedFees += fee;
        uint256 netPayout = payout - fee;
        
        (bool success, ) = payable(msg.sender).call{value: netPayout}("");
        require(success, "Payout failed");
        
        emit SharesSold(marketId, msg.sender, isYes, shares, netPayout);
    }
    
    // Allow contract to receive XRP
    receive() external payable {}
}
