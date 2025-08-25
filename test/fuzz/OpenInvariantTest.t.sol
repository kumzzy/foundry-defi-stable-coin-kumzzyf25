// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

// import {Test, console} from "forge-std/Test.sol";
// import {StdInvariant} from "forge-std/StdInvariant.sol";
// import {DeployDSC} from "script/DeployDSC.s.sol";
// import {HelperConfig} from "script/HelperConfig.s.sol";
// import {DSCEngine} from "src/DSCEngine.sol";
// import {DecentralizedStableCoin} from "src/DecentralizedStableCoin.sol";
// import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

// contract OpenInvariantTest is Test{

//     DeployDSC deployer;
//     HelperConfig helperConfig;
//     DSCEngine dsce;
//     DecentralizedStableCoin dsc;
//     address USER = makeAddr("User");
//     address weth;
//     address wbtc;

//     function setUp() public {
//         deployer = new DeployDSC();
//         (dsce,dsc,helperConfig) = deployer.run();
//         (,, weth,wbtc, ) = helperConfig.activeNetworkConfig();
//         targetContract(address(dsce));
//     }

//     function Invariant_protocolMustHaveMoreValueThanTotalSupply() public view{

//         // get the total supply of the Decentralized Stable Coin
//         uint256 totalSupply = dsc.totalSupply();
//         // get the weth and wbtc balance in the dscEngine
//         uint256 wethDeposited = IERC20(weth).balanceOf(address(dsce));
//         uint256 wbtcDeposited = IERC20(wbtc).balanceOf(address(dsce));

//         // calculate the total value and check if its greater than total supply

//         uint256 wethValue = dsce.getValueInUSD(weth, wethDeposited);
//         uint256 wbtcValue = dsce.getValueInUSD(wbtc, wbtcDeposited);
//         uint256 totalValue =  wethValue + wbtcValue;

//         assert(totalValue >= totalSupply);
//     }

// }
