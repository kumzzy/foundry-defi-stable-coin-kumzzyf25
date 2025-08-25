// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Test, console} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeployDSC} from "script/DeployDSC.s.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import {DSCEngine} from "src/DSCEngine.sol";
import {DecentralizedStableCoin} from "src/DecentralizedStableCoin.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {HandlerTest} from "test/fuzz/Handler.t.sol";

contract InvariantTest is Test {
    DeployDSC deployer;
    HelperConfig helperConfig;
    DSCEngine dsce;
    DecentralizedStableCoin dsc;
    address USER = makeAddr("User");
    address weth;
    address wbtc;
    HandlerTest handler;

    function setUp() public {
        deployer = new DeployDSC();
        (dsce, dsc, helperConfig) = deployer.run();

        (,, weth, wbtc,) = helperConfig.activeNetworkConfig();
        handler = new HandlerTest(dsce, dsc);
        targetContract(address(handler));
    }

    function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
        // get the total supply of the Decentralized Stable Coin
        uint256 totalSupply = dsc.totalSupply();
        // get the weth and wbtc balance in the dscEngine
        uint256 wethDeposited = IERC20(weth).balanceOf(address(dsce));
        uint256 wbtcDeposited = IERC20(wbtc).balanceOf(address(dsce));

        // calculate the total value and check if its greater than total supply

        uint256 wethValue = dsce.getValueInUSD(weth, wethDeposited);
        uint256 wbtcValue = dsce.getValueInUSD(wbtc, wbtcDeposited);
        uint256 totalValue = wethValue + wbtcValue;

        console.log("wethValue:", wethValue);
        console.log("wbtcValue:", wbtcValue);
        console.log("totalValue:", totalValue);
        console.log("totalSupply:", totalSupply);

        assert(totalValue >= totalSupply);
    }

    function invariant_gettersMustNotRevert() public view {
        //  check that the getters do not revert
        dsce.getAccountCollateralValue(USER);
        dsce.getAccountInformation(USER);
        dsce.getAccountCollateralValue(USER);
        dsce.getAdditionalFeedPrecision();
        dsce.getCollateralBalanceOf(USER, weth);
        dsce.getCollateralBalanceOf(USER, wbtc);
        dsce.getPrecision();
        dsce.getHealthFactor(USER);
        dsce.getCollateralToken();
        dsce.getAdditionalFeedPrecision();
    }
}
