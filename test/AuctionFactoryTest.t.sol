// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "forge-std/Test.sol";
import "../src/AuctionFactory.sol";
import "../src/NFTMarketplace.sol";
import "../test/AuctionTest.t.sol"; // 导入 Mock 合约

contract AuctionFactoryTest is Test {
    NFTMarketplace public nftMarketplace;
    MockERC20 public mockToken;
    MockPriceOracle public priceOracle;
    AuctionFactory public auctionFactory;
    
    address public owner;
    address public seller;
    address public bidder1;
    address public feeRecipient;
    
    uint256 public constant NFT_TOKEN_ID = 1;
    uint256 public constant RESERVE_PRICE = 100 * 10**8; // $100
    uint256 public constant AUCTION_DURATION = 7 days;
    uint256 public constant PLATFORM_FEE = 250; // 2.5%
    
    function setUp() public {
        owner = address(this);
        seller = makeAddr("seller");
        bidder1 = makeAddr("bidder1");
        feeRecipient = makeAddr("feeRecipient");
        
        // 部署合约
        nftMarketplace = new NFTMarketplace();
        mockToken = new MockERC20("Mock Token", "MTK");
        priceOracle = new MockPriceOracle();
        
        auctionFactory = new AuctionFactory(
            address(priceOracle),
            feeRecipient
        );
        
        // 设置平台费用
        auctionFactory.setPlatformFee(PLATFORM_FEE);
        
        // 授权 NFT 合约和代币
        auctionFactory.setAuthorizedNFT(address(nftMarketplace), true);
        auctionFactory.setAuthorizedToken(address(mockToken), true);
        
        // 铸造 NFT 给卖家
        nftMarketplace.mintNFT(seller, "https://example.com/token/1");
        
        // 给买家分配代币和 ETH
        mockToken.mint(bidder1, 10000 * 10**18);
        vm.deal(bidder1, 10 ether);
        
        // 卖家授权 NFT 给工厂合约
        vm.prank(seller);
        nftMarketplace.setApprovalForAll(address(auctionFactory), true);
    }
    
    function testCreateAuction() public {
        uint256 startTime = block.timestamp;
        uint256 endTime = startTime + AUCTION_DURATION;
        
        vm.prank(seller);
        address auctionAddress = auctionFactory.createAuction(
            address(nftMarketplace),
            NFT_TOKEN_ID,
            startTime,
            endTime,
            RESERVE_PRICE,
            address(0) // ETH
        );
        
        assertTrue(auctionAddress != address(0));
        
        // 检查拍卖信息
        Auction auction = Auction(payable(auctionAddress));
        Auction.AuctionInfo memory info = auction.getAuctionInfo();
        
        assertEq(info.nftContract, address(nftMarketplace));
        assertEq(info.tokenId, NFT_TOKEN_ID);
        assertEq(info.seller, seller);
        assertEq(info.reservePrice, RESERVE_PRICE);
        
        // 检查 NFT 所有权转移
        assertEq(nftMarketplace.ownerOf(NFT_TOKEN_ID), auctionAddress);
        
        // 检查工厂合约记录
        assertEq(auctionFactory.getTotalAuctions(), 1);
        assertEq(auctionFactory.getAuction(1), auctionAddress);
    }
    
    function testBatchCreateAuction() public {
        // 铸造更多 NFT
        nftMarketplace.mintNFT(seller, "https://example.com/token/2");
        nftMarketplace.mintNFT(seller, "https://example.com/token/3");
        
        uint256[] memory tokenIds = new uint256[](3);
        tokenIds[0] = 1;
        tokenIds[1] = 2;
        tokenIds[2] = 3;
        
        uint256 startTime = block.timestamp;
        uint256 endTime = startTime + AUCTION_DURATION;
        
        vm.prank(seller);
        address[] memory auctionAddresses = auctionFactory.batchCreateAuction(
            address(nftMarketplace),
            tokenIds,
            startTime,
            endTime,
            RESERVE_PRICE,
            address(0)
        );
        
        assertEq(auctionAddresses.length, 3);
        assertEq(auctionFactory.getTotalAuctions(), 3);
        
        // 检查所有 NFT 都已转移
        for (uint256 i = 0; i < auctionAddresses.length; i++) {
            assertEq(nftMarketplace.ownerOf(tokenIds[i]), auctionAddresses[i]);
        }
    }
    
    function testUnauthorizedNFT() public {
        NFTMarketplace unauthorizedNFT = new NFTMarketplace();
        unauthorizedNFT.mintNFT(seller, "https://example.com/token/1");
        
        vm.prank(seller);
        unauthorizedNFT.setApprovalForAll(address(auctionFactory), true);
        
        vm.prank(seller);
        vm.expectRevert("NFT contract not authorized");
        auctionFactory.createAuction(
            address(unauthorizedNFT),
            1,
            block.timestamp,
            block.timestamp + AUCTION_DURATION,
            RESERVE_PRICE,
            address(0)
        );
    }
    
    function testUnauthorizedToken() public {
        MockERC20 unauthorizedToken = new MockERC20("Unauthorized Token", "UTK");
        
        vm.prank(seller);
        vm.expectRevert("Token not authorized");
        auctionFactory.createAuction(
            address(nftMarketplace),
            NFT_TOKEN_ID,
            block.timestamp,
            block.timestamp + AUCTION_DURATION,
            RESERVE_PRICE,
            address(unauthorizedToken)
        );
    }
    
    function testSetAuthorizedNFT() public {
        NFTMarketplace newNFT = new NFTMarketplace();
        
        // 初始状态应该是未授权
        assertFalse(auctionFactory.isNFTAuthorized(address(newNFT)));
        
        // 授权 NFT
        auctionFactory.setAuthorizedNFT(address(newNFT), true);
        assertTrue(auctionFactory.isNFTAuthorized(address(newNFT)));
        
        // 取消授权
        auctionFactory.setAuthorizedNFT(address(newNFT), false);
        assertFalse(auctionFactory.isNFTAuthorized(address(newNFT)));
    }
    
    function testSetAuthorizedToken() public {
        MockERC20 newToken = new MockERC20("New Token", "NTK");
        
        // 初始状态应该是未授权
        assertFalse(auctionFactory.isTokenAuthorized(address(newToken)));
        
        // 授权代币
        auctionFactory.setAuthorizedToken(address(newToken), true);
        assertTrue(auctionFactory.isTokenAuthorized(address(newToken)));
        
        // 取消授权
        auctionFactory.setAuthorizedToken(address(newToken), false);
        assertFalse(auctionFactory.isTokenAuthorized(address(newToken)));
    }
    
    function testSetPlatformFee() public {
        uint256 newFee = 500; // 5%
        
        auctionFactory.setPlatformFee(newFee);
        assertEq(auctionFactory.getPlatformFee(), newFee);
        
        // 测试费用计算
        uint256 amount = 1000;
        uint256 expectedFee = (amount * newFee) / 10000;
        assertEq(auctionFactory.calculatePlatformFee(amount), expectedFee);
    }
    
    function testSetPlatformFeeTooHigh() public {
        uint256 tooHighFee = 1500; // 15%
        
        vm.expectRevert("Fee too high");
        auctionFactory.setPlatformFee(tooHighFee);
    }
    
    function testSetFeeRecipient() public {
        address newRecipient = makeAddr("newRecipient");
        
        auctionFactory.setFeeRecipient(newRecipient);
        assertEq(auctionFactory.feeRecipient(), newRecipient);
    }
    
    function testSetPriceOracle() public {
        MockPriceOracle newOracle = new MockPriceOracle();
        
        auctionFactory.setPriceOracle(address(newOracle));
        assertEq(address(auctionFactory.priceOracle()), address(newOracle));
    }
    
    function testGetUserAuctions() public {
        // 创建拍卖
        vm.prank(seller);
        auctionFactory.createAuction(
            address(nftMarketplace),
            NFT_TOKEN_ID,
            block.timestamp,
            block.timestamp + AUCTION_DURATION,
            RESERVE_PRICE,
            address(0)
        );
        
        uint256[] memory userAuctions = auctionFactory.getUserAuctions(seller);
        assertEq(userAuctions.length, 1);
        assertEq(userAuctions[0], 1);
    }
    
    function testEmergencyWithdrawNFT() public {
        // 创建拍卖
        vm.prank(seller);
        address auctionAddress = auctionFactory.createAuction(
            address(nftMarketplace),
            NFT_TOKEN_ID,
            block.timestamp,
            block.timestamp + AUCTION_DURATION,
            RESERVE_PRICE,
            address(0)
        );
        
        // 模拟 NFT 在工厂合约中（紧急情况）
        vm.prank(auctionAddress);
        nftMarketplace.transferFrom(auctionAddress, address(auctionFactory), NFT_TOKEN_ID);
        
        address emergencyRecipient = makeAddr("emergencyRecipient");
        
        auctionFactory.emergencyWithdrawNFT(
            address(nftMarketplace),
            NFT_TOKEN_ID,
            emergencyRecipient
        );
        
        assertEq(nftMarketplace.ownerOf(NFT_TOKEN_ID), emergencyRecipient);
    }
    
    function testOnlyOwnerCanSetAuthorizedNFT() public {
        vm.prank(seller);
        vm.expectRevert();
        auctionFactory.setAuthorizedNFT(address(nftMarketplace), true);
    }
    
    function testOnlyOwnerCanSetPlatformFee() public {
        vm.prank(seller);
        vm.expectRevert();
        auctionFactory.setPlatformFee(500);
    }
}
