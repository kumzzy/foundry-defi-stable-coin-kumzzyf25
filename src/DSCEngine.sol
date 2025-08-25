// SPDX-License-Identifier: MIT

// Layout of Contract:
// version
// imports
// interfaces, libraries, contracts
// errors
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// view & pure functions
pragma solidity ^0.8.18;

/*
    * @title Decentralized Stable Coin Engine (DSCEngine)
    * @author Adeyemi kuwam
    * @notice This contract implements the core logic for the Decentralized Stable Coin system.
    * The system is designed to be minimal as possible, and have the token maintain a 1 tokrn = $1 peg
    * This stableCoin have the properties 
    * collateral: exogenous (BTC, ETH, etc.)
    * Stablity mechanism: algorithmic
    * Relative Stability : pegged to USD

    * It is similar to DAI if DAI has no governance, no fees, and was only backed by WETH and WBTC.
    * 
    * @notice This contract implements the core logic for the Decentralized Stable Coin system.It handles all the logic for minting and redeeming DSC, as well as depositing and withdrawing collateral
    * @notice This contract is loosely based on the MakerDAO system, but with a focus on simplicity and minimalism.

    */

import {DecentralizedStableCoin} from "./DecentralizedStableCoin.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {OracleLib} from "src/Libraries/OracleLib.sol";

contract DSCEngine is ReentrancyGuard {
    /*//////////////////////////
    // ERRORS       
    ///////////////////////////*/
    error DSCEngine__NeedsMoreThanZero();
    error DSCEngine__tokenAddressesAndPriceFedAddessesNotTheSameLength();
    error DSCEngine__NotAllowedToken();
    error DSCEngine__TransferFailed();
    error DSCEngine__HealthFactorBroken();
    error DSCEngine__MintFailed();
    error DSCEngine__BurnFailed();
    error DSCEngine__HealthFactorOk();
    error DSCEngine__tokenAddressCannotBeZero();
    error DSCEngine__NotEnoughCollateral();
    error DSCEngine__ReentrancyNotAllowed();
    error DSCEngine__HealthFactorNotImproved();
    error DSCEngine__DebtToCoverExceedsUserDebt();

    /*//////////////////////////
    // TYPEs     
    ///////////////////////////*/

    using OracleLib for AggregatorV3Interface;

    /*//////////////////////////
    // CONSTANT VARIABLES     
    ///////////////////////////*/
    uint256 private constant ADDITIONAL_FEED_PRECISION = 1e10;
    uint256 private constant PRECISION = 1e18;
    uint256 private constant HEALTH_FACTOR_LIQUIDATION_THRESHOLD = 50;
    uint256 private constant LIQUIDATION_PRECISION = 100;
    uint256 private constant MIN_HEALTH_FACTOR = 1e18;
    uint256 private constant LIQUIDATION_THRESHOLD = 10;
    uint256 public constant TIME_OUT = 3 hours;

    /*//////////////////////////
    // STATE MAPPINGS & VARIABLES     
    ///////////////////////////*/

    DecentralizedStableCoin private immutable i_DSC;
    mapping(address token => address priceFeed) private s_priceFeeds;
    mapping(address user => mapping(address token => uint256 amount)) private s_collateralDeposited;
    mapping(address user => uint256 DSCToMint) private s_DSCMinted;

    address[] private s_collateralToken;

    /*//////////////////////////
    // EVENTS       
    ///////////////////////////*/

    event collateralDeposited(address indexed user, address indexed token, uint256 indexed amount);
    event collateralRedeemed(
        address indexed redeemedFrom, address indexed redeemedTo, address indexed token, uint256 amount
    );

    /*//////////////////////////
    // CONSTRUCTOR       
    ///////////////////////////*/

    constructor(address[] memory tokenAddresses, address[] memory priceFeedAddresses, address dscAddresses) {
        if (tokenAddresses.length != priceFeedAddresses.length) {
            revert DSCEngine__tokenAddressesAndPriceFedAddessesNotTheSameLength();
        }
        for (uint256 i = 0; i < tokenAddresses.length; i++) {
            s_priceFeeds[tokenAddresses[i]] = priceFeedAddresses[i];
            s_collateralToken.push(tokenAddresses[i]);
        }
        i_DSC = DecentralizedStableCoin(dscAddresses);
    }

    /*//////////////////////////
    // MODIFIERS       
    ///////////////////////////*/
    modifier moreThanZero(uint256 amount) {
        if (amount <= 0) {
            revert DSCEngine__NeedsMoreThanZero();
        }
        _;
    }

    modifier isAllowedToken(address token) {
        if (s_priceFeeds[token] == address(0)) {
            revert DSCEngine__NotAllowedToken();
        }
        _;
    }

    /*//////////////////////////
    // external functions       
    ///////////////////////////*/

    /**
     * @notice This function allows user to deposit collateral and mint DSC at the same time
     * @param tokenCollateralAddress The address of the collateral token to deposit
     * @param amountCollateral The amount of collateral to deposit
     * @param amountDscToMint The amount of Dsc token to mint
     */
    function depositCollateralAndMintDSC(
        address tokenCollateralAddress,
        uint256 amountCollateral,
        uint256 amountDscToMint
    ) external moreThanZero(amountCollateral) {
        depositCollateral(tokenCollateralAddress, amountCollateral);
        mintDSC(amountDscToMint);
    }

    function depositCollateral(address tokenCollateralAddress, uint256 amountCollateral)
        public
        moreThanZero(amountCollateral)
        isAllowedToken(tokenCollateralAddress)
        nonReentrant
    {
        s_collateralDeposited[msg.sender][tokenCollateralAddress] += amountCollateral;
        // Transfer the collateral from the user to the contract
        emit collateralDeposited(msg.sender, tokenCollateralAddress, amountCollateral);

        (bool success) = IERC20(tokenCollateralAddress).transferFrom(msg.sender, address(this), amountCollateral);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
    }

    function mintDSC(uint256 amountDscToMint) public moreThanZero(amountDscToMint) nonReentrant {
        s_DSCMinted[msg.sender] += amountDscToMint;

        _revertIfHealthFactorIsBroken(msg.sender);

        bool minted = i_DSC.mint(msg.sender, amountDscToMint);
        if (minted != true) {
            revert DSCEngine__MintFailed();
        }
    }

    /**
     * @notice This function allows user to redeem their collateral for DSC
     * @param tokenCollateralAddress The address of the collateral token to redeem
     * @param amountCollateral The amount of collateral to redeem
     * @param amountDscToBurn The amount of Dsc token to burn
     */
    function redeemCollateralForDSC(address tokenCollateralAddress, uint256 amountCollateral, uint256 amountDscToBurn)
        external
        moreThanZero(amountCollateral)
    {
        burnDSC(amountDscToBurn);
        redeemCollateral(tokenCollateralAddress, amountCollateral);
    }

    // CEI
    // lets say we want to redeem  our collateral is worth 150 usd so we need to make sure our health factor is not broken. we need to make sure our transaction revert if we try to redeem more than we have in collateral

    function redeemCollateral(address tokenCollateralAddress, uint256 amountCollateral)
        public
        moreThanZero(amountCollateral)
        nonReentrant
    {
        _redeemCollateral(tokenCollateralAddress, amountCollateral, msg.sender, msg.sender);

        _revertIfHealthFactorIsBroken(msg.sender);
    }

    function burnDSC(uint256 amount) public moreThanZero(amount) {
        _burnDSC(amount, msg.sender, msg.sender);

        _revertIfHealthFactorIsBroken(msg.sender); // this is redundant but good for safety
    }

    // lets say $100 ETH backing $50
    // if someone is almost undercollaterized we'll pay you to liquidate them

    // lets say our  $75 backing $50 DSC and this is less than our health factor
    // we'll let liquidator take $75 backings and burns off the debtToCover

    // lets do some natspec
    /*
     * @param collateralAddress: The ERC20 token address of the collateral you're using to make the protocol solvent again.
     * This is collateral that you're going to take from the user who is insolvent.
     * In return, you have to burn your DSC to pay off their debt, but you don't pay off your own.
     * @param user: The user who is insolvent. They have to have a _healthFactor below MIN_HEALTH_FACTOR
     * @param debtToCover: The amount of DSC you want to burn to cover the user's debt.
     *
     * @notice: You can partially liquidate a user.
     * @notice: You will get a 10% LIQUIDATION_BONUS for taking the users funds.
    * @notice: This function working assumes that the protocol will be roughly 150% overcollateralized in order for this
    to work.
    * @notice: A known bug would be if the protocol was only 100% collateralized, we wouldn't be able to liquidate
    anyone.
     * For example, if the price of the collateral plummeted before anyone could be liquidated.
     */

    //  CEI
    function Liquidate(address collateralAddress, address user, uint256 debtToCover)
        external
        moreThanZero(debtToCover)
        isAllowedToken(collateralAddress)
        nonReentrant
    {
        // Check if the user is insolvent
        uint256 startingUserHealthFactor = _healthFactor(user);
        if (startingUserHealthFactor > MIN_HEALTH_FACTOR) {
            revert DSCEngine__HealthFactorOk();
        }

        uint256 tokenAmountFromDebtCovered = getTokenAmountFromUsd(collateralAddress, debtToCover);
        // And give them a 10% bonus
        // So we are giving the liquidator $110 of WETH for 100 DSC
        // We should implement a feature to liquidate in the event the protocol is insolvent
        // And sweep extra amounts into a treasury
        uint256 bonusCollateral = (tokenAmountFromDebtCovered * LIQUIDATION_THRESHOLD) / LIQUIDATION_PRECISION;
        uint256 totalCollateralToRedeem = tokenAmountFromDebtCovered + bonusCollateral;
        // Burn DSC equal to debtToCover
        // Figure out how much collateral to recover based on how much burnt

        _redeemCollateral(collateralAddress, totalCollateralToRedeem, user, msg.sender);
        _burnDSC(debtToCover, user, msg.sender);

        uint256 endingUserHealthFactor = _healthFactor(user);
        if (endingUserHealthFactor <= startingUserHealthFactor) {
            revert DSCEngine__HealthFactorNotImproved();
        }

        _revertIfHealthFactorIsBroken(user);
    }

    function getHealthFactor(address user) external view returns (uint256) {
        return _healthFactor(user);
    }

    /*///////////////////////////////
    // INTERNAL & PRIVATE FUNCTIONS       
    /////////////////////*/
    //////////

    function _burnDSC(uint256 amountDscToBurn, address onBehalfOf, address dscFrom) private {
        s_DSCMinted[onBehalfOf] -= amountDscToBurn;

        (bool success) = i_DSC.transferFrom(dscFrom, address(this), amountDscToBurn);
        if (!success) {
            revert DSCEngine__BurnFailed();
        }
        i_DSC.burn(amountDscToBurn);
    }

    function _redeemCollateral(address tokenCollateralAddress, uint256 amountCollateral, address from, address to)
        private
    {
        s_collateralDeposited[from][tokenCollateralAddress] -= amountCollateral;
        // Transfer the collateral from the contract to the user
        emit collateralRedeemed(from, to, tokenCollateralAddress, amountCollateral);

        bool success = IERC20(tokenCollateralAddress).transfer(to, amountCollateral);
        if (!success) {
            revert DSCEngine__TransferFailed();
        }
    }

    function _getAccountInformation(address user)
        private
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUSD)
    {
        totalDscMinted = s_DSCMinted[user];
        collateralValueInUSD = getAccountCollateralValue(user);
    }

    function _revertIfHealthFactorIsBroken(address user) internal view {
        // Implement the logic to check if the health factor is broken(i.e do they have enough collateral to back the DSC they minted)
        // If it dont, revert the transaction
        // This is a placeholder function and should be implemented with actual logic

        uint256 userHealthFactor = _healthFactor(user);
        if (userHealthFactor < MIN_HEALTH_FACTOR) {
            revert DSCEngine__HealthFactorBroken();
        }
    }

    /*
    * return how close a user is to liquidation
    * If a user goes below 1, they should get liquidated
    */

    function _healthFactor(address user) private view returns (uint256) {
        // total Dsc Minted
        // total Collateral Value
        (uint256 totalDscMinted, uint256 collateralValueInUSD) = _getAccountInformation(user);
        // return collateralValueInUSD / totalDscMinted;
        return _calculateHealthFactor(totalDscMinted, collateralValueInUSD);
    }

    function _calculateHealthFactor(uint256 totalDscMinted, uint256 collateralValueInUSD)
        internal
        pure
        returns (uint256)
    {
        if (totalDscMinted == 0) {
            return type(uint256).max; // If no DSC is minted, health factor is max
        }

        uint256 collateralAdjustedForThreshold =
            (collateralValueInUSD * HEALTH_FACTOR_LIQUIDATION_THRESHOLD) / LIQUIDATION_PRECISION;
        return (collateralAdjustedForThreshold * PRECISION) / totalDscMinted;
    }

    /*///////////////////////////////
    // EXTERNAL & PUBLIC FUNCTIONS       
    ///////////////////////////*/
    ///

    function calculateHealthFactor(uint256 totalDscMinted, uint256 collateralValueInUSD)
        external
        pure
        returns (uint256)
    {
        return _calculateHealthFactor(totalDscMinted, collateralValueInUSD);
    }

    function getAccountCollateralValue(address user) public view returns (uint256 totalCollateralValueInUSD) {
        // loop through the collateral token, get the amount deposited and map the price to get the USD value
        for (uint256 i = 0; i < s_collateralToken.length; i++) {
            address token = s_collateralToken[i];
            uint256 amount = s_collateralDeposited[user][token];
            totalCollateralValueInUSD += getValueInUSD(token, amount);
        }
        return totalCollateralValueInUSD;
    }

    function getValueInUSD(address token, uint256 amount) public view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(s_priceFeeds[token]);
        (, int256 price,,,) = priceFeed.staleCheckLatestRoundData();
        return ((uint256(price) * ADDITIONAL_FEED_PRECISION * amount) / PRECISION); // ((1000*1e8 )* 1000*1e18)/1e18
    }

    /**
     * @notice This function converts a USD amount in wei to the equivalent token amount
     * @param token The address of the token to convert to
     * @param usdAmountInwei The amount in wei to convert to the token amount
     * @return The equivalent token amount in wei
     */
    function getTokenAmountFromUsd(address token, uint256 usdAmountInwei) public view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(s_priceFeeds[token]);
        (, int256 price,,,) = priceFeed.staleCheckLatestRoundData();
        // $100e18 USD Debt
        // 1 ETH = 2000 USD
        // The returned value from Chainlink will be 2000 * 1e8
        // Most USD pairs have 8 decimals, so we will just pretend they all do
        return ((usdAmountInwei * PRECISION) / (uint256(price) * ADDITIONAL_FEED_PRECISION));
    }

    function getAccountInformation(address user)
        external
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUSD)
    {
        (totalDscMinted, collateralValueInUSD) = _getAccountInformation(user);
    }

    function getCollateralToken() external view returns (address[] memory) {
        return s_collateralToken;
    }

    function getCollateralBalanceOf(address user, address token) external view returns (uint256) {
        return s_collateralDeposited[user][token];
    }

    function getPrecision() public pure returns (uint256) {
        return PRECISION;
    }

    function getAdditionalFeedPrecision() public pure returns (uint256) {
        return ADDITIONAL_FEED_PRECISION;
    }

    function getCollateralTokenPriceFeeds(address token) public view returns (address) {
        return s_priceFeeds[token];
    }

    function getMinHealthFactor() public pure returns (uint256) {
        return (MIN_HEALTH_FACTOR);
    }
}
