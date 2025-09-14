// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title SafeERC20
 * @dev 安全的ERC20代币操作工具库
 * 处理某些ERC20代币（如USDT）在失败时不回滚而是返回false的情况
 */
library SafeERC20 {
    /**
     * @dev 安全地转移ERC20代币
     * @param token 代币合约地址
     * @param to 接收者地址
     * @param amount 转移数量
     */
    function safeTransfer(IERC20 token, address to, uint256 amount) internal {
        bool success = token.transfer(to, amount);
        require(success, "ERC20 transfer failed");
    }

    /**
     * @dev 安全地从指定地址转移ERC20代币
     * @param token 代币合约地址
     * @param from 发送者地址
     * @param to 接收者地址
     * @param amount 转移数量
     */
    function safeTransferFrom(IERC20 token, address from, address to, uint256 amount) internal {
        bool success = token.transferFrom(from, to, amount);
        require(success, "ERC20 transferFrom failed");
    }

    /**
     * @dev 安全地批准ERC20代币
     * @param token 代币合约地址
     * @param spender 被授权者地址
     * @param amount 授权数量
     */
    function safeApprove(IERC20 token, address spender, uint256 amount) internal {
        bool success = token.approve(spender, amount);
        require(success, "ERC20 approve failed");
    }
}
