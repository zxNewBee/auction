# 环境配置说明

## 创建 .env 文件

在项目根目录下创建 `.env` 文件，并配置以下环境变量：

```bash
# 网络配置
INFURA_API_KEY=your_infura_api_key_here
ETHERSCAN_API_KEY=your_etherscan_api_key_here

# 私钥配置（用于部署和测试）
PRIVATE_KEY=your_private_key_here

# 网络 RPC 端点
SEPOLIA_RPC_URL=https://sepolia.infura.io/v3/${INFURA_API_KEY}
MAINNET_RPC_URL=https://mainnet.infura.io/v3/${INFURA_API_KEY}

# Chainlink 配置
CHAINLINK_VRF_SUBSCRIPTION_ID=your_vrf_subscription_id_here
CHAINLINK_VRF_KEY_HASH=your_vrf_key_hash_here

# 其他配置
GAS_LIMIT=3000000
GAS_PRICE=20000000000
```

## 获取 API 密钥

### Infura API Key
1. 访问 [Infura](https://infura.io/)
2. 注册账户并创建新项目
3. 复制项目的 API Key

### Etherscan API Key
1. 访问 [Etherscan](https://etherscan.io/)
2. 注册账户并登录
3. 在 API-KEYs 页面创建新的 API Key

### 私钥配置
- 使用测试网络的私钥，不要使用主网私钥
- 确保账户有足够的测试代币

## 安全注意事项

- `.env` 文件已添加到 `.gitignore` 中，不会被提交到版本控制
- 不要将真实的私钥或 API 密钥分享给他人
- 使用测试网络的私钥进行开发

## 使用说明

配置完成后，您可以使用以下命令进行部署和测试：

```bash
# 编译合约
forge build

# 运行测试
forge test

# 部署到测试网络
forge script script/Deploy.s.sol --rpc-url sepolia --broadcast --verify
```
