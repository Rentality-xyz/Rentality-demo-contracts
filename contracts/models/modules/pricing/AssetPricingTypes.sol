// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Ready module, copied into every dApp by Rentality Studio. Do not edit: the Studio checks that this
// file is unchanged, and every dApp built with the module must keep reading its data the same way.

/**
 * An owner's discounts for longer bookings, in whole percent. They belong to the owner, not to an
 * asset: set once, they apply to every asset that owner lists.
 *
 * The longest step a booking reaches is the one taken: a 10-day booking gets `discount7Days`, never
 * `discount3Days` on top of it. Zero means no discount at that step.
 */
struct DurationDiscounts {
    uint256 discount3Days;
    uint256 discount7Days;
    uint256 discount30Days;
}
