// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./IPricingGateway.sol";
import "../../../models/modules/pricing/AssetPricingMain.sol";

/**
 * The gateway's half of the ready Pricing module. Copied by Rentality Studio; do not edit.
 *
 * AppGateway inherits this as its last parent, adds one owner-only setter that calls
 * `_setPricingMain`, and passes every booking price through `_applyDurationDiscount`, in the quote
 * and when the booking is created, so the guest is charged what the quote showed. The address is
 * kept in a slot of its own rather than in a state variable, so adding the module to a gateway that
 * is already deployed moves none of the gateway's own data.
 */
abstract contract PricingGateway is IPricingGateway {
    bytes32 private constant PRICING_MAIN_SLOT =
        bytes32(uint256(keccak256("rentality.studio.gateway.pricing-main")) - 1);

    error PricingModuleNotConnected();

    function pricingMainAddress() public view returns (address value) {
        bytes32 slot = PRICING_MAIN_SLOT;
        assembly {
            value := sload(slot)
        }
    }

    function _setPricingMain(address pricingMain_) internal {
        bytes32 slot = PRICING_MAIN_SLOT;
        assembly {
            sstore(slot, pricingMain_)
        }
    }

    function _pricingMain() private view returns (AssetPricingMain) {
        address value = pricingMainAddress();
        if (value == address(0)) revert PricingModuleNotConnected();
        return AssetPricingMain(value);
    }

    /**
     * The booking price after the owner's discount. Call it with the price before the discount and
     * without the deposit, in the quote and when creating the booking alike.
     *
     * Until the module is connected nothing is taken off, so bookings keep working while a dApp that
     * is being upgraded has its new gateway but not yet its pricing contract. The site shows no
     * discounts in that moment either: its reads are refused until the contract is connected.
     *
     * @return discounted what the guest pays for the booking itself
     * @return discount what was taken off
     */
    function _applyDurationDiscount(address owner, uint256 price, uint256 rentalDays)
        internal
        view
        returns (uint256 discounted, uint256 discount)
    {
        address value = pricingMainAddress();
        if (value == address(0)) {
            return (price, 0);
        }
        return AssetPricingMain(value).applyDiscount(owner, price, rentalDays);
    }

    function setDurationDiscounts(uint256 discount3Days, uint256 discount7Days, uint256 discount30Days)
        external
        override
    {
        _pricingMain().setDurationDiscounts(msg.sender, discount3Days, discount7Days, discount30Days);
    }

    function getDurationDiscounts(address owner) external view override returns (DurationDiscounts memory) {
        return _pricingMain().getDurationDiscounts(owner);
    }

    function durationDiscountPercent(address owner, uint256 rentalDays) external view override returns (uint256) {
        return _pricingMain().discountPercent(owner, rentalDays);
    }
}
