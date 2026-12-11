// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../base/investment/InvestmentBase.sol";
import "../../base/asset/IAsset.sol";
import "../../../infrastructure/upgradeable/UUPSOwnable.sol";
import "./AssetInvestmentTypes.sol";

/**
 * Investments, the ready module. Copied into every dApp by Rentality Studio; do not edit.
 *
 * How it works:
 * - The owner of an asset opens one funding round for it, with a target in the network's currency.
 * - Anyone invests any amount until the target is reached. The money goes straight to the owner.
 * - The round closes by itself when the target is reached, or earlier when the owner closes it.
 * - Once it is closed, the owner pays income into it, and every investor claims a share of that
 *   income in proportion to what they put in.
 *
 * Income is taken only after the round is closed. If it were taken while people could still invest,
 * a later investor would shrink the shares of those who had already claimed, and the last to claim
 * would find less money than they were owed.
 *
 * Storage is append-only, for ever: every deployed dApp holds its investors' data in this order.
 * A new variable goes after `investorCounts`, never between the existing ones.
 */
contract AssetInvestmentMain is InvestmentBase, UUPSOwnable {
    address public gateway;
    IAsset public assetModel;

    mapping(uint256 => InvestmentRound) private rounds;
    mapping(uint256 => mapping(address => uint256)) private invested;
    mapping(uint256 => mapping(address => uint256)) private claimed;
    mapping(uint256 => uint256) private investorCounts;

    event InvestmentOpened(uint256 indexed investmentId, uint256 indexed assetId, address indexed creator, uint256 targetAmount);
    event InvestmentClosed(uint256 indexed investmentId, uint256 fundedAmount);
    event Invested(uint256 indexed investmentId, address indexed investor, uint256 amount);
    event InvestmentIncomePaid(uint256 indexed investmentId, address indexed creator, uint256 amount);
    event InvestmentIncomeClaimed(uint256 indexed investmentId, address indexed investor, uint256 amount);

    error NotGateway();
    error NotAssetOwner(uint256 assetId, address caller);
    error NotRoundCreator(uint256 investmentId, address caller);
    error InvalidTargetAmount();
    error RoundAlreadyExists(uint256 assetId, uint256 investmentId);
    error RoundDoesNotExist(uint256 investmentId);
    error RoundClosed(uint256 investmentId);
    error RoundStillOpen(uint256 investmentId);
    error NothingInvested(uint256 investmentId);
    error ZeroAmount();
    error AmountAboveRemaining(uint256 remaining);
    error NothingToClaim();
    error TransferFailed();

    modifier onlyGateway() {
        if (msg.sender != gateway) {
            revert NotGateway();
        }
        _;
    }

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /// @param assetModel_ the dApp's asset contract; it answers who owns an asset.
    function initialize(address initialOwner, address assetModel_) public initializer {
        __Ownable_init();
        _transferOwnership(initialOwner);
        assetModel = IAsset(assetModel_);
    }

    function setGateway(address gateway_) external onlyOwner {
        gateway = gateway_;
    }

    function setAssetModel(address assetModel_) external onlyOwner {
        assetModel = IAsset(assetModel_);
    }

    function openRound(uint256 assetId, address creator, uint256 targetAmount) external onlyGateway returns (uint256) {
        if (targetAmount == 0) revert InvalidTargetAmount();
        if (assetModel.getOwner(assetId) != creator) revert NotAssetOwner(assetId, creator);
        uint256 existing = carIdToInvestmentId[assetId];
        if (existing != 0) revert RoundAlreadyExists(assetId, existing);

        uint256 investmentId = _nextInvestmentId();
        carIdToInvestmentId[assetId] = investmentId;
        investmentIdToCreator[investmentId] = creator;
        investmentIdToListed[investmentId] = true;

        rounds[investmentId] = InvestmentRound({
            id: investmentId,
            assetId: assetId,
            creator: creator,
            targetAmount: targetAmount,
            fundedAmount: 0,
            incomePaid: 0,
            open: true,
            createdAt: uint64(block.timestamp)
        });

        emit InvestmentOpened(investmentId, assetId, creator, targetAmount);
        return investmentId;
    }

    function closeRound(uint256 investmentId, address creator) external onlyGateway {
        InvestmentRound storage round = _existing(investmentId);
        if (round.creator != creator) revert NotRoundCreator(investmentId, creator);
        if (!round.open) revert RoundClosed(investmentId);
        round.open = false;
        emit InvestmentClosed(investmentId, round.fundedAmount);
    }

    function invest(uint256 investmentId, address investor) external payable onlyGateway {
        InvestmentRound storage round = _existing(investmentId);
        if (!round.open) revert RoundClosed(investmentId);
        if (msg.value == 0) revert ZeroAmount();
        uint256 remaining = round.targetAmount - round.fundedAmount;
        if (msg.value > remaining) revert AmountAboveRemaining(remaining);

        if (invested[investmentId][investor] == 0) {
            investorCounts[investmentId] += 1;
        }
        invested[investmentId][investor] += msg.value;
        round.fundedAmount += msg.value;
        investmentIdToFundedAmount[investmentId] = round.fundedAmount;

        emit Invested(investmentId, investor, msg.value);
        if (round.fundedAmount == round.targetAmount) {
            round.open = false;
            emit InvestmentClosed(investmentId, round.fundedAmount);
        }

        // Last, after every number above is final: the owner receives the money as it comes in.
        (bool sent, ) = payable(round.creator).call{value: msg.value}("");
        if (!sent) revert TransferFailed();
    }

    function payIncome(uint256 investmentId, address creator) external payable onlyGateway {
        InvestmentRound storage round = _existing(investmentId);
        if (round.creator != creator) revert NotRoundCreator(investmentId, creator);
        if (round.open) revert RoundStillOpen(investmentId);
        if (round.fundedAmount == 0) revert NothingInvested(investmentId);
        if (msg.value == 0) revert ZeroAmount();

        round.incomePaid += msg.value;
        emit InvestmentIncomePaid(investmentId, creator, msg.value);
    }

    function claimIncome(uint256 investmentId, address investor) external onlyGateway returns (uint256) {
        _existing(investmentId);
        uint256 amount = claimableBy(investmentId, investor);
        if (amount == 0) revert NothingToClaim();

        claimed[investmentId][investor] += amount;
        emit InvestmentIncomeClaimed(investmentId, investor, amount);

        (bool sent, ) = payable(investor).call{value: amount}("");
        if (!sent) revert TransferFailed();
        return amount;
    }

    function getRound(uint256 investmentId) external view returns (InvestmentRound memory) {
        return rounds[investmentId];
    }

    function roundIdForAsset(uint256 assetId) external view returns (uint256) {
        return carIdToInvestmentId[assetId];
    }

    function investedBy(uint256 investmentId, address investor) external view returns (uint256) {
        return invested[investmentId][investor];
    }

    function claimedBy(uint256 investmentId, address investor) external view returns (uint256) {
        return claimed[investmentId][investor];
    }

    function investorCount(uint256 investmentId) external view returns (uint256) {
        return investorCounts[investmentId];
    }

    /// What this investor can take out now: their share of all income paid, less what they took.
    function claimableBy(uint256 investmentId, address investor) public view returns (uint256) {
        InvestmentRound storage round = rounds[investmentId];
        uint256 share = invested[investmentId][investor];
        if (round.fundedAmount == 0 || share == 0) {
            return 0;
        }
        uint256 entitled = (share * round.incomePaid) / round.fundedAmount;
        uint256 taken = claimed[investmentId][investor];
        return entitled > taken ? entitled - taken : 0;
    }

    function getFundingInfo(uint256 investmentId) external view override returns (InvestmentFundingInfo memory) {
        InvestmentRound storage round = rounds[investmentId];
        return InvestmentFundingInfo({
            targetAmount: round.targetAmount,
            fundedAmount: round.fundedAmount,
            currency: address(0),
            listed: investmentIdToListed[investmentId],
            inProgress: round.open
        });
    }

    function getPaymentsInfo(uint256 /* assetId */) external view override returns (InvestmentPayoutRoute memory) {
        return InvestmentPayoutRoute({creatorPercents: 100, pool: address(this), currency: address(0)});
    }

    function _existing(uint256 investmentId) private view returns (InvestmentRound storage round) {
        round = rounds[investmentId];
        if (round.id == 0) revert RoundDoesNotExist(investmentId);
    }
}
