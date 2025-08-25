// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test, console} from "forge-std/Test.sol";
import {DecentralizedStableCoin} from "src/DecentralizedStableCoin.sol";

contract DecentralizedStableCoinTest is Test {
    DecentralizedStableCoin dsc;
    address USER;
    uint256 public constant AMOUNT = 1 ether;

    function setUp() public {
        dsc = new DecentralizedStableCoin(msg.sender);
        USER = dsc.owner();
    }

    function testOwner() public view {
        assertEq(dsc.owner(), USER, "Owner should be the deployer");
    }

    function testCantMintZeroBalance() public {
        vm.startPrank(USER);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__MustBeGreaterThanZero.selector);
        dsc.mint(USER, 0);
        vm.stopPrank();
    }

    function testCantMintToZeroAddress() public {
        vm.startPrank(USER);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__NoZeroAddressNeeded.selector);
        dsc.mint(address(0), AMOUNT);
        vm.stopPrank();
    }

    function testCantBurnZeroBalance() public {
        vm.startPrank(USER);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__MustBeGreaterThanZero.selector);
        dsc.burn(0);
        vm.stopPrank();
    }

    function testCantBurnMoreThanBalance() public {
        vm.startPrank(USER);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__burnTokenExceedsBalance.selector);
        dsc.burn(5 ether);
        vm.stopPrank();
    }
}
