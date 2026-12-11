// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./IInvestmentGateway.sol";
import "../../../models/modules/investment/AssetInvestmentMain.sol";
import "../../../models/modules/investment/AssetInvestmentQuery.sol";

/**
 * The gateway's half of the ready Investments module. Copied by Rentality Studio; do not edit.
 *
 * AppGateway inherits this as its last parent and adds one owner-only setter that calls
 * `_setInvestmentMain`. The address is kept in a slot of its own rather than in a state variable, so
 * adding the module to a gateway that is already deployed moves none of the gateway's own data.
 */
abstract contract InvestmentGateway is IInvestmentGateway {
    bytes32 private constant INVESTMENT_MAIN_SLOT =
        bytes32(uint256(keccak256("rentality.studio.gateway.investment-main")) - 1);

    error InvestmentModuleNotConnected();

    function investmentMainAddress() public view returns (address value) {
        bytes32 slot = INVESTMENT_MAIN_SLOT;
        assembly {
            value := sload(slot)
        }
    }

    function _setInvestmentMain(address investmentMain_) internal {
        bytes32 slot = INVESTMENT_MAIN_SLOT;
        assembly {
            sstore(slot, investmentMain_)
        }
    }

    function _investmentMain() private view returns (AssetInvestmentMain) {
        address value = investmentMainAddress();
        if (value == address(0)) revert InvestmentModuleNotConnected();
        return AssetInvestmentMain(value);
    }

    function openInvestment(uint256 assetId, uint256 targetAmount) external override returns (uint256) {
        return _investmentMain().openRound(assetId, msg.sender, targetAmount);
    }

    function closeInvestment(uint256 investmentId) external override {
        _investmentMain().closeRound(investmentId, msg.sender);
    }

    function invest(uint256 investmentId) external payable override {
        _investmentMain().invest{value: msg.value}(investmentId, msg.sender);
    }

    function payInvestmentIncome(uint256 investmentId) external payable override {
        _investmentMain().payIncome{value: msg.value}(investmentId, msg.sender);
    }

    function claimInvestmentIncome(uint256 investmentId) external override returns (uint256) {
        return _investmentMain().claimIncome(investmentId, msg.sender);
    }

    function getInvestment(uint256 investmentId, address user)
        external
        view
        override
        returns (InvestmentView memory)
    {
        return AssetInvestmentQuery.getView(_investmentMain(), investmentId, user);
    }

    function getInvestmentByAsset(uint256 assetId, address user)
        external
        view
        override
        returns (InvestmentView memory)
    {
        return AssetInvestmentQuery.getViewByAsset(_investmentMain(), assetId, user);
    }

    function investmentCount() external view override returns (uint256) {
        return _investmentMain().getInvestmentCount();
    }

    function listInvestments(uint256 offset, uint256 limit, address user)
        external
        view
        override
        returns (InvestmentView[] memory)
    {
        return AssetInvestmentQuery.listViews(_investmentMain(), offset, limit, user);
    }
}
