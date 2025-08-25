// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Test, console} from "forge-std/Test.sol";
import {DSCEngine} from "src/DSCEngine.sol";
import {DecentralizedStableCoin} from "src/DecentralizedStableCoin.sol";
import {ERC20Mock} from "test/mocks/ERC20Mock.sol";

contract HandlerTest is Test {
    uint256 public MAX_DEPOSITED_SIZE = type(uint96).max;
    DSCEngine dsce;
    DecentralizedStableCoin dsc;
    ERC20Mock public weth;
    ERC20Mock public wbtc;
    uint256 public timeMintIsCalled;
    address[] public userWithCollateralDeposited;

    constructor(DSCEngine _dsce, DecentralizedStableCoin _dsc) {
        dsce = _dsce;
        dsc = _dsc;
        address[] memory collateralTokens = dsce.getCollateralToken();
        weth = ERC20Mock(collateralTokens[0]);
        wbtc = ERC20Mock(collateralTokens[1]);
    }

    function depositCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);
        amountCollateral = bound(amountCollateral, 1, MAX_DEPOSITED_SIZE);

        vm.startPrank(msg.sender);
        collateral.mint(msg.sender, amountCollateral);
        collateral.approve(address(dsce), amountCollateral);
        dsce.depositCollateral(address(collateral), amountCollateral);
        userWithCollateralDeposited.push(msg.sender);
        vm.stopPrank();
    }

    function mintDSC(uint256 amount, uint256 addressSeed) public {
        if (userWithCollateralDeposited.length == 0) {
            return;
        }
        address sender = userWithCollateralDeposited[addressSeed % userWithCollateralDeposited.length];
        (uint256 totalDscMinted, uint256 collateralValueInUSD) = dsce.getAccountInformation(sender);
        uint256 maxCollateralValue = (collateralValueInUSD / 2);
        if (maxCollateralValue <= totalDscMinted) {
            return;
        }

        uint256 maxDscToMint = (maxCollateralValue - totalDscMinted);
        amount = bound(amount, 0, maxDscToMint);
        if (amount == 0) {
            return;
        }
        vm.startPrank(sender);
        dsce.mintDSC(amount);
        timeMintIsCalled++;
        vm.stopPrank();
    }

    function burnDSC(uint256 amountToBurn) public {
        (uint256 totalDscMinted,) = dsce.getAccountInformation(msg.sender);
        if (totalDscMinted == 0) {
            return;
        }

        amountToBurn = bound(amountToBurn, 0, totalDscMinted);
        if (amountToBurn == 0) {
            return;
        }

        vm.startPrank(msg.sender);
        dsc.approve(address(dsce), amountToBurn);
        if (dsc.allowance(msg.sender, address(dsce)) < amountToBurn) {
            revert("Not enough allowance to burn DSC");
        }
        dsce.burnDSC(amountToBurn);
        vm.stopPrank();
    }

    function redeemCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);

        uint256 maxCollateralToRedeem = dsce.getCollateralBalanceOf(msg.sender, address(collateral));
        amountCollateral = bound(amountCollateral, 0, maxCollateralToRedeem);
        if (amountCollateral == 0) {
            return;
        }

        vm.startPrank(msg.sender);
        try dsce.redeemCollateral(address(collateral), amountCollateral) {
            // Redemption successful
        } catch {
            // Redemption failed due to health factor or other reasons
            // This is expected behavior, so we just continue
        }
        vm.stopPrank();
    }

    function liquidate(uint256 collateralSeed, address user, uint256 debtToCover) public {
        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);

        // Get user's health factor
        uint256 userHealthFactor = dsce.getHealthFactor(user);
        uint256 minHealthFactor = dsce.getMinHealthFactor();

        // Only liquidate if user is actually undercollateralized
        if (userHealthFactor > minHealthFactor) {
            return;
        }

        // Check if user has any debt to liquidate
        (uint256 totalDscMinted,) = dsce.getAccountInformation(user);
        if (totalDscMinted == 0) {
            return; // No debt to liquidate
        }

        // Check if user has any collateral of this type
        uint256 userCollateralBalance = dsce.getCollateralBalanceOf(user, address(collateral));
        if (userCollateralBalance == 0) {
            return; // No collateral to seize
        }

        // Bound debtToCover to reasonable amount (max is user's total debt)
        debtToCover = bound(debtToCover, 1, totalDscMinted);

        // Make sure liquidator (msg.sender) has enough DSC to burn
        uint256 liquidatorDscBalance = dsc.balanceOf(msg.sender);
        if (liquidatorDscBalance < debtToCover) {
            // Mint some DSC to the liquidator for testing purposes
            vm.startPrank(msg.sender);
            // First ensure liquidator has some collateral
            collateral.mint(msg.sender, debtToCover * 3); // 3x coverage for safety
            collateral.approve(address(dsce), debtToCover * 3);
            dsce.depositCollateral(address(collateral), debtToCover * 3);
            dsce.mintDSC(debtToCover);
            vm.stopPrank();
        }

        // Approve DSC for liquidation
        vm.startPrank(msg.sender);
        dsc.approve(address(dsce), debtToCover);

        // Attempt liquidation with try-catch to handle any remaining edge cases
        try dsce.Liquidate(address(collateral), user, debtToCover) {
            // Liquidation successful
        } catch {}
        vm.stopPrank();
    }

    function _getCollateralFromSeed(uint256 collateralSeed) private view returns (ERC20Mock) {
        if (collateralSeed % 2 == 0) {
            return weth;
        } else {
            return wbtc;
        }
    }
}
