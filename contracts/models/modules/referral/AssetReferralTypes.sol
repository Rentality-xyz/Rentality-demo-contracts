// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Ready module, copied into every dApp by Rentality Studio. Do not edit: the Studio checks that this
// file is unchanged, and every dApp built with the module must keep reading its data the same way.

/// What a user earned points for. New actions go at the end: stored history keeps these numbers.
enum ReferralAction {
    /// They entered somebody's code.
    JoinedWithCode,
    /// Somebody entered their code.
    InvitedJoined,
    /// A booking of theirs, as the guest, was completed.
    BookingCompleted,
    /// A booking of somebody they invited was completed.
    InvitedBookingCompleted
}

/// How many points each action gives. Set by the dApp's owner; 0 gives nothing for that action.
struct ReferralPoints {
    uint256 joinedWithCode;
    uint256 invitedJoined;
    uint256 bookingCompleted;
    uint256 invitedBookingCompleted;
}

/**
 * One of the four levels a user reaches by the points they have claimed, as Rentality's tiers. The
 * first level starts at 0 points; each next one starts higher. A level's discount comes off the
 * price of every booking the user makes, after the owner's own discounts, and never off the deposit.
 * Claimed points are not spent on it: a level, once reached, stays.
 */
struct ReferralLevel {
    uint256 fromPoints;
    uint256 discountPercent;
}

/// Points earned for one action, waiting to be claimed or already claimed.
struct ReferralEntry {
    ReferralAction action;
    uint256 points;
    uint64 earnedAt;
    /// The other person the points came through: the inviter or the invited user; zero for one's own booking.
    address other;
    /// The booking the points came from; zero when there is none.
    uint256 bookingId;
}

/// Everything the Referrals page shows about one user.
struct ReferralAccount {
    /// Their own code; zero until they create one.
    bytes4 code;
    /// Who invited them; zero when nobody did.
    address invitedBy;
    /// How many people entered their code.
    uint256 invitedCount;
    /// Points claimed so far. They decide the level.
    uint256 points;
    /// Points earned and not yet claimed.
    uint256 readyToClaim;
    /// 0 to 3: the level their claimed points reach.
    uint256 level;
    /// The discount that level gives, in whole percent.
    uint256 discountPercent;
}
