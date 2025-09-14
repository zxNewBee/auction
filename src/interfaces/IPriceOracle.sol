// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

/**
 * @title IPriceOracle
 * @dev 价格预言机接口
 */
interface IPriceOracle {
    /**
     * @dev 获取 ETH 价格（以美元计算，8位小数）
     * @return price ETH 价格
     */
    function getETHPrice() external view returns (uint256 price);
    
    /**
     * @dev 获取 ERC20 代币价格（以美元计算，8位小数）
     * @param token 代币地址
     * @return price 代币价格
     */
    function getTokenPrice(address token) external view returns (uint256 price);
    
    /**
     * @dev 获取代币对 ETH 的价格
     * @param token 代币地址
     * @return price 代币对 ETH 的价格
     */
    function getTokenToETHPrice(address token) external view returns (uint256 price);
    
    /**
     * @dev 将代币数量转换为美元价值
     * @param token 代币地址
     * @param amount 代币数量
     * @return usdValue 美元价值
     */
    function getTokenUSDValue(address token, uint256 amount) external view returns (uint256 usdValue);
    
    /**
     * @dev 将 ETH 数量转换为美元价值
     * @param amount ETH 数量
     * @return usdValue 美元价值
     */
    function getETHUSDValue(uint256 amount) external view returns (uint256 usdValue);
    
    /**
     * @dev 比较两个出价的美元价值
     * @param token1 第一个代币地址
     * @param amount1 第一个代币数量
     * @param token2 第二个代币地址
     * @param amount2 第二个代币数量
     * @return comparison 比较结果：-1 表示第一个更小，0 表示相等，1 表示第一个更大
     */
    function compareBids(
        address token1,
        uint256 amount1,
        address token2,
        uint256 amount2
    ) external view returns (int256 comparison);
}
