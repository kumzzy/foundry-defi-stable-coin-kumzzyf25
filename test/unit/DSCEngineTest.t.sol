// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test, console} from "forge-std/Test.sol";
import {DSCEngine} from "src/DSCEngine.sol";
import {DecentralizedStableCoin} from "src/DecentralizedStableCoin.sol";
import {HelperConfig} from "script/HelperConfig.s.sol";
import {DeployDSC} from "script/DeployDSC.s.sol";
import {ERC20Mock} from "test/mocks/ERC20Mock.sol";
import {MockFailedTransfer} from "test/mocks/MockFailedTransfer.sol";
import {MockV3Aggregator} from "test/mocks/MockV3Aggregator.sol";
import {MockFailedTransferFrom} from "test/mocks/MockFailedTransferFrom.sol";

contract DSCEngineTest is Test {
    uint256 public constant AMOUNT_COLLATERAL = 1 ether;
    uint256 public constant STARTING_USER_BALANCE = 1000 ether;
    uint256 public constant AMOUNT_TO_MINT = 1000e18;
    uint256 public constant AMOUNT_TO_BURN = 1000e18;
    uint256 public constant TOO_MUCH_TO_MINT = 4000 ether;
    uint256 public constant AMOUNT_MINTED = 1000 ether;
    uint256 public constant COLLATERAL_TOKEN = 20 ether;
    uint256 public constant MIN_HEALTH_FACTOR = 1e18;

    DSCEngine Dscengine;
    HelperConfig helperConfig;
    DecentralizedStableCoin Dsc;
    address weth;
    address wethUsdPriceFeed;
    address wbtcUsdPriceFeed;
    address USER = makeAddr("User");
    address LIQUIDATOR = makeAddr("Liquidator");
    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    ///////////////////////////////////
    // EVENTS
    ///////////////////////////////////

    event collateralDeposited(address indexed user, address indexed token, uint256 indexed amount);
    event collateralRedeemed(
        address indexed redeemedFrom, address indexed redeemedTo, address indexed token, uint256 amount
    );

    modifier depositedCollateral() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        Dscengine.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    modifier depositedCollateralAndMintedDsc() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        Dscengine.depositCollateralAndMintDSC(weth, AMOUNT_COLLATERAL, AMOUNT_TO_MINT);
        vm.stopPrank();
        _;
    }

    modifier liquidated() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        Dscengine.depositCollateralAndMintDSC(weth, AMOUNT_COLLATERAL, AMOUNT_MINTED);
        vm.stopPrank();

        ERC20Mock(weth).mint(LIQUIDATOR, COLLATERAL_TOKEN);
        vm.startPrank(LIQUIDATOR);
        ERC20Mock(weth).approve(address(Dscengine), COLLATERAL_TOKEN);
        Dscengine.depositCollateralAndMintDSC(weth, COLLATERAL_TOKEN, AMOUNT_MINTED);
        Dsc.approve(address(Dscengine), AMOUNT_MINTED);
        Dscengine.Liquidate(weth, USER, AMOUNT_MINTED);
        vm.stopPrank();
        _;
    }

    function setUp() public {
        DeployDSC deployer = new DeployDSC();
        (Dscengine, Dsc, helperConfig) = deployer.run();

        (wethUsdPriceFeed, wbtcUsdPriceFeed, weth,,) = helperConfig.activeNetworkConfig();
        ERC20Mock(weth).mint(USER, STARTING_USER_BALANCE);
    }

    /*///////////////////////////////
    // CONSTRUCTOR  TEST       
    /////////////////////*/
    //////////
    function testRevertsIfTokenAddressLengthAndPriceFeedAddressLengthDoNotMatch() public {
        tokenAddresses.push(weth);
        priceFeedAddresses.push(wethUsdPriceFeed);
        priceFeedAddresses.push(wbtcUsdPriceFeed); // Adding an extra price feed
        vm.expectRevert(DSCEngine.DSCEngine__tokenAddressesAndPriceFedAddessesNotTheSameLength.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(Dsc));
    }

    /*///////////////////////////////
    // PRICE TEST       
    /////////////////////*/
    //////////

    function testGetValueInUsd() public view {
        // let's assume the eth amount is 0.05eth  and the eth price is 3500e8
        uint256 ethAmount = 5e18;
        uint256 expectedValueInUsd = (2000e8 * 1e10) * ethAmount / 1e18;
        uint256 actualValueInUsd = Dscengine.getValueInUSD(weth, ethAmount);
        assertEq(actualValueInUsd, expectedValueInUsd);
    }

    function testGetTokenAmountFromUsd() public view {
        // let's assume the eth amount is USD AMOUNT is $200  and the eth price is 3500e8
        uint256 usdAmount = 200e18;
        uint256 expectedTokenAmount = (usdAmount * 1e18) / (2000e8 * 1e10);
        uint256 actualTokenAmount = Dscengine.getTokenAmountFromUsd(weth, usdAmount);
        assertEq(actualTokenAmount, expectedTokenAmount);
    }

    /*///////////////////////////////
    // DEPOSIT COLLATERAL TEST       
    /////////////////////*/
    //////

    function testRevertsIfCollateralIsZeroOrLess() public {
        vm.startPrank(USER);
        // Approve the DscEngine to spend the user's WETH
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        // Deposit 0 WETH as collateral
        // This should revert because we are trying to deposit 0 WETH
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        Dscengine.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRevertsWithUnauthorizedToken() public {
        ERC20Mock randomToken = new ERC20Mock("WETH", "WETH", msg.sender, 1000e8);
        randomToken.mint(USER, AMOUNT_COLLATERAL);
        vm.startPrank(USER);

        vm.expectRevert(DSCEngine.DSCEngine__NotAllowedToken.selector);
        Dscengine.depositCollateral(address(randomToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testDepositCollateralAndGetAccountInformation() public depositedCollateral {
        (uint256 totalDscMinted, uint256 collateralValueInUSD) = Dscengine.getAccountInformation(USER);

        uint256 expectedTotalDscMinted = 0;
        // convert from usd => eth
        uint256 expectedCollateralDeposited = Dscengine.getTokenAmountFromUsd(weth, collateralValueInUSD);
        assertEq(totalDscMinted, expectedTotalDscMinted);
        assertEq(expectedCollateralDeposited, AMOUNT_COLLATERAL);
    }

    function testDepositCollateralWithoutMintingDsc() public depositedCollateral {
        uint256 userBalance = Dscengine.getCollateralBalanceOf(USER, weth);
        assertEq(userBalance, AMOUNT_COLLATERAL);
    }

    function testEmitsEventsOnDepositedCollateral() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);

        vm.expectEmit(true, true, true, false, address(Dscengine));
        emit collateralDeposited(USER, weth, AMOUNT_COLLATERAL);

        Dscengine.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testRevertsIfTransferFails() public {
        MockFailedTransfer failToken = new MockFailedTransfer(msg.sender);
        tokenAddresses.push(address(failToken));
        priceFeedAddresses.push(address(wethUsdPriceFeed));

        DSCEngine mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(Dsc));
        failToken.mint(USER, AMOUNT_COLLATERAL);

        vm.startPrank(USER);
        ERC20Mock(address(failToken)).approve(address(mockDsce), AMOUNT_COLLATERAL);

        vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);
        mockDsce.depositCollateral(address(failToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    /*///////////////////////////////
    // MINTDSC TEST       
    /////////////////////*/
    //////

    function testcanMintDSCToken() public depositedCollateral {
        vm.startPrank(USER);
        uint256 amountDscToMint = AMOUNT_TO_MINT;

        Dscengine.mintDSC(amountDscToMint);
        uint256 dscBalance = Dsc.balanceOf(USER);
        console.log("DSC Balance after mint: ", dscBalance);

        assertEq(dscBalance, amountDscToMint);
        vm.stopPrank();
    }

    function testRevertsIfMintIsZeroOrLess() public depositedCollateral {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        Dscengine.mintDSC(0);
        vm.stopPrank();
    }

    function testRevertsIfdepositAndMintTransferFails() public {
        MockFailedTransferFrom failTransfer = new MockFailedTransferFrom(msg.sender);
        tokenAddresses.push(address(failTransfer));
        priceFeedAddresses.push(address(wethUsdPriceFeed));

        DSCEngine mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(Dsc));
        failTransfer.mint(USER, AMOUNT_COLLATERAL);

        vm.startPrank(USER);
        ERC20Mock(address(failTransfer)).approve(address(mockDsce), AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);
        mockDsce.depositCollateralAndMintDSC(address(failTransfer), AMOUNT_COLLATERAL, AMOUNT_TO_MINT);

        vm.stopPrank();
    }

    // function testRevertsIfMintBreaksHealthFactor() public depositedCollateral{
    //     vm.startPrank(USER);
    //     vm.expectRevert
    //     (abi.encodeWithSelector(
    //             DSCEngine.DSCEngine__HealthFactorBroken.selector
    //     ));
    //     Dscengine.mintDSC(AMOUNT_COLLATERAL + 1);
    //     console.log("Health factor after mint: ", Dscengine.getHealthFactor(USER));
    //     vm.stopPrank();
    // }

    /*///////////////////////////////
    // BURNDSC TEST       
    /////////////////////*/
    //////

    function testRevertsIfUserTryToBurnZeroDsc() public depositedCollateralAndMintedDsc {
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        Dscengine.burnDSC(0);
        vm.stopPrank();
    }

    function testCanBurnDsc() public depositedCollateralAndMintedDsc {
        vm.startPrank(USER);
        Dsc.approve(address(Dscengine), AMOUNT_TO_MINT);

        Dscengine.burnDSC(AMOUNT_TO_MINT);
        uint256 dscBalance = Dsc.balanceOf(USER);
        console.log("DSC Balance after burn: ", dscBalance);
        assertEq(dscBalance, 0);
        vm.stopPrank();
    }

    /*///////////////////////////////
    // REDEEMCOLLATERAL TEST       
    /////////////////////*/
    //////

    function testRevertsIfRedeemZeroCollateral() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        Dscengine.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        Dscengine.redeemCollateral(weth, 0);
        vm.stopPrank();
    }

    function testCanRedeemCollateral() public depositedCollateral {
        vm.startPrank(USER);
        Dscengine.redeemCollateral(weth, AMOUNT_COLLATERAL);
        uint256 userBalance = Dscengine.getCollateralBalanceOf(USER, weth);
        assertEq(userBalance, 0);
    }

    function testRedeemAllCollateralWhileMintedDSCBreaksHealthFactor() public depositedCollateralAndMintedDsc {
        vm.startPrank(USER);
        vm.expectRevert(abi.encodePacked(DSCEngine.DSCEngine__HealthFactorBroken.selector));
        Dscengine.redeemCollateral(weth, AMOUNT_COLLATERAL);
    }

    function testEmitsEventsOnRedeemedCollateral() public depositedCollateral {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);

        vm.expectEmit(true, true, true, true, address(Dscengine));
        emit collateralRedeemed(USER, USER, weth, AMOUNT_COLLATERAL);

        Dscengine.redeemCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }
    // function testRevertsIfRedeemTransferFails() public  {
    //     MockFailedTransfer failedTransfer = new MockFailedTransfer(msg.sender);
    //     tokenAddresses.push(address(failedTransfer));
    //     priceFeedAddresses.push(wethUsdPriceFeed);

    //     DSCEngine mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(failedTransfer));
    //     failedTransfer.mint(USER, AMOUNT_COLLATERAL);

    //     vm.startPrank(USER);
    //     ERC20Mock(address(failedTransfer)).approve(address(mockDsce), AMOUNT_COLLATERAL);
    //     mockDsce.depositCollateral(address(failedTransfer), AMOUNT_COLLATERAL);
    //     mockDsce.redeemCollateral(address(failedTransfer), AMOUNT_COLLATERAL);
    //     vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);

    //     vm.stopPrank();
    // }

    /*///////////////////////////////
    // REDEEMCOLLATERALFOR DSC TEST       
    /////////////////////*/
    //////

    function testCanRedeemCollateralAndBurnDSC() public depositedCollateralAndMintedDsc {
        vm.startPrank(USER);
        console.log("balance before redeem: ", Dsc.balanceOf(USER));
        Dsc.approve(address(Dscengine), AMOUNT_TO_MINT);
        Dscengine.redeemCollateralForDSC(weth, AMOUNT_COLLATERAL, AMOUNT_TO_BURN);
        console.log("balance after redeem: ", Dsc.balanceOf(USER));
        vm.stopPrank();
    }

    function testRevertsIfRedeemZeroCollateralForDSC() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        Dscengine.depositCollateralAndMintDSC(weth, AMOUNT_COLLATERAL, AMOUNT_TO_MINT);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        Dscengine.redeemCollateralForDSC(weth, 0, 0);
        vm.stopPrank();
    }

    /*///////////////////////////////
    // LIQUIDATION TEST       
    /////////////////////*/
    //////

    // function testCantLiquidateUserWithGoodHealthFactor() public depositedCollateralAndMintedDsc {
    //     vm.startPrank(USER);
    //     vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOk.selector);
    //     Dsc.approve(address(Dscengine), AMOUNT_TO_MINT);
    //     Dscengine.Liquidate(weth, USER, AMOUNT_TO_MINT);
    //     vm.stopPrank();
    // }

    function testLiquidatorTakesOnUsersDebt() public liquidated {
        (uint256 liquidatorDscMinted,) = Dscengine.getAccountInformation(LIQUIDATOR);
        assertEq(liquidatorDscMinted, AMOUNT_MINTED);
    }

    function testUserHasNoMoreDebt() public liquidated {
        (uint256 userDscMinted,) = Dscengine.getAccountInformation(USER);
        assertEq(userDscMinted, 0);
    }

    function testLiquidationWorksCorrectly() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        Dscengine.depositCollateral(weth, AMOUNT_COLLATERAL);
        uint256 collateralValueInUsd = Dscengine.getValueInUSD(weth, AMOUNT_COLLATERAL);
        uint256 maxSafeMint = (collateralValueInUsd * 50) / 100; // 50% threshold
        Dscengine.mintDSC(maxSafeMint);
        vm.stopPrank();

        uint256 healthFactorBefore = Dscengine.getHealthFactor(USER); // Crash ETH price to make user liquidatable
        console.log("Health factor before price crash:", healthFactorBefore);

        MockV3Aggregator(wethUsdPriceFeed).updateAnswer(1500e8); // ETH drops from $2000 to $1500

        uint256 healthFactorAfterCrash = Dscengine.getHealthFactor(USER);
        console.log("Health factor after price crash:", healthFactorAfterCrash);
        assertLt(healthFactorAfterCrash, MIN_HEALTH_FACTOR); // Should be liquidatable now

        ERC20Mock(weth).mint(LIQUIDATOR, COLLATERAL_TOKEN);
        vm.startPrank(LIQUIDATOR);
        ERC20Mock(weth).approve(address(Dscengine), COLLATERAL_TOKEN);
        Dscengine.depositCollateralAndMintDSC(weth, COLLATERAL_TOKEN, maxSafeMint);
        Dsc.approve(address(Dscengine), maxSafeMint);
        Dscengine.Liquidate(weth, USER, maxSafeMint);
        vm.stopPrank();

        //  Verify liquidation worked
        (uint256 userDscMinted,) = Dscengine.getAccountInformation(USER);
        assertEq(userDscMinted, 0); // User's debt should be cleared
    }

    function testMustImproveHealthFactorOnLiquidation() public {
        //  USER deposits collateral & mints maximum safe DSC
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        Dscengine.depositCollateral(weth, AMOUNT_COLLATERAL);

        uint256 collateralValueInUsd = Dscengine.getValueInUSD(weth, AMOUNT_COLLATERAL);
        uint256 maxSafeMint = (collateralValueInUsd * 50) / 100; // 50% of collateral value
        Dscengine.mintDSC(maxSafeMint);
        vm.stopPrank();

        uint256 healthFactorBefore = Dscengine.getHealthFactor(USER);
        console.log("HF before price crash:", healthFactorBefore);

        MockV3Aggregator(wethUsdPriceFeed).updateAnswer(1500e8); // ETH price drops 75%

        uint256 healthFactorAfterCrash = Dscengine.getHealthFactor(USER);
        console.log("HF after price crash:", healthFactorAfterCrash);
        assertLt(healthFactorAfterCrash, MIN_HEALTH_FACTOR); // Should be liquidatable

        ERC20Mock(weth).mint(LIQUIDATOR, COLLATERAL_TOKEN); // Give liquidator some WETH
        vm.startPrank(LIQUIDATOR);
        ERC20Mock(weth).approve(address(Dscengine), COLLATERAL_TOKEN);
        Dscengine.depositCollateralAndMintDSC(weth, COLLATERAL_TOKEN, maxSafeMint);

        Dsc.approve(address(Dscengine), maxSafeMint);
        Dscengine.Liquidate(weth, USER, maxSafeMint);
        vm.stopPrank();

        // Check HF after liquidation (should be max since debt is cleared)
        uint256 healthFactorAfter = Dscengine.getHealthFactor(USER);
        console.log("HF after liquidation:", healthFactorAfter);

        assertGt(healthFactorAfter, healthFactorAfterCrash);
    }

    function testrevertIfLiquidationDoesNotImproveHealthFactor() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(Dscengine), AMOUNT_COLLATERAL);
        uint256 collateralValueInUsd = Dscengine.getValueInUSD(weth, AMOUNT_COLLATERAL);
        uint256 maxSafeMint = (collateralValueInUsd * 50) / 100;
        Dscengine.depositCollateralAndMintDSC(weth, AMOUNT_COLLATERAL, maxSafeMint);
        vm.stopPrank();

        uint256 healthFactorBefore = Dscengine.getHealthFactor(USER);
        console.log("HF before price crash:", healthFactorBefore);

        MockV3Aggregator(wethUsdPriceFeed).updateAnswer(1500e8);

        uint256 healthFactorAfter = Dscengine.getHealthFactor(USER);
        console.log("HF after price crash:", healthFactorAfter);
        assertLt(healthFactorAfter, MIN_HEALTH_FACTOR);

        ERC20Mock(weth).mint(LIQUIDATOR, COLLATERAL_TOKEN);
        vm.startPrank(LIQUIDATOR);
        ERC20Mock(weth).approve(address(Dscengine), maxSafeMint);
        Dscengine.depositCollateralAndMintDSC(weth, COLLATERAL_TOKEN, maxSafeMint);
        console.log("Health factor before liquidation:", healthFactorAfter);

        Dsc.approve(address(Dscengine), maxSafeMint);
        uint256 repayAmount = 1e18;
        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorBroken.selector);

        Dscengine.Liquidate(weth, USER, repayAmount);

        vm.stopPrank();
    }

    /*///////////////////////////////
    // GETTERS FUNCTION  TEST       
    /////////////////////*/
    //////

    function testGetHealthFactor() public depositedCollateralAndMintedDsc {
        uint256 healthFactor = Dscengine.getHealthFactor(USER);
        assert(healthFactor >= 1e18);
    }

    function testGetMinHealthFactor() public view {
        uint256 minHealthFactor = Dscengine.getMinHealthFactor();
        assertEq(minHealthFactor, MIN_HEALTH_FACTOR);
    }

    function testGetCollateralBalanceOfUser() public depositedCollateral {
        uint256 expectedBalance = AMOUNT_COLLATERAL;
        uint256 actualBalance = Dscengine.getCollateralBalanceOf(USER, weth);
        assertEq(actualBalance, expectedBalance);
    }

    function testGetAccountInformation() public depositedCollateralAndMintedDsc {
        (uint256 totalDscMinted, uint256 collateralValueInUSD) = Dscengine.getAccountInformation(USER);
        uint256 expectedTotalDscMinted = AMOUNT_TO_MINT;
        uint256 expectedCollateralValueInUSD = Dscengine.getValueInUSD(weth, AMOUNT_COLLATERAL);
        assertEq(totalDscMinted, expectedTotalDscMinted);
        assertEq(collateralValueInUSD, expectedCollateralValueInUSD);
    }
}
