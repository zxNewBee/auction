// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "forge-std/Script.sol";
import "../src/UpgradeableAuctionFactory.sol";
import "../src/UpgradeableAuction.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract UpgradeScript is Script {
    // 从 .env.deployed 文件读取已部署的合约地址
    address UPGRADEABLE_FACTORY_PROXY;
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        // 读取环境变量
        UPGRADEABLE_FACTORY_PROXY = vm.envAddress("UPGRADEABLE_FACTORY_PROXY");
        
        console.log("Upgrading contracts with account:", deployer);
        console.log("Current proxy address:", UPGRADEABLE_FACTORY_PROXY);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // 部署新版本的实现合约
        console.log("Deploying new implementation...");
        UpgradeableAuctionFactory newImplementation = new UpgradeableAuctionFactory();
        console.log("New implementation deployed at:", address(newImplementation));
        
        // 升级代理合约
        console.log("Upgrading proxy...");
        UpgradeableAuctionFactory proxy = UpgradeableAuctionFactory(UPGRADEABLE_FACTORY_PROXY);
        proxy.upgradeToAndCall(address(newImplementation), "");
        console.log("Proxy upgraded successfully");
        
        // 验证升级
        string memory version = proxy.getVersion();
        console.log("New version:", version);
        
        vm.stopBroadcast();
        
        console.log("\n=== Upgrade Summary ===");
        console.log("Proxy address:", UPGRADEABLE_FACTORY_PROXY);
        console.log("New implementation:", address(newImplementation));
        console.log("Version:", version);
    }
}
