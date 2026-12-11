// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Ready module, copied into every dApp by Rentality Studio. Do not edit: the Studio checks that this
// file is unchanged, and every dApp built with the module must keep reading its data the same way.

/// One funding round for one asset. An asset has at most one.
struct InvestmentRound {
    uint256 id;
    uint256 assetId;
    address creator;
    uint256 targetAmount;
    uint256 fundedAmount;
    uint256 incomePaid;
    bool open;
    uint64 createdAt;
}

/// A round as the site shows it, with what the asking wallet put in and can take out.
struct InvestmentView {
    uint256 investmentId;
    uint256 assetId;
    address creator;
    uint256 targetAmount;
    uint256 fundedAmount;
    uint256 incomePaid;
    bool open;
    uint256 investorCount;
    uint256 userInvested;
    uint256 userClaimable;
    uint256 userClaimed;
}
