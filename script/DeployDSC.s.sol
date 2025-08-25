// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Script} from "forge-std/Script.sol";
import {DSCEngine} from "src/DSCEngine.sol";
import {DecentralizedStableCoin} from "src/DecentralizedStableCoin.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";

contract DeployDSC is Script {
    DSCEngine DscEngine;
    DecentralizedStableCoin Dsc;
    HelperConfig helperConfig;
    address[] tokenAddresses;
    address[] priceFeedAddresses;

    function run() external returns (DSCEngine, DecentralizedStableCoin, HelperConfig) {
        helperConfig = new HelperConfig();
        (address wethUsdPriceFeed, address wbtcUsdPriceFeed, address weth, address wbtc, address account) =
            helperConfig.activeNetworkConfig();

        tokenAddresses = [weth, wbtc];
        priceFeedAddresses = [wethUsdPriceFeed, wbtcUsdPriceFeed];

        vm.startBroadcast(account);
        Dsc = new DecentralizedStableCoin(msg.sender);
        DscEngine = new DSCEngine(tokenAddresses, priceFeedAddresses, address(Dsc));

        Dsc.transferOwnership(address(DscEngine));

        vm.stopBroadcast();
        return (DscEngine, Dsc, helperConfig);
    }
}
