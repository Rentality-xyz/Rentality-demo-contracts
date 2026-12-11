// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../../models/modules/investment/AssetInvestmentTypes.sol";

/**
 * What the site of every dApp with the ready Investments module calls. Copied by Rentality Studio;
 * do not edit. `IGatewaySurface` extends it, so these calls are in the ABI the site reads.
 */
interface IInvestmentGateway {
    function openInvestment(uint256 assetId, uint256 targetAmount) external returns (uint256);

    function closeInvestment(uint256 investmentId) external;

    function invest(uint256 investmentId) external payable;

    function payInvestmentIncome(uint256 investmentId) external payable;

    function claimInvestmentIncome(uint256 investmentId) external returns (uint256);

    function getInvestment(uint256 investmentId, address user) external view returns (InvestmentView memory);

    function getInvestmentByAsset(uint256 assetId, address user) external view returns (InvestmentView memory);

    function investmentCount() external view returns (uint256);

    function listInvestments(uint256 offset, uint256 limit, address user)
        external
        view
        returns (InvestmentView[] memory);
}
