-include .env

.PHONY: all test clean deploy fund help install snapshot format anvil

build:; forge build

test:; forge test

install :; forge install cyfrin/foundry-devops@0.2.2 && forge install smartcontractkit/chainlink-brownie-contracts@1.1.1 && forge install foundry-rs/forge-std@v1.8.2 && forge install transmissions11/solmate@v6


deploy-sepolia:
	@forge script script/DeployDSC.s.sol --rpc-url $(SEPOLIA_RPC_URL) --sender $(SENDER_ADDRESS) --account $(ACCOUNT_NAME) --broadcast --verify --etherscan-api-key $(ETHERSCAN_API_KEY) -vvvv

# deposit-token:
# 	@cast send 0xdd13E55209Fd76AfE204dBda4007C227904f0a81 "deposit()" --value 0.1ether --rpc-url $SEPOLIA_RPC_URL --account $ACCOUNT_NAME

# approve-token:
# 	cast send 0xdd13E55209Fd76AfE204dBda4007C227904f0a81 "approve(address,uint256)" 0x27bb33720D06B351183C4A1875fcd037c70Bf250 100000000000000000 --rpc-url $SEPOLIA_RPC_URL --account $ACCOUNT_NAME


# deposit-collateral-and-mint-dsc:
# 	@cast send 0x27bb33720D06B351183C4A1875fcd037c70Bf250 "depositCollateralAndMintDSC(address,uint256,uint256)" 0xdd13E55209Fd76AfE204dBda4007C227904f0a81 60000000000000000 10000000000000000 --rpc-url $SEPOLIA_RPC_URL --account $ACCOUNT_NAME

# deposit-collateral:
# 	cast send 0x27bb33720D06B351183C4A1875fcd037c70Bf250 "depositCollateral(address,uint256)" 0xdd13E55209Fd76AfE204dBda4007C227904f0a81 60000000000000000 --rpc-url $SEPOLIA_RPC_URL --account $ACCOUNT_NAME

# mint-dsc
# 	@cast send 0xe38C929800Ae489c546106896eb2e7EF0C86Ea29 "MintDSC(uint256)" 20000000000000000 --rpc-url $SEPOLIA_RPC_URL --account $ACCOUNT_NAME

# burn-dsc
# 	@@cast send 0xe38C929800Ae489c546106896eb2e7EF0C86Ea29 "BurnDSC(uint256)" 10000000000000000 --rpc-url $SEPOLIA_RPC_URL --account $ACCOUNT_NAME
