// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "./interfaces/IPriceOracle.sol";
import "./utils/SafeERC20.sol";
import "./utils/SafeERC721.sol";

/**
 * @title UpgradeableAuction
 * @dev 可升级的拍卖合约，支持 UUPS 代理模式
 */
contract UpgradeableAuction is 
    Initializable,
    ReentrancyGuardUpgradeable,
    OwnableUpgradeable,
    UUPSUpgradeable
{
    
    // 拍卖状态枚举
    enum AuctionStatus {
        Active,
        Ended,
        Cancelled
    }
    
    // 出价结构
    struct Bid {
        address bidder;
        uint256 amount;
        address token; // address(0) 表示 ETH
        uint256 timestamp;
        bool isActive;
    }
    
    // 拍卖信息结构
    struct AuctionInfo {
        address nftContract;
        uint256 tokenId;
        address seller;
        uint256 startTime;
        uint256 endTime;
        uint256 reservePrice; // 保留价格（以美元计算）
        address reserveToken; // 保留价格代币类型
        AuctionStatus status;
        address highestBidder;
        uint256 highestBid;
        address highestBidToken;
        uint256 totalBids;
    }
    
    // 状态变量
    AuctionInfo public auctionInfo;
    uint256 private _bidIdCounter;
    mapping(uint256 => Bid) public bids;
    mapping(address => uint256) public userBidCount;
    mapping(address => mapping(address => uint256)) public userBids; // user => token => total amount
    
    // 价格预言机
    IPriceOracle public priceOracle;
    
    // 版本信息
    string public constant VERSION = "1.0.0";
    
    // 事件
    event AuctionCreated(
        address indexed nftContract,
        uint256 indexed tokenId,
        address indexed seller,
        uint256 startTime,
        uint256 endTime,
        uint256 reservePrice
    );
    
    event BidPlaced(
        address indexed bidder,
        uint256 indexed bidId,
        uint256 amount,
        address token,
        uint256 usdValue
    );
    
    event AuctionEnded(
        address indexed winner,
        uint256 winningBid,
        address winningToken
    );
    
    event AuctionCancelled();
    event NFTWithdrawn(address indexed to);
    event FundsWithdrawn(address indexed to, uint256 amount, address token);
    event ContractUpgraded(address indexed newImplementation);
    
    // 修饰符
    modifier onlyActive() {
        require(auctionInfo.status == AuctionStatus.Active, "Auction not active");
        _;
    }
    
    modifier onlyEnded() {
        require(auctionInfo.status == AuctionStatus.Ended, "Auction not ended");
        _;
    }
    
    modifier onlySeller() {
        require(msg.sender == auctionInfo.seller, "Only seller");
        _;
    }
    
    modifier onlyValidBid(uint256 amount) {
        require(amount > 0, "Bid amount must be greater than 0");
        require(block.timestamp >= auctionInfo.startTime, "Auction not started");
        require(block.timestamp <= auctionInfo.endTime, "Auction ended");
        _;
    }
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }
    
    /**
     * @dev 初始化函数
     * @param _nftContract NFT 合约地址
     * @param _tokenId NFT token ID
     * @param _seller 卖家地址
     * @param _startTime 开始时间
     * @param _endTime 结束时间
     * @param _reservePrice 保留价格
     * @param _reserveToken 保留价格代币类型
     * @param _priceOracle 价格预言机地址
     * @param _owner 合约所有者
     */
    function initialize(
        address _nftContract,
        uint256 _tokenId,
        address _seller,
        uint256 _startTime,
        uint256 _endTime,
        uint256 _reservePrice,
        address _reserveToken,
        address _priceOracle,
        address _owner
    ) public initializer {
        require(_nftContract != address(0), "Invalid NFT contract");
        require(_seller != address(0), "Invalid seller");
        require(_endTime > _startTime, "Invalid time range");
        require(_priceOracle != address(0), "Invalid price oracle");
        require(_owner != address(0), "Invalid owner");
        
        __ReentrancyGuard_init();
        __Ownable_init(_owner);
        __UUPSUpgradeable_init();
        
        auctionInfo = AuctionInfo({
            nftContract: _nftContract,
            tokenId: _tokenId,
            seller: _seller,
            startTime: _startTime,
            endTime: _endTime,
            reservePrice: _reservePrice,
            reserveToken: _reserveToken,
            status: AuctionStatus.Active,
            highestBidder: address(0),
            highestBid: 0,
            highestBidToken: address(0),
            totalBids: 0
        });
        
        priceOracle = IPriceOracle(_priceOracle);
        
        emit AuctionCreated(
            _nftContract,
            _tokenId,
            _seller,
            _startTime,
            _endTime,
            _reservePrice
        );
    }
    
    /**
     * @dev 使用 ETH 出价
     */
    function bidWithETH() external payable onlyActive onlyValidBid(msg.value) nonReentrant {
        require(msg.value > auctionInfo.highestBid, "Bid too low");
        
        // 获取 ETH 价格
        uint256 ethPrice = priceOracle.getETHPrice();
        uint256 usdValue = (msg.value * ethPrice) / 1e18;
        
        // 检查是否满足保留价格
        if (auctionInfo.reserveToken == address(0)) {
            require(usdValue >= auctionInfo.reservePrice, "Bid below reserve price");
        }
        
        // 退还之前的最高出价
        if (auctionInfo.highestBidder != address(0)) {
            _refundBid(auctionInfo.highestBidder, auctionInfo.highestBid, auctionInfo.highestBidToken);
        }
        
        // 更新最高出价
        auctionInfo.highestBidder = msg.sender;
        auctionInfo.highestBid = msg.value;
        auctionInfo.highestBidToken = address(0);
        
        // 记录出价
        _recordBid(msg.sender, msg.value, address(0));
        
        emit BidPlaced(msg.sender, _bidIdCounter, msg.value, address(0), usdValue);
    }
    
    /**
     * @dev 使用 ERC20 代币出价
     * @param token ERC20 代币地址
     * @param amount 出价数量
     */
    function bidWithERC20(address token, uint256 amount) external onlyActive onlyValidBid(amount) nonReentrant {
        require(token != address(0), "Invalid token");
        require(amount > auctionInfo.highestBid, "Bid too low");
        
        // 获取代币价格
        uint256 tokenPrice = priceOracle.getTokenPrice(token);
        uint256 usdValue = (amount * tokenPrice) / 1e18;
        
        // 检查是否满足保留价格
        if (auctionInfo.reserveToken == token) {
            require(usdValue >= auctionInfo.reservePrice, "Bid below reserve price");
        }
        
        // 转移代币
        SafeERC20.safeTransferFrom(IERC20(token), msg.sender, address(this), amount);
        
        // 退还之前的最高出价
        if (auctionInfo.highestBidder != address(0)) {
            _refundBid(auctionInfo.highestBidder, auctionInfo.highestBid, auctionInfo.highestBidToken);
        }
        
        // 更新最高出价
        auctionInfo.highestBidder = msg.sender;
        auctionInfo.highestBid = amount;
        auctionInfo.highestBidToken = token;
        
        // 记录出价
        _recordBid(msg.sender, amount, token);
        
        emit BidPlaced(msg.sender, _bidIdCounter, amount, token, usdValue);
    }
    
    /**
     * @dev 结束拍卖
     */
    function endAuction() external onlyActive {
        require(block.timestamp > auctionInfo.endTime, "Auction not ended");
        require(auctionInfo.highestBidder != address(0), "No bids placed");
        
        auctionInfo.status = AuctionStatus.Ended;
        
        // 转移 NFT 给获胜者
        SafeERC721.safeTransferFrom(
            IERC721(auctionInfo.nftContract),
            address(this),
            auctionInfo.highestBidder,
            auctionInfo.tokenId
        );
        
        // 转移资金给卖家
        if (auctionInfo.highestBidToken == address(0)) {
            // ETH 出价
            payable(auctionInfo.seller).transfer(auctionInfo.highestBid);
        } else {
            // ERC20 出价
            SafeERC20.safeTransfer(IERC20(auctionInfo.highestBidToken), auctionInfo.seller, auctionInfo.highestBid);
        }
        
        emit AuctionEnded(auctionInfo.highestBidder, auctionInfo.highestBid, auctionInfo.highestBidToken);
    }
    
    /**
     * @dev 取消拍卖
     */
    function cancelAuction() external onlyActive onlySeller {
        auctionInfo.status = AuctionStatus.Cancelled;
        
        // 退还所有出价
        for (uint256 i = 1; i <= _bidIdCounter; i++) {
            Bid storage bid = bids[i];
            if (bid.isActive) {
                _refundBid(bid.bidder, bid.amount, bid.token);
                bid.isActive = false;
            }
        }
        
        // 退还 NFT 给卖家
        SafeERC721.safeTransferFrom(
            IERC721(auctionInfo.nftContract),
            address(this),
            auctionInfo.seller,
            auctionInfo.tokenId
        );
        
        emit AuctionCancelled();
    }
    
    /**
     * @dev 提取 NFT（仅限卖家在拍卖取消后）
     */
    function withdrawNFT() external onlySeller {
        require(auctionInfo.status == AuctionStatus.Cancelled, "Auction not cancelled");
        require(IERC721(auctionInfo.nftContract).ownerOf(auctionInfo.tokenId) == address(this), "NFT not in contract");
        
        SafeERC721.safeTransferFrom(
            IERC721(auctionInfo.nftContract),
            address(this),
            auctionInfo.seller,
            auctionInfo.tokenId
        );
        
        emit NFTWithdrawn(auctionInfo.seller);
    }
    
    /**
     * @dev 提取资金（仅限出价者在拍卖取消后）
     */
    function withdrawFunds(address token) external nonReentrant {
        require(auctionInfo.status == AuctionStatus.Cancelled, "Auction not cancelled");
        
        uint256 amount = userBids[msg.sender][token];
        require(amount > 0, "No funds to withdraw");
        
        userBids[msg.sender][token] = 0;
        
        if (token == address(0)) {
            payable(msg.sender).transfer(amount);
        } else {
            SafeERC20.safeTransfer(IERC20(token), msg.sender, amount);
        }
        
        emit FundsWithdrawn(msg.sender, amount, token);
    }
    
    /**
     * @dev 更新价格预言机（仅限所有者）
     * @param newOracle 新的价格预言机地址
     */
    function updatePriceOracle(address newOracle) external onlyOwner {
        require(newOracle != address(0), "Invalid oracle");
        priceOracle = IPriceOracle(newOracle);
    }
    
    /**
     * @dev 获取拍卖信息
     */
    function getAuctionInfo() external view returns (AuctionInfo memory) {
        return auctionInfo;
    }
    
    /**
     * @dev 获取出价信息
     * @param bidId 出价 ID
     */
    function getBid(uint256 bidId) external view returns (Bid memory) {
        return bids[bidId];
    }
    
    /**
     * @dev 获取用户出价总额
     * @param user 用户地址
     * @param token 代币地址
     */
    function getUserBidAmount(address user, address token) external view returns (uint256) {
        return userBids[user][token];
    }
    
    /**
     * @dev 获取合约版本
     */
    function getVersion() external pure returns (string memory) {
        return VERSION;
    }
    
    /**
     * @dev 记录出价
     */
    function _recordBid(address bidder, uint256 amount, address token) internal {
        _bidIdCounter++;
        uint256 bidId = _bidIdCounter;
        
        bids[bidId] = Bid({
            bidder: bidder,
            amount: amount,
            token: token,
            timestamp: block.timestamp,
            isActive: true
        });
        
        userBidCount[bidder]++;
        userBids[bidder][token] += amount;
        auctionInfo.totalBids++;
    }
    
    /**
     * @dev 退还出价
     */
    function _refundBid(address bidder, uint256 amount, address token) internal {
        if (token == address(0)) {
            payable(bidder).transfer(amount);
        } else {
            SafeERC20.safeTransfer(IERC20(token), bidder, amount);
        }
    }
    
    /**
     * @dev 授权升级（仅限所有者）
     * @param newImplementation 新的实现合约地址
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {
        emit ContractUpgraded(newImplementation);
    }
    
    // 接收 ETH
    receive() external payable {}
}
