# NFT 拍卖市场

一个基于 Foundry 框架开发的完整 NFT 拍卖市场系统，支持多种出价方式、跨链功能和合约升级。

## 功能特性

### 🎨 NFT 合约
- 基于 ERC721 标准的 NFT 合约
- 支持 NFT 的铸造、转移和销毁
- 批量铸造功能
- 元数据 URI 支持

### 🏛️ 拍卖系统
- 支持 ETH 和 ERC20 代币出价
- 保留价格机制
- 自动退还低出价
- 拍卖状态管理（活跃、结束、取消）

### 🏭 工厂模式
- 类似 Uniswap V2 的工厂模式
- 管理所有拍卖实例
- 批量创建拍卖
- 平台费用管理

### 🔗 Chainlink 集成
- **价格预言机**: 获取实时 ETH 和 ERC20 代币价格
- **CCIP 跨链**: 支持跨链拍卖功能
- 美元价值比较和计算

### 🔄 合约升级
- UUPS 代理模式
- 透明代理支持
- 安全升级机制

## 项目结构

```
src/
├── NFTMarketplace.sol              # NFT 合约
├── Auction.sol                     # 标准拍卖合约
├── UpgradeableAuction.sol          # 可升级拍卖合约
├── AuctionFactory.sol              # 标准工厂合约
├── UpgradeableAuctionFactory.sol   # 可升级工厂合约
├── ChainlinkPriceOracle.sol        # Chainlink 价格预言机
├── CrossChainAuction.sol           # 跨链拍卖合约
└── interfaces/
    └── IPriceOracle.sol            # 价格预言机接口

test/
├── NFTMarketplaceTest.t.sol        # NFT 合约测试
├── AuctionTest.t.sol               # 拍卖合约测试
├── AuctionFactoryTest.t.sol        # 工厂合约测试
└── ChainlinkPriceOracleTest.t.sol  # 价格预言机测试

script/
├── Deploy.s.sol                    # 部署脚本
├── Upgrade.s.sol                   # 升级脚本
└── TestAuction.s.sol               # 测试脚本
```

## 安装和设置

### 1. 克隆项目
```bash
git clone <repository-url>
cd Auction
```

### 2. 安装依赖
```bash
# 安装 Foundry
curl -L https://foundry.paradigm.xyz | bash
foundryup

# 安装依赖库
forge install OpenZeppelin/openzeppelin-contracts
forge install OpenZeppelin/openzeppelin-contracts-upgradeable
forge install smartcontractkit/chainlink-brownie-contracts
```

### 3. 环境配置
创建 `.env` 文件：
```bash
# 私钥
PRIVATE_KEY=your_private_key_here

# API Keys
INFURA_API_KEY=your_infura_api_key_here
ETHERSCAN_API_KEY=your_etherscan_api_key_here

# Sepolia 测试网价格源
SEPOLIA_ETH_USD_FEED=0x694AA1769357215DE4FAC081bf1f309aDC325306
SEPOLIA_LINK_USD_FEED=0xc59E3633BAAC79493d908e63626716e204A45EdF
SEPOLIA_USDC_USD_FEED=0xA2F78ab2355fe2f984D808B5CeE7FD0A93D5270E
```

## 编译和测试

### 编译合约
```bash
forge build
```

### 运行测试
```bash
# 运行所有测试
forge test

# 运行特定测试
forge test --match-contract NFTMarketplaceTest

# 运行测试并显示详细输出
forge test -vvv

# 运行 Gas 报告
forge test --gas-report
```

### 代码覆盖率
```bash
forge coverage
```

## 部署

### 部署到 Sepolia 测试网
```bash
# 部署所有合约
forge script script/Deploy.s.sol --rpc-url sepolia --broadcast --verify

# 运行测试脚本
forge script script/TestAuction.s.sol --rpc-url sepolia --broadcast
```

### 合约升级
```bash
# 升级可升级合约
forge script script/Upgrade.s.sol --rpc-url sepolia --broadcast
```

## 使用示例

### 1. 创建 NFT
```solidity
NFTMarketplace nft = NFTMarketplace(nftAddress);
uint256 tokenId = nft.mintNFT(user, "https://example.com/metadata");
```

### 2. 创建拍卖
```solidity
AuctionFactory factory = AuctionFactory(factoryAddress);
address auction = factory.createAuction(
    nftAddress,
    tokenId,
    startTime,
    endTime,
    reservePrice,
    reserveToken
);
```

### 3. 出价
```solidity
Auction auction = Auction(auctionAddress);

// ETH 出价
auction.bidWithETH{value: 0.1 ether}();

// ERC20 出价
token.approve(auctionAddress, amount);
auction.bidWithERC20(tokenAddress, amount);
```

### 4. 结束拍卖
```solidity
auction.endAuction();
```

## 安全特性

- **重入攻击保护**: 使用 ReentrancyGuard
- **访问控制**: 基于 OpenZeppelin 的 Ownable
- **输入验证**: 全面的参数检查
- **紧急功能**: 紧急提取和暂停机制
- **升级安全**: UUPS 代理模式

## 测试覆盖

- ✅ NFT 铸造和转移
- ✅ 拍卖创建和出价
- ✅ 价格预言机集成
- ✅ 工厂模式管理
- ✅ 合约升级功能
- ✅ 跨链消息传递
- ✅ 边界条件和错误处理

## 网络支持

- **测试网**: Sepolia
- **主网**: Ethereum Mainnet
- **跨链**: 支持 Chainlink CCIP 网络

## 许可证

MIT License

## 贡献

欢迎提交 Issue 和 Pull Request！

## 联系方式

如有问题，请通过以下方式联系：
- 创建 GitHub Issue
- 发送邮件至 [your-email@example.com]

---

**注意**: 这是一个演示项目，在生产环境使用前请进行充分的安全审计。