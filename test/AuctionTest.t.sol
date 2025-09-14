// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "forge-std/Test.sol";
import "../src/Auction.sol";
import "../src/NFTMarketplace.sol";
import "../src/ChainlinkPriceOracle.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

// Mock ERC20 代币用于测试
contract MockERC20 is ERC20 {
    constructor(string memory name, string memory symbol) ERC20(name, symbol) {
        _mint(msg.sender, 1000000 * 10**18);
    }
    
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

// Mock 价格预言机用于测试
contract MockPriceOracle {
    mapping(address => uint256) public prices;
    
    constructor() {
        // 设置默认价格
        prices[address(0)] = 2000 * 10**8; // ETH: $2000
        prices[address(1)] = 1 * 10**8;    // Mock Token: $1
    }
    
    function setPrice(address token, uint256 price) external {
        prices[token] = price;
    }
    
    function getETHPrice() external view returns (uint256) {
        return prices[address(0)];
    }
    
    function getTokenPrice(address token) external view returns (uint256) {
        return prices[token];
    }
    
    function getTokenToETHPrice(address token) external view returns (uint256) {
        if (token == address(0)) return 1e18;
        return (prices[token] * 1e18) / prices[address(0)];
    }
    
    function getTokenUSDValue(address token, uint256 amount) external view returns (uint256) {
        return (amount * prices[token]) / 1e18;
    }
    
    function getETHUSDValue(uint256 amount) external view returns (uint256) {
        return (amount * prices[address(0)]) / 1e18;
    }
    
    function compareBids(
        address token1,
        uint256 amount1,
        address token2,
        uint256 amount2
    ) external view returns (int256) {
        uint256 value1 = this.getTokenUSDValue(token1, amount1);
        uint256 value2 = this.getTokenUSDValue(token2, amount2);
        
        if (value1 < value2) return -1;
        if (value1 == value2) return 0;
        return 1;
    }
}

contract AuctionTest is Test {
    NFTMarketplace public nftMarketplace;
    MockERC20 public mockToken;
    MockPriceOracle public priceOracle;
    Auction public auction;
    
    address public owner;
    address public seller;
    address public bidder1;
    address public bidder2;
    
    uint256 public constant NFT_TOKEN_ID = 1;
    uint256 public constant RESERVE_PRICE = 100 * 10**8; // $100
    uint256 public constant AUCTION_DURATION = 7 days;
    
    function setUp() public {
        owner = address(this);
        seller = makeAddr("seller");
        bidder1 = makeAddr("bidder1");
        bidder2 = makeAddr("bidder2");
        
        // 部署合约
        nftMarketplace = new NFTMarketplace();
        mockToken = new MockERC20("Mock Token", "MTK");
        priceOracle = new MockPriceOracle();
        
        // 铸造 NFT 给卖家
        nftMarketplace.mintNFT(seller, "https://example.com/token/1");
        
        // 给买家分配代币
        mockToken.mint(bidder1, 10000 * 10**18);
        mockToken.mint(bidder2, 10000 * 10**18);
        
        // 给买家分配 ETH
        vm.deal(bidder1, 10 ether);
        vm.deal(bidder2, 10 ether);
        
        // 卖家授权 NFT
        vm.prank(seller);
        nftMarketplace.approve(address(this), NFT_TOKEN_ID);
        
        // 转移 NFT 到测试合约
        nftMarketplace.transferFrom(seller, address(this), NFT_TOKEN_ID);
        
        // 创建拍卖
        uint256 startTime = block.timestamp;
        uint256 endTime = startTime + AUCTION_DURATION;
        
        auction = new Auction(
            address(nftMarketplace),
            NFT_TOKEN_ID,
            seller,
            startTime,
            endTime,
            RESERVE_PRICE,
            address(0), // ETH 作为保留价格代币
            address(priceOracle)
        );
        
        // 转移 NFT 到拍卖合约
        nftMarketplace.transferFrom(address(this), address(auction), NFT_TOKEN_ID);
    }
    
    function testAuctionCreation() public {
        Auction.AuctionInfo memory info = auction.getAuctionInfo();
        
        assertEq(info.nftContract, address(nftMarketplace));
        assertEq(info.tokenId, NFT_TOKEN_ID);
        assertEq(info.seller, seller);
        assertEq(info.reservePrice, RESERVE_PRICE);
        assertEq(uint256(info.status), uint256(Auction.AuctionStatus.Active));
    }
    
    function testBidWithETH() public {
        uint256 bidAmount = 0.1 ether; // 约 $200 (ETH = $2000)
        
        vm.prank(bidder1);
        auction.bidWithETH{value: bidAmount}();
        
        Auction.AuctionInfo memory info = auction.getAuctionInfo();
        assertEq(info.highestBidder, bidder1);
        assertEq(info.highestBid, bidAmount);
        assertEq(info.highestBidToken, address(0));
    }
    
    function testBidWithERC20() public {
        uint256 bidAmount = 200 * 10**18; // $200
        
        // 给bidder1一些代币
        mockToken.mint(bidder1, bidAmount);
        
        // 先approve，再出价
        vm.prank(bidder1);
        mockToken.approve(address(auction), bidAmount);
        
        vm.prank(bidder1);
        auction.bidWithERC20(address(mockToken), bidAmount);
        
        Auction.AuctionInfo memory info = auction.getAuctionInfo();
        assertEq(info.highestBidder, bidder1);
        assertEq(info.highestBid, bidAmount);
        assertEq(info.highestBidToken, address(mockToken));
    }
    
    function testBidTooLow() public {
        uint256 bidAmount = 0.01 ether; // 约 $20，低于保留价格
        
        vm.prank(bidder1);
        vm.expectRevert("Bid below reserve price");
        auction.bidWithETH{value: bidAmount}();
    }
    
    function testHigherBidReplacesLower() public {
        uint256 firstBid = 0.1 ether;
        uint256 secondBid = 0.2 ether;
        
        // 第一个出价
        vm.prank(bidder1);
        auction.bidWithETH{value: firstBid}();
        
        // 第二个出价
        vm.prank(bidder2);
        auction.bidWithETH{value: secondBid}();
        
        Auction.AuctionInfo memory info = auction.getAuctionInfo();
        assertEq(info.highestBidder, bidder2);
        assertEq(info.highestBid, secondBid);
        
        // 检查第一个出价者是否收到退款
        assertEq(bidder1.balance, 10 ether);
    }
    
    function testEndAuction() public {
        uint256 bidAmount = 0.1 ether;
        
        // 出价
        vm.prank(bidder1);
        auction.bidWithETH{value: bidAmount}();
        
        // 时间推进到拍卖结束
        vm.warp(block.timestamp + AUCTION_DURATION + 1);
        
        // 结束拍卖
        auction.endAuction();
        
        Auction.AuctionInfo memory info = auction.getAuctionInfo();
        assertEq(uint256(info.status), uint256(Auction.AuctionStatus.Ended));
        assertEq(nftMarketplace.ownerOf(NFT_TOKEN_ID), bidder1);
    }
    
    function testCancelAuction() public {
        uint256 bidAmount = 0.1 ether;
        
        // 出价
        vm.prank(bidder1);
        auction.bidWithETH{value: bidAmount}();
        
        // 卖家取消拍卖
        vm.prank(seller);
        auction.cancelAuction();
        
        Auction.AuctionInfo memory info = auction.getAuctionInfo();
        assertEq(uint256(info.status), uint256(Auction.AuctionStatus.Cancelled));
        assertEq(nftMarketplace.ownerOf(NFT_TOKEN_ID), seller);
        
        // 检查出价者是否收到退款
        assertEq(bidder1.balance, 10 ether);
    }
    
    function testOnlySellerCanCancel() public {
        vm.prank(bidder1);
        vm.expectRevert("Only seller");
        auction.cancelAuction();
    }
    
    function testWithdrawFundsAfterCancellation() public {
        uint256 bidAmount = 0.1 ether;
        uint256 initialBalance = bidder1.balance;
        
        // 出价
        vm.prank(bidder1);
        auction.bidWithETH{value: bidAmount}();
        
        // 卖家取消拍卖（会自动退还所有出价）
        vm.prank(seller);
        auction.cancelAuction();
        
        // 检查出价者是否收到自动退款
        assertEq(bidder1.balance, initialBalance);
    }
    
    function testAuctionNotStarted() public {
        // 创建未来的拍卖
        uint256 futureStartTime = block.timestamp + 1 days;
        uint256 endTime = futureStartTime + AUCTION_DURATION;
        
        Auction futureAuction = new Auction(
            address(nftMarketplace),
            NFT_TOKEN_ID,
            seller,
            futureStartTime,
            endTime,
            RESERVE_PRICE,
            address(0),
            address(priceOracle)
        );
        
        vm.prank(bidder1);
        vm.expectRevert("Auction not started");
        futureAuction.bidWithETH{value: 0.1 ether}();
    }
    
    function testAuctionEnded() public {
        // 时间推进到拍卖结束
        vm.warp(block.timestamp + AUCTION_DURATION + 1);
        
        vm.prank(bidder1);
        vm.expectRevert("Auction ended");
        auction.bidWithETH{value: 0.1 ether}();
    }
}
