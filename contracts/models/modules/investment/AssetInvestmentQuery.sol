// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./AssetInvestmentMain.sol";
import "./AssetInvestmentTypes.sol";

/// Read assembly for the ready Investments module. Copied by Rentality Studio; do not edit.
library AssetInvestmentQuery {
    function getView(AssetInvestmentMain main, uint256 investmentId, address user)
        internal
        view
        returns (InvestmentView memory result)
    {
        InvestmentRound memory round = main.getRound(investmentId);
        result.investmentId = round.id;
        result.assetId = round.assetId;
        result.creator = round.creator;
        result.targetAmount = round.targetAmount;
        result.fundedAmount = round.fundedAmount;
        result.incomePaid = round.incomePaid;
        result.open = round.open;
        if (round.id == 0) {
            return result;
        }
        result.investorCount = main.investorCount(investmentId);
        if (user != address(0)) {
            result.userInvested = main.investedBy(investmentId, user);
            result.userClaimable = main.claimableBy(investmentId, user);
            result.userClaimed = main.claimedBy(investmentId, user);
        }
    }

    function getViewByAsset(AssetInvestmentMain main, uint256 assetId, address user)
        internal
        view
        returns (InvestmentView memory result)
    {
        uint256 investmentId = main.roundIdForAsset(assetId);
        if (investmentId == 0) {
            result.assetId = assetId;
            return result;
        }
        return getView(main, investmentId, user);
    }

    /// Rounds `offset + 1` to `offset + limit`, oldest first.
    function listViews(AssetInvestmentMain main, uint256 offset, uint256 limit, address user)
        internal
        view
        returns (InvestmentView[] memory views)
    {
        uint256 total = main.getInvestmentCount();
        if (offset >= total) {
            return new InvestmentView[](0);
        }
        uint256 count = total - offset;
        if (count > limit) {
            count = limit;
        }
        views = new InvestmentView[](count);
        for (uint256 i = 0; i < count; i++) {
            views[i] = getView(main, offset + i + 1, user);
        }
    }
}
