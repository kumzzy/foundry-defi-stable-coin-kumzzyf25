// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";

contract MockFailedTransfer is ERC20Mock {
    constructor(address initialOwner) ERC20Mock() {}

    function transferFrom(address, address, uint256) public pure override returns (bool) {
        return false; // Always fail transfer
    }
}
