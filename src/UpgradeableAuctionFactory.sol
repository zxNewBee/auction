// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "./UpgradeableAuction.sol";
import "./interfaces/IPriceOracle.sol";
import "./utils/SafeERC721.sol";

/**
 * @title UpgradeableAuctionFactory
 * @dev 可升级的工厂合约，管理拍卖实例的创建
 */
contract UpgradeableAuctionFactory is 
    Initializable,
    OwnableUpgradeable,
    UUPSUpgradeable
{
    // 状态变量
    uint256 private _auctionIdCounter;
    mapping(uint256 => address) public auctions; // auctionId => auction address
    mapping(address => uint256[]) public userAuctions; // user => auction IDs
    mapping(address => bool) public authorizedNFTs; // 授权的 NFT 合约
    mapping(address => bool) public authorizedTokens; // 授权的 ERC20 代币
    
    // 价格预言机
    IPriceOracle public priceOracle;
    
    // 费用设置
    uint256 public platformFee; // 平台费用（基点）
    uint256 public constant MAX_PLATFORM_FEE = 1000; // 10%
    address public feeRecipient;
    
    // 版本信息
    string public constant VERSION = "1.0.0";
    
    // 事件
    event AuctionCreated(
        uint256 indexed auctionId,
        address indexed auction,
        address indexed seller,
        address nftContract,
        uint256 tokenId,
        uint256 startTime,
        uint256 endTime
    );
    
    event NFTContractAuthorized(address indexed nftContract, bool authorized);
    event TokenAuthorized(address indexed token, bool authorized);
    event PlatformFeeUpdated(uint256 oldFee, uint256 newFee);
    event FeeRecipientUpdated(address indexed oldRecipient, address indexed newRecipient);
    event PriceOracleUpdated(address indexed oldOracle, address indexed newOracle);
    event ContractUpgraded(address indexed newImplementation);
    
    // 修饰符
    modifier onlyAuthorizedNFT(address nftContract) {
        require(authorizedNFTs[nftContract], "NFT contract not authorized");
        _;
    }
    
    modifier onlyAuthorizedToken(address token) {
        require(authorizedTokens[token] || token == address(0), "Token not authorized");
        _;
    }
    
    modifier validFee(uint256 fee) {
        require(fee <= MAX_PLATFORM_FEE, "Fee too high");
        _;
    }
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }
    
    /**
     * @dev 初始化函数
     * @param _priceOracle 价格预言机地址
     * @param _feeRecipient 费用接收者地址
     * @param _platformFee 平台费用（基点）
     * @param _owner 合约所有者
     */
    function initialize(
        address _priceOracle,
        address _feeRecipient,
        uint256 _platformFee,
        address _owner
    ) public initializer {
        require(_priceOracle != address(0), "Invalid price oracle");
        require(_feeRecipient != address(0), "Invalid fee recipient");
        require(_owner != address(0), "Invalid owner");
        require(_platformFee <= MAX_PLATFORM_FEE, "Fee too high");
        
        __Ownable_init(_owner);
        __UUPSUpgradeable_init();
        
        priceOracle = IPriceOracle(_priceOracle);
        feeRecipient = _feeRecipient;
        platformFee = _platformFee;
    }
    
    /**
     * @dev 创建拍卖
     * @param nftContract NFT 合约地址
     * @param tokenId NFT token ID
     * @param startTime 开始时间
     * @param endTime 结束时间
     * @param reservePrice 保留价格（美元）
     * @param reserveToken 保留价格代币类型
     */
    function createAuction(
        address nftContract,
        uint256 tokenId,
        uint256 startTime,
        uint256 endTime,
        uint256 reservePrice,
        address reserveToken
    ) external onlyAuthorizedNFT(nftContract) onlyAuthorizedToken(reserveToken) returns (address auction) {
        require(nftContract != address(0), "Invalid NFT contract");
        require(endTime > startTime, "Invalid time range");
        require(startTime >= block.timestamp, "Start time in past");
        require(reservePrice > 0, "Invalid reserve price");
        
        // 检查 NFT 所有权
        require(
            IERC721(nftContract).ownerOf(tokenId) == msg.sender,
            "Not NFT owner"
        );
        
        // 检查 NFT 授权
        require(
            IERC721(nftContract).isApprovedForAll(msg.sender, address(this)) ||
            IERC721(nftContract).getApproved(tokenId) == address(this),
            "NFT not approved"
        );
        
        // 转移 NFT 到工厂合约
        SafeERC721.safeTransferFrom(IERC721(nftContract), msg.sender, address(this), tokenId);
        
        // 创建拍卖合约
        _auctionIdCounter++;
        uint256 auctionId = _auctionIdCounter;
        
        // 部署新的可升级拍卖合约
        UpgradeableAuction newAuction = new UpgradeableAuction();
        newAuction.initialize(
            nftContract,
            tokenId,
            msg.sender,
            startTime,
            endTime,
            reservePrice,
            reserveToken,
            address(priceOracle),
            address(this) // 工厂合约作为拍卖合约的所有者
        );
        
        auction = address(newAuction);
        
        // 转移 NFT 到拍卖合约
        SafeERC721.safeTransferFrom(IERC721(nftContract), address(this), auction, tokenId);
        
        // 记录拍卖信息
        auctions[auctionId] = auction;
        userAuctions[msg.sender].push(auctionId);
        
        emit AuctionCreated(
            auctionId,
            auction,
            msg.sender,
            nftContract,
            tokenId,
            startTime,
            endTime
        );
        
        return auction;
    }
    
    /**
     * @dev 批量创建拍卖
     * @param nftContract NFT 合约地址
     * @param tokenIds NFT token IDs
     * @param startTime 开始时间
     * @param endTime 结束时间
     * @param reservePrice 保留价格（美元）
     * @param reserveToken 保留价格代币类型
     */
    function batchCreateAuction(
        address nftContract,
        uint256[] calldata tokenIds,
        uint256 startTime,
        uint256 endTime,
        uint256 reservePrice,
        address reserveToken
    ) external onlyAuthorizedNFT(nftContract) onlyAuthorizedToken(reserveToken) returns (address[] memory auctionAddresses) {
        require(tokenIds.length > 0, "Empty token IDs");
        require(tokenIds.length <= 50, "Too many tokens"); // 限制批量数量
        
        auctionAddresses = new address[](tokenIds.length);
        
        for (uint256 i = 0; i < tokenIds.length; i++) {
            // 内联创建拍卖逻辑
            require(nftContract != address(0), "Invalid NFT contract");
            require(endTime > startTime, "Invalid time range");
            require(startTime >= block.timestamp, "Start time in past");
            require(reservePrice > 0, "Invalid reserve price");
            
            // 检查 NFT 所有权
            require(
                IERC721(nftContract).ownerOf(tokenIds[i]) == msg.sender,
                "Not NFT owner"
            );
            
            // 检查 NFT 授权
            require(
                IERC721(nftContract).isApprovedForAll(msg.sender, address(this)) ||
                IERC721(nftContract).getApproved(tokenIds[i]) == address(this),
                "NFT not approved"
            );
            
            // 转移 NFT 到工厂合约
            SafeERC721.safeTransferFrom(IERC721(nftContract), msg.sender, address(this), tokenIds[i]);
            
            // 创建拍卖合约
            _auctionIdCounter++;
            uint256 auctionId = _auctionIdCounter;
            
            // 部署新的可升级拍卖合约
            UpgradeableAuction newAuction = new UpgradeableAuction();
            newAuction.initialize(
                nftContract,
                tokenIds[i],
                msg.sender,
                startTime,
                endTime,
                reservePrice,
                reserveToken,
                address(priceOracle),
                address(this) // 工厂合约作为拍卖合约的所有者
            );
            
            address auction = address(newAuction);
            
            // 转移 NFT 到拍卖合约
            SafeERC721.safeTransferFrom(IERC721(nftContract), address(this), auction, tokenIds[i]);
            
            // 记录拍卖信息
            auctions[auctionId] = auction;
            userAuctions[msg.sender].push(auctionId);
            
            auctionAddresses[i] = auction;
            
            emit AuctionCreated(
                auctionId,
                auction,
                msg.sender,
                nftContract,
                tokenIds[i],
                startTime,
                endTime
            );
        }
        
        return auctionAddresses;
    }
    
    /**
     * @dev 授权 NFT 合约
     * @param nftContract NFT 合约地址
     * @param authorized 是否授权
     */
    function setAuthorizedNFT(address nftContract, bool authorized) external onlyOwner {
        require(nftContract != address(0), "Invalid NFT contract");
        authorizedNFTs[nftContract] = authorized;
        emit NFTContractAuthorized(nftContract, authorized);
    }
    
    /**
     * @dev 授权 ERC20 代币
     * @param token ERC20 代币地址
     * @param authorized 是否授权
     */
    function setAuthorizedToken(address token, bool authorized) external onlyOwner {
        require(token != address(0), "Invalid token");
        authorizedTokens[token] = authorized;
        emit TokenAuthorized(token, authorized);
    }
    
    /**
     * @dev 设置平台费用
     * @param fee 费用（基点，10000 = 100%）
     */
    function setPlatformFee(uint256 fee) external onlyOwner validFee(fee) {
        uint256 oldFee = platformFee;
        platformFee = fee;
        emit PlatformFeeUpdated(oldFee, fee);
    }
    
    /**
     * @dev 设置费用接收者
     * @param recipient 费用接收者地址
     */
    function setFeeRecipient(address recipient) external onlyOwner {
        require(recipient != address(0), "Invalid recipient");
        address oldRecipient = feeRecipient;
        feeRecipient = recipient;
        emit FeeRecipientUpdated(oldRecipient, recipient);
    }
    
    /**
     * @dev 设置价格预言机
     * @param oracle 价格预言机地址
     */
    function setPriceOracle(address oracle) external onlyOwner {
        require(oracle != address(0), "Invalid oracle");
        address oldOracle = address(priceOracle);
        priceOracle = IPriceOracle(oracle);
        emit PriceOracleUpdated(oldOracle, oracle);
    }
    
    /**
     * @dev 获取用户的所有拍卖
     * @param user 用户地址
     * @return auctionIds 拍卖 ID 数组
     */
    function getUserAuctions(address user) external view returns (uint256[] memory auctionIds) {
        return userAuctions[user];
    }
    
    /**
     * @dev 获取拍卖地址
     * @param auctionId 拍卖 ID
     * @return auction 拍卖合约地址
     */
    function getAuction(uint256 auctionId) external view returns (address auction) {
        return auctions[auctionId];
    }
    
    /**
     * @dev 获取总拍卖数量
     * @return count 拍卖总数
     */
    function getTotalAuctions() external view returns (uint256 count) {
        return _auctionIdCounter;
    }
    
    /**
     * @dev 检查 NFT 合约是否授权
     * @param nftContract NFT 合约地址
     * @return authorized 是否授权
     */
    function isNFTAuthorized(address nftContract) external view returns (bool authorized) {
        return authorizedNFTs[nftContract];
    }
    
    /**
     * @dev 检查代币是否授权
     * @param token 代币地址
     * @return authorized 是否授权
     */
    function isTokenAuthorized(address token) external view returns (bool authorized) {
        return authorizedTokens[token] || token == address(0);
    }
    
    /**
     * @dev 获取平台费用
     * @return fee 平台费用（基点）
     */
    function getPlatformFee() external view returns (uint256 fee) {
        return platformFee;
    }
    
    /**
     * @dev 计算平台费用
     * @param amount 金额
     * @return fee 平台费用
     */
    function calculatePlatformFee(uint256 amount) external view returns (uint256 fee) {
        return (amount * platformFee) / 10000;
    }
    
    /**
     * @dev 获取合约版本
     */
    function getVersion() external pure returns (string memory) {
        return VERSION;
    }
    
    /**
     * @dev 紧急提取 NFT（仅限所有者）
     * @param nftContract NFT 合约地址
     * @param tokenId NFT token ID
     * @param to 接收者地址
     */
    function emergencyWithdrawNFT(
        address nftContract,
        uint256 tokenId,
        address to
    ) external onlyOwner {
        require(to != address(0), "Invalid recipient");
        require(
            IERC721(nftContract).ownerOf(tokenId) == address(this),
            "NFT not in factory"
        );
        
        SafeERC721.safeTransferFrom(IERC721(nftContract), address(this), to, tokenId);
    }
    
    /**
     * @dev 授权升级（仅限所有者）
     * @param newImplementation 新的实现合约地址
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {
        emit ContractUpgraded(newImplementation);
    }
}
