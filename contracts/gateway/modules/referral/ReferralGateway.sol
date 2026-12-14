// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./IReferralGateway.sol";
import "../../../models/modules/referral/AssetReferralMain.sol";

/**
 * The gateway's half of the ready Referral module. Copied by Rentality Studio; do not edit.
 *
 * AppGateway inherits this among its last parents and adds one owner-only setter that calls
 * `_setReferralMain`. Two of its own flows call in here:
 * - the booking price goes through `_applyReferralDiscount(msg.sender, price)` after the owner's
 *   discounts, in the quote and when the booking is created, so the guest is charged what the quote
 *   showed;
 * - when a booking is completed, `_referralBookingCompleted(guest, bookingId)` gives its points.
 *
 * The address is kept in a slot of its own rather than in a state variable, so adding the module to a
 * gateway that is already deployed moves none of the gateway's own data. Until it is connected, both
 * hooks do nothing, so bookings keep working while a dApp is being upgraded.
 */
abstract contract ReferralGateway is IReferralGateway {
    bytes32 private constant REFERRAL_MAIN_SLOT =
        bytes32(uint256(keccak256("rentality.studio.gateway.referral-main")) - 1);

    error ReferralModuleNotConnected();

    function referralMainAddress() public view returns (address value) {
        bytes32 slot = REFERRAL_MAIN_SLOT;
        assembly {
            value := sload(slot)
        }
    }

    function _setReferralMain(address referralMain_) internal {
        bytes32 slot = REFERRAL_MAIN_SLOT;
        assembly {
            sstore(slot, referralMain_)
        }
    }

    function _referralMain() private view returns (AssetReferralMain) {
        address value = referralMainAddress();
        if (value == address(0)) revert ReferralModuleNotConnected();
        return AssetReferralMain(value);
    }

    /**
     * The booking price after the guest's level discount. Call it with the price after the owner's
     * own discounts and without the deposit, in the quote and when creating the booking alike, with
     * the guest as `msg.sender` sees them. A quote read with no wallet has no guest and no discount.
     *
     * @return discounted what the guest pays for the booking itself
     * @return discount what their level took off
     */
    function _applyReferralDiscount(address guest, uint256 price)
        internal
        view
        returns (uint256 discounted, uint256 discount)
    {
        address value = referralMainAddress();
        if (value == address(0) || guest == address(0)) {
            return (price, 0);
        }
        return AssetReferralMain(value).applyDiscount(guest, price);
    }

    /// Gives the points for a completed booking. Safe to call twice for the same booking.
    function _referralBookingCompleted(address guest, uint256 bookingId) internal {
        address value = referralMainAddress();
        if (value == address(0)) {
            return;
        }
        AssetReferralMain(value).bookingCompleted(guest, bookingId);
    }

    function createReferralCode() external override returns (bytes4) {
        return _referralMain().ensureCode(msg.sender);
    }

    function applyReferralCode(bytes4 code) external override {
        _referralMain().applyCode(msg.sender, code);
    }

    function claimReferralPoints() external override returns (uint256) {
        return _referralMain().claim(msg.sender);
    }

    function setReferralPoints(ReferralPoints calldata points) external override {
        _referralMain().setPoints(msg.sender, points);
    }

    function setReferralLevels(ReferralLevel[4] calldata levels) external override {
        _referralMain().setLevels(msg.sender, levels);
    }

    function getReferralAccount(address user) external view override returns (ReferralAccount memory) {
        return _referralMain().account(user);
    }

    function getReferralReadyToClaim(address user) external view override returns (ReferralEntry[] memory) {
        return _referralMain().readyToClaim(user);
    }

    function getReferralHistory(address user) external view override returns (ReferralEntry[] memory) {
        return _referralMain().history(user);
    }

    function getReferralSettings()
        external
        view
        override
        returns (ReferralPoints memory points, ReferralLevel[4] memory levels, address admin)
    {
        AssetReferralMain main = _referralMain();
        return (main.points(), main.allLevels(), main.referralAdmin());
    }

    function referralCodeOwner(bytes4 code) external view override returns (address) {
        return _referralMain().codeOwner(code);
    }

    function referralDiscountPercent(address user) external view override returns (uint256) {
        return _referralMain().discountPercent(user);
    }
}
