// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "forge-std/Script.sol";
import "../src/NFTMarketplace.sol";
import "../src/ChainlinkPriceOracle.sol";
import "../src/UpgradeableAuctionFactory.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

// Mock ERC20 代币用于测试
contract MockERC20 is ERC20 {
    constructor(string memory name, string memory symbol) ERC20(name, symbol) {
        _mint(msg.sender, 1000000 * 10**18);
    }
    
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract TestAuctionScript is Script {
    // 从 .env.deployed 文件读取已部署的合约地址
    address NFT_MARKETPLACE;
    address PRICE_ORACLE;
    address UPGRADEABLE_FACTORY_PROXY;
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        // 读取环境变量
        NFT_MARKETPLACE = vm.envAddress("NFT_MARKETPLACE");
        PRICE_ORACLE = vm.envAddress("PRICE_ORACLE");
        UPGRADEABLE_FACTORY_PROXY = vm.envAddress("UPGRADEABLE_FACTORY_PROXY");
        
        console.log("Testing auction system with account:", deployer);
        console.log("Account balance:", deployer.balance);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // 获取合约实例
        NFTMarketplace nft = NFTMarketplace(NFT_MARKETPLACE);
        ChainlinkPriceOracle oracle = ChainlinkPriceOracle(PRICE_ORACLE);
        UpgradeableAuctionFactory factory = UpgradeableAuctionFactory(UPGRADEABLE_FACTORY_PROXY);
        
        // 1. 铸造 NFT
        console.log("\n=== Step 1: Minting NFT ===");
        string memory tokenURI = "https://example.com/test-nft/1";
        uint256 tokenId = nft.mintNFT(deployer, tokenURI);
        console.log("NFT minted with token ID:", tokenId);
        console.log("NFT owner:", nft.ownerOf(tokenId));
        
        // 2. 授权 NFT 给工厂合约
        console.log("\n=== Step 2: Approving NFT ===");
        nft.approve(address(factory), tokenId);
        console.log("NFT approved for factory");
        
        // 3. 创建拍卖
        console.log("\n=== Step 3: Creating Auction ===");
        uint256 startTime = block.timestamp;
        uint256 endTime = startTime + 7 days;
        uint256 reservePrice = 100 * 10**8; // $100
        
        address auctionAddress = factory.createAuction(
            NFT_MARKETPLACE,
            tokenId,
            startTime,
            endTime,
            reservePrice,
            address(0) // ETH
        );
        console.log("Auction created at:", auctionAddress);
        console.log("NFT owner after auction creation:", nft.ownerOf(tokenId));
        
        // 4. 获取拍卖信息
        console.log("\n=== Step 4: Auction Info ===");
        console.log("Total auctions:", factory.getTotalAuctions());
        console.log("User auctions:", factory.getUserAuctions(deployer).length);
        
        // 5. 测试价格预言机
        console.log("\n=== Step 5: Price Oracle Test ===");
        uint256 ethPrice = oracle.getETHPrice();
        console.log("ETH price (8 decimals):", ethPrice);
        
        uint256 ethUSDValue = oracle.getETHUSDValue(0.1 ether);
        console.log("0.1 ETH USD value:", ethUSDValue);
        
        // 6. 部署测试代币
        console.log("\n=== Step 6: Deploying Test Token ===");
        MockERC20 testToken = new MockERC20("Test Token", "TEST");
        console.log("Test token deployed at:", address(testToken));
        
        // 授权测试代币
        factory.setAuthorizedToken(address(testToken), true);
        console.log("Test token authorized");
        
        // 7. 创建使用测试代币的拍卖
        console.log("\n=== Step 7: Creating Token Auction ===");
        uint256 tokenTokenId = nft.mintNFT(deployer, "https://example.com/test-nft/2");
        nft.approve(address(factory), tokenTokenId);
        
        address tokenAuctionAddress = factory.createAuction(
            NFT_MARKETPLACE,
            tokenTokenId,
            startTime,
            endTime,
            reservePrice,
            address(testToken)
        );
        console.log("Token auction created at:", tokenAuctionAddress);
        
        vm.stopBroadcast();
        
        console.log("\n=== Test Summary ===");
        console.log("NFT Marketplace:", NFT_MARKETPLACE);
        console.log("Price Oracle:", PRICE_ORACLE);
        console.log("Auction Factory:", UPGRADEABLE_FACTORY_PROXY);
        console.log("Test Token:", address(testToken));
        console.log("ETH Auction:", auctionAddress);
        console.log("Token Auction:", tokenAuctionAddress);
        console.log("Total Auctions:", factory.getTotalAuctions());
    }
}
