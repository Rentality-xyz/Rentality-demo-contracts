// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../models/base/asset/IAsset.sol";

/// Test stand-in for a dApp's asset contract, used only by test/InvestmentModule.test.js. Copied by
/// Rentality Studio with the ready Investments module; never deployed.
contract InvestmentAssetMock is IAsset {
    mapping(uint256 => address) private owners;

    function setOwner(uint256 id, address owner) external {
        owners[id] = owner;
    }

    function getAsset(uint256 id) external view returns (Asset memory asset) {
        asset.id = id;
        asset.owner = owners[id];
    }

    function exists(uint256 id) external view returns (bool) {
        return owners[id] != address(0);
    }

    function getOwner(uint256 id) external view returns (address) {
        require(owners[id] != address(0), "no such asset");
        return owners[id];
    }
}
