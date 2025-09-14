// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "@chainlink/contracts-ccip/applications/CCIPReceiver.sol";
import "@chainlink/contracts-ccip/libraries/Client.sol";
import "@chainlink/contracts-ccip/interfaces/IRouterClient.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./interfaces/IPriceOracle.sol";
import "./utils/SafeERC20.sol";

/**
 * @title CrossChainAuction
 * @dev 跨链拍卖合约，使用 Chainlink CCIP 实现跨链功能
 */
contract CrossChainAuction is CCIPReceiver, Ownable, ReentrancyGuard {
    using Client for Client.EVM2AnyMessage;
    
    // 跨链消息类型
    enum MessageType {
        BidPlaced,
        AuctionEnded,
        AuctionCancelled
    }
    
    // 跨链消息结构
    struct CrossChainMessage {
        MessageType messageType;
        uint256 auctionId;
        address bidder;
        uint256 amount;
        address token;
        uint256 timestamp;
        bytes32 messageId;
    }
    
    // 状态变量
    mapping(uint64 => bool) public supportedChains; // 支持的链 ID
    mapping(bytes32 => CrossChainMessage) public crossChainMessages; // 跨链消息记录
    mapping(uint256 => mapping(uint64 => bool)) public auctionCrossChainStatus; // 拍卖跨链状态
    
    // 事件
    event CrossChainBidPlaced(
        uint256 indexed auctionId,
        address indexed bidder,
        uint256 amount,
        address token,
        uint64 sourceChainId,
        bytes32 messageId
    );
    
    event CrossChainAuctionEnded(
        uint256 indexed auctionId,
        address indexed winner,
        uint256 winningBid,
        address winningToken,
        uint64 sourceChainId,
        bytes32 messageId
    );
    
    event CrossChainAuctionCancelled(
        uint256 indexed auctionId,
        uint64 sourceChainId,
        bytes32 messageId
    );
    
    event ChainSupportUpdated(uint64 indexed chainId, bool supported);
    event CrossChainMessageReceived(bytes32 indexed messageId, uint64 sourceChainId);
    
    // 修饰符
    modifier onlySupportedChain(uint64 chainId) {
        require(supportedChains[chainId], "Chain not supported");
        _;
    }
    
    constructor(
        address _router,
        address _priceOracle
    ) CCIPReceiver(_router) Ownable(msg.sender) {
        require(_priceOracle != address(0), "Invalid price oracle");
    }
    
    /**
     * @dev 发送跨链出价消息
     * @param targetChainId 目标链 ID
     * @param auctionId 拍卖 ID
     * @param bidder 出价者地址
     * @param amount 出价金额
     * @param token 代币地址
     */
    function sendCrossChainBid(
        uint64 targetChainId,
        uint256 auctionId,
        address bidder,
        uint256 amount,
        address token
    ) external onlySupportedChain(targetChainId) nonReentrant {
        require(bidder != address(0), "Invalid bidder");
        require(amount > 0, "Invalid amount");
        
        // 构建消息数据
        CrossChainMessage memory message = CrossChainMessage({
            messageType: MessageType.BidPlaced,
            auctionId: auctionId,
            bidder: bidder,
            amount: amount,
            token: token,
            timestamp: block.timestamp,
            messageId: bytes32(0)
        });
        
        // 发送跨链消息
        bytes32 messageId = _sendCrossChainMessage(targetChainId, message);
        
        // 记录消息
        message.messageId = messageId;
        crossChainMessages[messageId] = message;
        
        emit CrossChainBidPlaced(auctionId, bidder, amount, token, targetChainId, messageId);
    }
    
    /**
     * @dev 发送跨链拍卖结束消息
     * @param targetChainId 目标链 ID
     * @param auctionId 拍卖 ID
     * @param winner 获胜者地址
     * @param winningBid 获胜出价
     * @param winningToken 获胜代币
     */
    function sendCrossChainAuctionEnded(
        uint64 targetChainId,
        uint256 auctionId,
        address winner,
        uint256 winningBid,
        address winningToken
    ) external onlySupportedChain(targetChainId) nonReentrant {
        require(winner != address(0), "Invalid winner");
        require(winningBid > 0, "Invalid winning bid");
        
        // 构建消息数据
        CrossChainMessage memory message = CrossChainMessage({
            messageType: MessageType.AuctionEnded,
            auctionId: auctionId,
            bidder: winner,
            amount: winningBid,
            token: winningToken,
            timestamp: block.timestamp,
            messageId: bytes32(0)
        });
        
        // 发送跨链消息
        bytes32 messageId = _sendCrossChainMessage(targetChainId, message);
        
        // 记录消息
        message.messageId = messageId;
        crossChainMessages[messageId] = message;
        
        emit CrossChainAuctionEnded(auctionId, winner, winningBid, winningToken, targetChainId, messageId);
    }
    
    /**
     * @dev 发送跨链拍卖取消消息
     * @param targetChainId 目标链 ID
     * @param auctionId 拍卖 ID
     */
    function sendCrossChainAuctionCancelled(
        uint64 targetChainId,
        uint256 auctionId
    ) external onlySupportedChain(targetChainId) nonReentrant {
        // 构建消息数据
        CrossChainMessage memory message = CrossChainMessage({
            messageType: MessageType.AuctionCancelled,
            auctionId: auctionId,
            bidder: address(0),
            amount: 0,
            token: address(0),
            timestamp: block.timestamp,
            messageId: bytes32(0)
        });
        
        // 发送跨链消息
        bytes32 messageId = _sendCrossChainMessage(targetChainId, message);
        
        // 记录消息
        message.messageId = messageId;
        crossChainMessages[messageId] = message;
        
        emit CrossChainAuctionCancelled(auctionId, targetChainId, messageId);
    }
    
    /**
     * @dev 接收跨链消息
     * @param message 跨链消息
     */
    function _ccipReceive(Client.Any2EVMMessage memory message) internal override {
        bytes32 messageId = message.messageId;
        uint64 sourceChainId = message.sourceChainSelector;
        
        // 解码消息数据
        CrossChainMessage memory crossChainMessage = abi.decode(message.data, (CrossChainMessage));
        
        // 记录消息
        crossChainMessages[messageId] = crossChainMessage;
        
        // 处理不同类型的消息
        if (crossChainMessage.messageType == MessageType.BidPlaced) {
            _handleCrossChainBid(crossChainMessage, sourceChainId);
        } else if (crossChainMessage.messageType == MessageType.AuctionEnded) {
            _handleCrossChainAuctionEnded(crossChainMessage, sourceChainId);
        } else if (crossChainMessage.messageType == MessageType.AuctionCancelled) {
            _handleCrossChainAuctionCancelled(crossChainMessage, sourceChainId);
        }
        
        emit CrossChainMessageReceived(messageId, sourceChainId);
    }
    
    /**
     * @dev 处理跨链出价
     * @param message 跨链消息
     * @param sourceChainId 源链 ID
     */
    function _handleCrossChainBid(
        CrossChainMessage memory message,
        uint64 sourceChainId
    ) internal {
        // 这里可以实现跨链出价的逻辑
        // 例如：更新本地拍卖状态、记录跨链出价等
        
        emit CrossChainBidPlaced(
            message.auctionId,
            message.bidder,
            message.amount,
            message.token,
            sourceChainId,
            message.messageId
        );
    }
    
    /**
     * @dev 处理跨链拍卖结束
     * @param message 跨链消息
     * @param sourceChainId 源链 ID
     */
    function _handleCrossChainAuctionEnded(
        CrossChainMessage memory message,
        uint64 sourceChainId
    ) internal {
        // 这里可以实现跨链拍卖结束的逻辑
        // 例如：更新本地拍卖状态、处理跨链资金转移等
        
        emit CrossChainAuctionEnded(
            message.auctionId,
            message.bidder,
            message.amount,
            message.token,
            sourceChainId,
            message.messageId
        );
    }
    
    /**
     * @dev 处理跨链拍卖取消
     * @param message 跨链消息
     * @param sourceChainId 源链 ID
     */
    function _handleCrossChainAuctionCancelled(
        CrossChainMessage memory message,
        uint64 sourceChainId
    ) internal {
        // 这里可以实现跨链拍卖取消的逻辑
        // 例如：更新本地拍卖状态、退还跨链资金等
        
        emit CrossChainAuctionCancelled(
            message.auctionId,
            sourceChainId,
            message.messageId
        );
    }
    
    /**
     * @dev 发送跨链消息
     * @param targetChainId 目标链 ID
     * @param message 消息数据
     * @return messageId 消息 ID
     */
    function _sendCrossChainMessage(
        uint64 targetChainId,
        CrossChainMessage memory message
    ) internal returns (bytes32 messageId) {
        // 构建消息
        Client.EVM2AnyMessage memory evm2AnyMessage = Client.EVM2AnyMessage({
            receiver: abi.encode(address(this)), // 目标合约地址
            data: abi.encode(message), // 消息数据
            tokenAmounts: new Client.EVMTokenAmount[](0), // 代币数量
            extraArgs: Client._argsToBytes(
                Client.EVMExtraArgsV1({gasLimit: 200_000}) // Gas 限制
            ),
            feeToken: address(0) // 使用原生代币支付费用
        });
        
        // 发送消息
        messageId = IRouterClient(i_ccipRouter).ccipSend(targetChainId, evm2AnyMessage);
        
        return messageId;
    }
    
    /**
     * @dev 设置支持的链
     * @param chainId 链 ID
     * @param supported 是否支持
     */
    function setSupportedChain(uint64 chainId, bool supported) external onlyOwner {
        supportedChains[chainId] = supported;
        emit ChainSupportUpdated(chainId, supported);
    }
    
    /**
     * @dev 获取跨链消息
     * @param messageId 消息 ID
     * @return message 跨链消息
     */
    function getCrossChainMessage(bytes32 messageId) external view returns (CrossChainMessage memory message) {
        return crossChainMessages[messageId];
    }
    
    /**
     * @dev 检查链是否支持
     * @param chainId 链 ID
     * @return supported 是否支持
     */
    function isChainSupported(uint64 chainId) external view returns (bool supported) {
        return supportedChains[chainId];
    }
    
    /**
     * @dev 获取拍卖跨链状态
     * @param auctionId 拍卖 ID
     * @param chainId 链 ID
     * @return status 跨链状态
     */
    function getAuctionCrossChainStatus(uint256 auctionId, uint64 chainId) external view returns (bool status) {
        return auctionCrossChainStatus[auctionId][chainId];
    }
    
    /**
     * @dev 设置拍卖跨链状态
     * @param auctionId 拍卖 ID
     * @param chainId 链 ID
     * @param status 跨链状态
     */
    function setAuctionCrossChainStatus(uint256 auctionId, uint64 chainId, bool status) external onlyOwner {
        auctionCrossChainStatus[auctionId][chainId] = status;
    }
    
    /**
     * @dev 紧急提取资金（仅限所有者）
     * @param token 代币地址
     * @param amount 提取数量
     * @param to 接收者地址
     */
    function emergencyWithdraw(address token, uint256 amount, address to) external onlyOwner {
        require(to != address(0), "Invalid recipient");
        
        if (token == address(0)) {
            payable(to).transfer(amount);
        } else {
            SafeERC20.safeTransfer(IERC20(token), to, amount);
        }
    }
}
