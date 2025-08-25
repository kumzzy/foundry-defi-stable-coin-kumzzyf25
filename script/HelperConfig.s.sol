// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Script, console} from "forge-std/Script.sol";
import {DSCEngine} from "src/DSCEngine.sol";
import {DecentralizedStableCoin} from "src/DecentralizedStableCoin.sol";
import {MockV3Aggregator} from "test/mocks/MockV3Aggregator.sol";
import {ERC20Mock} from "test/mocks/ERC20Mock.sol";

contract HelperConfig is Script {
    // Constants for Sepolia ETH and Local Network Configurations
    uint256 public constant SEPOLIA_ETH_CHAIN_ID = 11155111;
    uint256 public constant LOCAL_CHAIN_ID = 31337;
    uint8 public constant DECIMALS = 8;
    int256 public constant ETH_INITIAL_PRICE = 2000e8;
    int256 public constant BTC_INITIAL_PRICE = 2000e8;
    uint256 public constant DEFAULT_ANVIL_KEY = 0x7c852118294e51e653712a81e05800f419141751be58f605c371e15141b007a6;

    struct NetworkConfig {
        address wethUsdPriceFeed;
        address wbtcUsdPriceFeed;
        address weth;
        address wbtc;
        address account;
    }

    NetworkConfig public activeNetworkConfig;

    constructor() {
        if (block.chainid == SEPOLIA_ETH_CHAIN_ID) {
            activeNetworkConfig = getSepoliaEthConfig();
        } else {
            activeNetworkConfig = getOrCreateLocalNetworkConfig();
        }
    }

    function getSepoliaEthConfig() public pure returns (NetworkConfig memory) {
        return NetworkConfig({
            wethUsdPriceFeed: 0x694AA1769357215DE4FAC081bf1f309aDC325306, // ETH / USD
            wbtcUsdPriceFeed: 0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43,
            weth: 0xdd13E55209Fd76AfE204dBda4007C227904f0a81,
            wbtc: 0x8f3Cf7ad23Cd3CaDbD9735AFf958023239c6A063,
            account: 0xbBe71Da71a0FD8366f457bf137D738FeF88ad922
        });
    }

    function getOrCreateLocalNetworkConfig() public returns (NetworkConfig memory) {
        if (activeNetworkConfig.wethUsdPriceFeed != address(0)) {
            return activeNetworkConfig;
        }

        vm.startBroadcast();
        MockV3Aggregator mockEthPriceFeed = new MockV3Aggregator(DECIMALS, ETH_INITIAL_PRICE);
        ERC20Mock wethMock = new ERC20Mock("WETH", "WETH", msg.sender, 1000e8);

        MockV3Aggregator mockBtcPriceFeed = new MockV3Aggregator(DECIMALS, BTC_INITIAL_PRICE);
        ERC20Mock wbtcMock = new ERC20Mock("WBTC", "WBTC", msg.sender, 1000e8);
        vm.stopBroadcast();

        return NetworkConfig({
            wethUsdPriceFeed: address(mockEthPriceFeed), // ETH / USD
            wbtcUsdPriceFeed: address(mockBtcPriceFeed),
            weth: address(wethMock),
            wbtc: address(wbtcMock),
            account: 0x1804c8AB1F12E6bbf3894d4083f33e07309d1f38
        });
    }
}
