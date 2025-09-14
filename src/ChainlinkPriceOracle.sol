// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "@chainlink/contracts/shared/interfaces/AggregatorV3Interface.sol";
import "./interfaces/IPriceOracle.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title ChainlinkPriceOracle
 * @dev 使用 Chainlink 预言机获取价格数据
 */
contract ChainlinkPriceOracle is IPriceOracle, Ownable {
    // Chainlink 价格源映射
    mapping(address => AggregatorV3Interface) public priceFeeds;
    
    // 支持的代币列表
    mapping(address => bool) public supportedTokens;
    address[] public tokenList;
    
    // 事件
    event PriceFeedAdded(address indexed token, address indexed priceFeed);
    event PriceFeedRemoved(address indexed token);
    event TokenSupported(address indexed token, bool supported);
    
    // 修饰符
    modifier onlySupportedToken(address token) {
        require(supportedTokens[token] || token == address(0), "Token not supported");
        _;
    }
    
    constructor() Ownable(msg.sender) {
        // 默认支持 ETH (address(0))
        supportedTokens[address(0)] = true;
    }
    
    /**
     * @dev 添加价格源
     * @param token 代币地址
     * @param priceFeed Chainlink 价格源地址
     */
    function addPriceFeed(address token, address priceFeed) external onlyOwner {
        require(priceFeed != address(0), "Invalid price feed");
        require(priceFeeds[token] == AggregatorV3Interface(address(0)), "Price feed already exists");
        
        priceFeeds[token] = AggregatorV3Interface(priceFeed);
        supportedTokens[token] = true;
        tokenList.push(token);
        
        emit PriceFeedAdded(token, priceFeed);
        emit TokenSupported(token, true);
    }
    
    /**
     * @dev 移除价格源
     * @param token 代币地址
     */
    function removePriceFeed(address token) external onlyOwner {
        require(token != address(0), "Cannot remove ETH support");
        require(priceFeeds[token] != AggregatorV3Interface(address(0)), "Price feed not found");
        
        delete priceFeeds[token];
        supportedTokens[token] = false;
        
        // 从 tokenList 中移除
        for (uint256 i = 0; i < tokenList.length; i++) {
            if (tokenList[i] == token) {
                tokenList[i] = tokenList[tokenList.length - 1];
                tokenList.pop();
                break;
            }
        }
        
        emit PriceFeedRemoved(token);
        emit TokenSupported(token, false);
    }
    
    /**
     * @dev 获取 ETH 价格
     * @return price ETH 价格（8位小数）
     */
    function getETHPrice() public view override returns (uint256 price) {
        AggregatorV3Interface priceFeed = priceFeeds[address(0)];
        require(address(priceFeed) != address(0), "ETH price feed not set");
        
        (, int256 answer, , , ) = priceFeed.latestRoundData();
        require(answer > 0, "Invalid price data");
        
        return uint256(answer);
    }
    
    /**
     * @dev 获取 ERC20 代币价格
     * @param token 代币地址
     * @return price 代币价格（8位小数）
     */
    function getTokenPrice(address token) public view override onlySupportedToken(token) returns (uint256 price) {
        if (token == address(0)) {
            return getETHPrice();
        }
        
        AggregatorV3Interface priceFeed = priceFeeds[token];
        require(address(priceFeed) != address(0), "Price feed not found");
        
        (, int256 answer, , , ) = priceFeed.latestRoundData();
        require(answer > 0, "Invalid price data");
        
        return uint256(answer);
    }
    
    /**
     * @dev 获取代币对 ETH 的价格
     * @param token 代币地址
     * @return price 代币对 ETH 的价格
     */
    function getTokenToETHPrice(address token) public view override onlySupportedToken(token) returns (uint256 price) {
        if (token == address(0)) {
            return 1e18; // 1 ETH = 1 ETH
        }
        
        uint256 tokenPrice = getTokenPrice(token);
        uint256 ethPrice = getETHPrice();
        
        // 计算代币对 ETH 的价格
        // price = (tokenPrice * 1e18) / ethPrice
        return (tokenPrice * 1e18) / ethPrice;
    }
    
    /**
     * @dev 将代币数量转换为美元价值
     * @param token 代币地址
     * @param amount 代币数量
     * @return usdValue 美元价值
     */
    function getTokenUSDValue(address token, uint256 amount) public view override onlySupportedToken(token) returns (uint256 usdValue) {
        uint256 price = getTokenPrice(token);
        
        // 计算美元价值
        // usdValue = (amount * price) / 1e18
        return (amount * price) / 1e18;
    }
    
    /**
     * @dev 将 ETH 数量转换为美元价值
     * @param amount ETH 数量
     * @return usdValue 美元价值
     */
    function getETHUSDValue(uint256 amount) public view override returns (uint256 usdValue) {
        return getTokenUSDValue(address(0), amount);
    }
    
    /**
     * @dev 比较两个出价的美元价值
     * @param token1 第一个代币地址
     * @param amount1 第一个代币数量
     * @param token2 第二个代币地址
     * @param amount2 第二个代币数量
     * @return comparison 比较结果
     */
    function compareBids(
        address token1,
        uint256 amount1,
        address token2,
        uint256 amount2
    ) public view override onlySupportedToken(token1) onlySupportedToken(token2) returns (int256 comparison) {
        uint256 value1 = getTokenUSDValue(token1, amount1);
        uint256 value2 = getTokenUSDValue(token2, amount2);
        
        if (value1 < value2) {
            return -1;
        } else if (value1 == value2) {
            return 0;
        } else {
            return 1;
        }
    }
    
    /**
     * @dev 获取支持的所有代币列表
     * @return tokens 代币地址数组
     */
    function getSupportedTokens() external view returns (address[] memory tokens) {
        return tokenList;
    }
    
    /**
     * @dev 检查代币是否支持
     * @param token 代币地址
     * @return supported 是否支持
     */
    function isTokenSupported(address token) external view returns (bool supported) {
        return supportedTokens[token];
    }
    
    /**
     * @dev 获取价格源信息
     * @param token 代币地址
     * @return priceFeed 价格源地址
     * @return decimals 小数位数
     * @return description 描述
     */
    function getPriceFeedInfo(address token) external view returns (
        address priceFeed,
        uint8 decimals,
        string memory description
    ) {
        AggregatorV3Interface feed = priceFeeds[token];
        require(address(feed) != address(0), "Price feed not found");
        
        return (
            address(feed),
            feed.decimals(),
            feed.description()
        );
    }
}
