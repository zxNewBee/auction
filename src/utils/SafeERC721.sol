// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";

/**
 * @title SafeERC721
 * @dev 安全的ERC721代币操作工具库
 * 虽然ERC721标准规定失败时会回滚，但为了保持一致性提供此库
 */
library SafeERC721 {
    /**
     * @dev 安全地转移ERC721代币
     * @param token NFT合约地址
     * @param from 发送者地址
     * @param to 接收者地址
     * @param tokenId 代币ID
     */
    function safeTransferFrom(IERC721 token, address from, address to, uint256 tokenId) internal {
        token.transferFrom(from, to, tokenId);
    }

    /**
     * @dev 安全地转移ERC721代币（带数据）
     * @param token NFT合约地址
     * @param from 发送者地址
     * @param to 接收者地址
     * @param tokenId 代币ID
     * @param data 附加数据
     */
    function safeTransferFrom(IERC721 token, address from, address to, uint256 tokenId, bytes memory data) internal {
        token.safeTransferFrom(from, to, tokenId, data);
    }
}
