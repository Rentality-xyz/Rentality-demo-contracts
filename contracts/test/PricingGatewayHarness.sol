// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../gateway/modules/pricing/PricingGateway.sol";

/// Test stand-in for a dApp's AppGateway, used only by test/modules/PricingModule.test.js. Lives in
/// the contracts library only; never deployed.
contract PricingGatewayHarness is PricingGateway {
    function setPricingMain(address pricingMain_) external {
        _setPricingMain(pricingMain_);
    }

    function quote(address owner, uint256 price, uint256 rentalDays)
        external
        view
        returns (uint256 discounted, uint256 discount)
    {
        return _applyDurationDiscount(owner, price, rentalDays);
    }
}
