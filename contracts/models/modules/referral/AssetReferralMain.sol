// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../../../infrastructure/upgradeable/UUPSOwnable.sol";
import "./AssetReferralTypes.sol";

/**
 * Referral program, the ready module. Copied into every dApp by Rentality Studio; do not edit.
 *
 * Every user can have a code. Somebody who enters it once becomes the code owner's invitee: both
 * earn points then, and again each time a booking of the invitee is completed, as the guest earns
 * points for their own completed bookings. Points earned wait until the user claims them; claimed
 * points decide the user's level, and each level gives a discount off the price of their bookings,
 * as Rentality's tiers do. How many points each action gives, where each level starts and what it
 * gives are set by the programme's admin: the dApp's owner, whom Studio names with
 * `setReferralAdmin` when it deploys. With no admin named, which is a dApp generated without a
 * connected wallet, anybody may change them, as anybody may add listings to such a dApp.
 *
 * The contract's own owner is the wallet that deploys and upgrades it, the platform's; it only names
 * the admin and connects the gateway.
 *
 * Built on its own types rather than on `models/base/referral`: that base is Rentality's own
 * programme (KYC, daily listing points, claims), which a generated dApp has none of.
 *
 * Storage is append-only, for ever: every deployed dApp holds its users' points in this order. A new
 * variable goes after the last one, never between the existing ones.
 */
contract AssetReferralMain is UUPSOwnable {
    uint256 public constant LEVEL_COUNT = 4;
    /// More would mean the asset owner pays the guest.
    uint256 public constant MAX_DISCOUNT_PERCENT = 100;

    address public gateway;
    ReferralPoints private pointsPerAction;
    ReferralLevel[4] private levels;

    mapping(address => bytes4) private codes;
    mapping(bytes4 => address) private codeOwners;
    mapping(address => address) private inviters;
    mapping(address => uint256) private invitedCounts;
    mapping(address => uint256) private claimedPoints;
    mapping(address => ReferralEntry[]) private readyEntries;
    mapping(address => ReferralEntry[]) private claimedEntries;
    mapping(uint256 => bool) private bookingsCounted;
    /// Who may change the programme; zero lets anybody.
    address public referralAdmin;

    event ReferralCodeCreated(address indexed user, bytes4 code);
    event ReferralCodeApplied(address indexed user, address indexed inviter, bytes4 code);
    event ReferralPointsEarned(address indexed user, ReferralAction action, uint256 points, address other, uint256 bookingId);
    event ReferralPointsClaimed(address indexed user, uint256 points, uint256 balance);
    event ReferralPointsChanged(uint256 joinedWithCode, uint256 invitedJoined, uint256 bookingCompleted, uint256 invitedBookingCompleted);
    event ReferralLevelsChanged();
    event ReferralAdminChanged(address admin);

    error NotGateway();
    error NotReferralAdmin();
    error ReferralCodeNotFound(bytes4 code);
    error ReferralCodeAlreadyApplied();
    error OwnReferralCode();
    error NothingToClaim();
    error ReferralDiscountTooHigh(uint256 percent);
    error ReferralLevelsOutOfOrder();

    modifier onlyGateway() {
        if (msg.sender != gateway) {
            revert NotGateway();
        }
        _;
    }

    /// @param caller the person the gateway is acting for; only the admin may change the programme, or anybody while there is none
    modifier onlyReferralAdmin(address caller) {
        if (referralAdmin != address(0) && caller != referralAdmin) {
            revert NotReferralAdmin();
        }
        _;
    }

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /// Starts with points and levels that work without any setting, so the programme runs from the first day.
    function initialize(address initialOwner) public initializer {
        __Ownable_init();
        _transferOwnership(initialOwner);
        pointsPerAction = ReferralPoints({
            joinedWithCode: 50,
            invitedJoined: 50,
            bookingCompleted: 50,
            invitedBookingCompleted: 100
        });
        levels[0] = ReferralLevel(0, 0);
        levels[1] = ReferralLevel(500, 3);
        levels[2] = ReferralLevel(1500, 5);
        levels[3] = ReferralLevel(5000, 10);
    }

    function setGateway(address gateway_) external onlyOwner {
        gateway = gateway_;
    }

    /// Names the dApp's owner as the one who may change the programme; zero lets anybody.
    function setReferralAdmin(address admin) external onlyOwner {
        referralAdmin = admin;
        emit ReferralAdminChanged(admin);
    }

    // ---------------------------------------------------------------------------------------------
    // Called by the gateway for a user

    /// The user's code, made the first time it is asked for. Codes never change once made.
    function ensureCode(address user) external onlyGateway returns (bytes4) {
        return _ensureCode(user);
    }

    /// Makes `user` the invitee of the code's owner. Once per user, never one's own code.
    function applyCode(address user, bytes4 code) external onlyGateway {
        if (inviters[user] != address(0)) revert ReferralCodeAlreadyApplied();
        address inviter = codeOwners[code];
        if (code == bytes4(0) || inviter == address(0)) revert ReferralCodeNotFound(code);
        if (inviter == user) revert OwnReferralCode();

        _ensureCode(user);
        inviters[user] = inviter;
        invitedCounts[inviter] += 1;
        emit ReferralCodeApplied(user, inviter, code);

        _earn(user, ReferralAction.JoinedWithCode, pointsPerAction.joinedWithCode, inviter, 0);
        _earn(inviter, ReferralAction.InvitedJoined, pointsPerAction.invitedJoined, user, 0);
    }

    /// Points for a completed booking: to its guest, and to whoever invited the guest. Counted once per booking.
    function bookingCompleted(address guest, uint256 bookingId) external onlyGateway {
        if (guest == address(0) || bookingsCounted[bookingId]) {
            return;
        }
        bookingsCounted[bookingId] = true;
        _ensureCode(guest);

        _earn(guest, ReferralAction.BookingCompleted, pointsPerAction.bookingCompleted, address(0), bookingId);
        address inviter = inviters[guest];
        if (inviter != address(0)) {
            _earn(inviter, ReferralAction.InvitedBookingCompleted, pointsPerAction.invitedBookingCompleted, guest, bookingId);
        }
    }

    /// Moves every point waiting for the user onto their balance.
    function claim(address user) external onlyGateway returns (uint256 claimed) {
        ReferralEntry[] storage ready = readyEntries[user];
        if (ready.length == 0) revert NothingToClaim();
        for (uint256 i = 0; i < ready.length; i++) {
            claimed += ready[i].points;
            claimedEntries[user].push(ready[i]);
        }
        delete readyEntries[user];
        claimedPoints[user] += claimed;
        emit ReferralPointsClaimed(user, claimed, claimedPoints[user]);
    }

    // ---------------------------------------------------------------------------------------------
    // The dApp owner's settings, through the gateway

    function setPoints(address caller, ReferralPoints calldata next) external onlyGateway onlyReferralAdmin(caller) {
        pointsPerAction = next;
        emit ReferralPointsChanged(next.joinedWithCode, next.invitedJoined, next.bookingCompleted, next.invitedBookingCompleted);
    }

    /// The first level must start at 0, each next one higher than the one before.
    function setLevels(address caller, ReferralLevel[4] calldata next) external onlyGateway onlyReferralAdmin(caller) {
        if (next[0].fromPoints != 0) revert ReferralLevelsOutOfOrder();
        for (uint256 i = 0; i < LEVEL_COUNT; i++) {
            if (next[i].discountPercent > MAX_DISCOUNT_PERCENT) revert ReferralDiscountTooHigh(next[i].discountPercent);
            if (i > 0 && next[i].fromPoints <= next[i - 1].fromPoints) revert ReferralLevelsOutOfOrder();
            levels[i] = next[i];
        }
        emit ReferralLevelsChanged();
    }

    // ---------------------------------------------------------------------------------------------
    // Reads

    function account(address user) external view returns (ReferralAccount memory) {
        uint256 level = levelOf(claimedPoints[user]);
        return ReferralAccount({
            code: codes[user],
            invitedBy: inviters[user],
            invitedCount: invitedCounts[user],
            points: claimedPoints[user],
            readyToClaim: _readyTotal(user),
            level: level,
            discountPercent: levels[level].discountPercent
        });
    }

    function readyToClaim(address user) external view returns (ReferralEntry[] memory) {
        return readyEntries[user];
    }

    /// Points already claimed, oldest first.
    function history(address user) external view returns (ReferralEntry[] memory) {
        return claimedEntries[user];
    }

    function points() external view returns (ReferralPoints memory) {
        return pointsPerAction;
    }

    function allLevels() external view returns (ReferralLevel[4] memory) {
        return levels;
    }

    function codeOwner(bytes4 code) external view returns (address) {
        return codeOwners[code];
    }

    /// The highest level whose start the points reach.
    function levelOf(uint256 claimed) public view returns (uint256) {
        for (uint256 i = LEVEL_COUNT - 1; i > 0; i--) {
            if (claimed >= levels[i].fromPoints) return i;
        }
        return 0;
    }

    function discountPercent(address user) public view returns (uint256) {
        return levels[levelOf(claimedPoints[user])].discountPercent;
    }

    /**
     * @param price the booking's price after the owner's own discounts, without the deposit
     * @return discounted what the guest pays for the booking itself
     * @return discount what their level took off
     */
    function applyDiscount(address guest, uint256 price) external view returns (uint256 discounted, uint256 discount) {
        discount = (price * discountPercent(guest)) / 100;
        discounted = price - discount;
    }

    // ---------------------------------------------------------------------------------------------

    function _ensureCode(address user) private returns (bytes4 code) {
        code = codes[user];
        if (code != bytes4(0)) {
            return code;
        }
        // Four bytes can collide: try the next salt until the code is free.
        for (uint256 salt = 0; ; salt++) {
            code = bytes4(keccak256(abi.encodePacked(user, salt)));
            if (code != bytes4(0) && codeOwners[code] == address(0)) break;
        }
        codes[user] = code;
        codeOwners[code] = user;
        emit ReferralCodeCreated(user, code);
    }

    function _earn(address user, ReferralAction action, uint256 amount, address other, uint256 bookingId) private {
        if (amount == 0) {
            return;
        }
        readyEntries[user].push(ReferralEntry({
            action: action,
            points: amount,
            earnedAt: uint64(block.timestamp),
            other: other,
            bookingId: bookingId
        }));
        emit ReferralPointsEarned(user, action, amount, other, bookingId);
    }

    function _readyTotal(address user) private view returns (uint256 total) {
        ReferralEntry[] storage ready = readyEntries[user];
        for (uint256 i = 0; i < ready.length; i++) {
            total += ready[i].points;
        }
    }
}
