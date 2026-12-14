// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../../models/modules/referral/AssetReferralTypes.sol";

/**
 * What the site of every dApp with the ready Referral module calls. Copied by Rentality Studio; do
 * not edit. `IGatewaySurface` extends it, so these calls are in the ABI the site reads.
 */
interface IReferralGateway {
    /// The caller's own code, made on first use.
    function createReferralCode() external returns (bytes4);

    /// Enters somebody's code, once.
    function applyReferralCode(bytes4 code) external;

    /// Moves the caller's waiting points onto their balance.
    function claimReferralPoints() external returns (uint256);

    /// Owner of the dApp only.
    function setReferralPoints(ReferralPoints calldata points) external;

    /// Owner of the dApp only. The first level starts at 0, each next one higher.
    function setReferralLevels(ReferralLevel[4] calldata levels) external;

    function getReferralAccount(address user) external view returns (ReferralAccount memory);

    function getReferralReadyToClaim(address user) external view returns (ReferralEntry[] memory);

    function getReferralHistory(address user) external view returns (ReferralEntry[] memory);

    /// What each action gives, the four levels, and who may change them: the dApp's owner, or zero when anybody may.
    function getReferralSettings()
        external
        view
        returns (ReferralPoints memory points, ReferralLevel[4] memory levels, address admin);

    /// The owner of a code, or zero when nobody has it.
    function referralCodeOwner(bytes4 code) external view returns (address);

    /// The discount the user's level gives, in whole percent.
    function referralDiscountPercent(address user) external view returns (uint256);
}
