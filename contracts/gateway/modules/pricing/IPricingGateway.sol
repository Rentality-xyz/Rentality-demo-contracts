// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../../models/modules/pricing/AssetPricingTypes.sol";

/**
 * What the site of every dApp with the ready Pricing module calls. Copied by Rentality Studio; do not
 * edit. `IGatewaySurface` extends it, so these calls are in the ABI the site reads.
 */
interface IPricingGateway {
    /// Sets the caller's own discounts, for all the assets they list. Whole percent, 0 to 100.
    function setDurationDiscounts(uint256 discount3Days, uint256 discount7Days, uint256 discount30Days) external;

    function getDurationDiscounts(address owner) external view returns (DurationDiscounts memory);

    function durationDiscountPercent(address owner, uint256 rentalDays) external view returns (uint256);
}
