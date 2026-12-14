// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../gateway/modules/referral/ReferralGateway.sol";

/// Test stand-in for a dApp's AppGateway, used only by test/modules/ReferralModule.test.js. Lives in
/// the contracts library only; never deployed.
contract ReferralGatewayHarness is ReferralGateway {
    function setReferralMain(address referralMain_) external {
        _setReferralMain(referralMain_);
    }

    /// The booking price as a dApp's quote would take it, for the caller as the guest.
    function quote(uint256 price) external view returns (uint256 discounted, uint256 discount) {
        return _applyReferralDiscount(msg.sender, price);
    }

    function completeBooking(address guest, uint256 bookingId) external {
        _referralBookingCompleted(guest, bookingId);
    }
}
