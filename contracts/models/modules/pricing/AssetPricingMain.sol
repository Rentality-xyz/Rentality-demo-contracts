// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../base/pricing/PricingBase.sol";
import "../../../infrastructure/upgradeable/UUPSOwnable.sol";
import "./AssetPricingTypes.sol";

/**
 * Pricing and discounts, the ready module. Copied into every dApp by Rentality Studio; do not edit.
 *
 * Each owner sets three discounts for longer bookings: from 3, from 7 and from 30 days. The gateway
 * takes the one a booking reaches off the booking's price, never off its deposit.
 *
 * Storage is append-only, for ever: every deployed dApp holds its owners' discounts in this order.
 * A new variable goes after `discounts`, never between the existing ones.
 */
contract AssetPricingMain is PricingBase, UUPSOwnable {
    /// More would mean the owner pays the guest.
    uint256 public constant MAX_DISCOUNT_PERCENT = 100;

    address public gateway;
    mapping(address => DurationDiscounts) private discounts;

    event DurationDiscountsSet(address indexed owner, uint256 discount3Days, uint256 discount7Days, uint256 discount30Days);

    error NotGateway();
    error DiscountTooHigh(uint256 percent);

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

    function initialize(address initialOwner) public initializer {
        __Ownable_init();
        _transferOwnership(initialOwner);
    }

    function setGateway(address gateway_) external onlyOwner {
        gateway = gateway_;
    }

    /// @param owner the asset owner the gateway is acting for; only the gateway can say who that is
    function setDurationDiscounts(address owner, uint256 discount3Days, uint256 discount7Days, uint256 discount30Days)
        external
        onlyGateway
    {
        _checkPercent(discount3Days);
        _checkPercent(discount7Days);
        _checkPercent(discount30Days);
        discounts[owner] = DurationDiscounts(discount3Days, discount7Days, discount30Days);
        emit DurationDiscountsSet(owner, discount3Days, discount7Days, discount30Days);
    }

    function getDurationDiscounts(address owner) external view returns (DurationDiscounts memory) {
        return discounts[owner];
    }

    /// The percentage a booking of `rentalDays` gets from this owner: the longest step it reaches that
    /// the owner set. A step left at 0 is no step, so 7% from 7 days with nothing from 30 days is still
    /// 7% for a booking of 40 days.
    function discountPercent(address owner, uint256 rentalDays) public view returns (uint256) {
        DurationDiscounts memory owned = discounts[owner];
        if (rentalDays >= 30 && owned.discount30Days > 0) return owned.discount30Days;
        if (rentalDays >= 7 && owned.discount7Days > 0) return owned.discount7Days;
        if (rentalDays >= 3) return owned.discount3Days;
        return 0;
    }

    /**
     * @param price the booking's price before the discount, without the deposit
     * @return discounted what the guest pays for the booking itself
     * @return discount what was taken off
     */
    function applyDiscount(address owner, uint256 price, uint256 rentalDays)
        external
        view
        returns (uint256 discounted, uint256 discount)
    {
        discount = (price * discountPercent(owner, rentalDays)) / 100;
        discounted = price - discount;
    }

    function _checkPercent(uint256 percent) private pure {
        if (percent > MAX_DISCOUNT_PERCENT) revert DiscountTooHigh(percent);
    }
}
