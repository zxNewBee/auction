// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "forge-std/Script.sol";
import "../src/NFTMarketplace.sol";
import "../src/ChainlinkPriceOracle.sol";
import "../src/AuctionFactory.sol";
import "../src/UpgradeableAuctionFactory.sol";
import "../src/UpgradeableAuction.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract DeployScript is Script {
    // 部署的合约地址
    address public nftMarketplace;
    address public priceOracle;
    address public auctionFactory;
    address public upgradeableAuctionFactory;
    address public upgradeableAuctionFactoryProxy;
    
    // Sepolia 测试网配置
    address constant SEPOLIA_ETH_USD_FEED = 0x694AA1769357215DE4FAC081bf1f309aDC325306;
    address constant SEPOLIA_LINK_USD_FEED = 0xc59E3633BAAC79493d908e63626716e204A45EdF;
    address constant SEPOLIA_USDC_USD_FEED = 0xA2F78ab2355fe2f984D808B5CeE7FD0A93D5270E;
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console.log("Deploying contracts with account:", deployer);
        console.log("Account balance:", deployer.balance);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // 1. 部署 NFT 合约
        console.log("Deploying NFT Marketplace...");
        NFTMarketplace nft = new NFTMarketplace();
        nftMarketplace = address(nft);
        console.log("NFT Marketplace deployed at:", nftMarketplace);
        
        // 2. 部署价格预言机
        console.log("Deploying Chainlink Price Oracle...");
        ChainlinkPriceOracle oracle = new ChainlinkPriceOracle();
        priceOracle = address(oracle);
        console.log("Price Oracle deployed at:", priceOracle);
        
        // 添加价格源
        oracle.addPriceFeed(address(0), SEPOLIA_ETH_USD_FEED);
        oracle.addPriceFeed(0x779877A7B0D9E8603169DdbD7836e478b4624789, SEPOLIA_LINK_USD_FEED); // LINK token
        oracle.addPriceFeed(0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8, SEPOLIA_USDC_USD_FEED); // USDC token
        console.log("Price feeds added to oracle");
        
        // 3. 部署标准工厂合约
        console.log("Deploying Auction Factory...");
        AuctionFactory factory = new AuctionFactory(
            priceOracle,
            deployer // 费用接收者
        );
        auctionFactory = address(factory);
        console.log("Auction Factory deployed at:", auctionFactory);
        
        // 设置平台费用 (2.5%)
        factory.setPlatformFee(250);
        console.log("Platform fee set to 2.5%");
        
        // 4. 部署可升级工厂合约
        console.log("Deploying Upgradeable Auction Factory...");
        UpgradeableAuctionFactory upgradeableFactory = new UpgradeableAuctionFactory();
        upgradeableAuctionFactory = address(upgradeableFactory);
        console.log("Upgradeable Auction Factory implementation deployed at:", upgradeableAuctionFactory);
        
        // 部署代理合约
        bytes memory initData = abi.encodeWithSelector(
            UpgradeableAuctionFactory.initialize.selector,
            priceOracle,
            deployer, // 费用接收者
            250, // 平台费用 2.5%
            deployer // 所有者
        );
        
        ERC1967Proxy proxy = new ERC1967Proxy(upgradeableAuctionFactory, initData);
        upgradeableAuctionFactoryProxy = address(proxy);
        console.log("Upgradeable Auction Factory proxy deployed at:", upgradeableAuctionFactoryProxy);
        
        // 5. 授权 NFT 合约
        UpgradeableAuctionFactory proxyFactory = UpgradeableAuctionFactory(upgradeableAuctionFactoryProxy);
        proxyFactory.setAuthorizedNFT(nftMarketplace, true);
        console.log("NFT Marketplace authorized in upgradeable factory");
        
        // 授权代币
        proxyFactory.setAuthorizedToken(0x779877A7B0D9E8603169DdbD7836e478b4624789, true); // LINK
        proxyFactory.setAuthorizedToken(0x94a9D9AC8a22534E3FaCa9F4e7F2E2cf85d5E4C8, true); // USDC
        console.log("Tokens authorized in upgradeable factory");
        
        vm.stopBroadcast();
        
        // 输出部署信息
        console.log("\n=== Deployment Summary ===");
        console.log("NFT Marketplace:", nftMarketplace);
        console.log("Price Oracle:", priceOracle);
        console.log("Auction Factory:", auctionFactory);
        console.log("Upgradeable Factory Implementation:", upgradeableAuctionFactory);
        console.log("Upgradeable Factory Proxy:", upgradeableAuctionFactoryProxy);
        
        // 保存部署信息到文件
        _saveDeploymentInfo();
    }
    
    function _saveDeploymentInfo() internal {
        string memory deploymentInfo = string(abi.encodePacked(
            "NFT_MARKETPLACE=", vm.toString(nftMarketplace), "\n",
            "PRICE_ORACLE=", vm.toString(priceOracle), "\n",
            "AUCTION_FACTORY=", vm.toString(auctionFactory), "\n",
            "UPGRADEABLE_FACTORY_IMPL=", vm.toString(upgradeableAuctionFactory), "\n",
            "UPGRADEABLE_FACTORY_PROXY=", vm.toString(upgradeableAuctionFactoryProxy), "\n"
        ));
        
        vm.writeFile(".env.deployed", deploymentInfo);
        console.log("Deployment info saved to .env.deployed");
    }
}
