// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "forge-std/Test.sol";
import "../src/ChainlinkPriceOracle.sol";
import "@chainlink/contracts/tests/MockV3Aggregator.sol";

contract ChainlinkPriceOracleTest is Test {
    ChainlinkPriceOracle public priceOracle;
    MockV3Aggregator public ethPriceFeed;
    MockV3Aggregator public tokenPriceFeed;
    
    address public owner;
    address public token;
    
    function setUp() public {
        owner = address(this);
        token = makeAddr("token");
        
        // 部署 Mock 价格源
        ethPriceFeed = new MockV3Aggregator(8, 2000 * 10**8);
        tokenPriceFeed = new MockV3Aggregator(8, 1 * 10**8);
        
        // 部署价格预言机
        priceOracle = new ChainlinkPriceOracle();
        
        // 添加价格源
        priceOracle.addPriceFeed(address(0), address(ethPriceFeed));
        priceOracle.addPriceFeed(token, address(tokenPriceFeed));
    }
    
    function testGetETHPrice() public {
        uint256 ethPrice = priceOracle.getETHPrice();
        assertEq(ethPrice, 2000 * 10**8);
    }
    
    function testGetTokenPrice() public {
        uint256 tokenPrice = priceOracle.getTokenPrice(token);
        assertEq(tokenPrice, 1 * 10**8);
    }
    
    function testGetTokenToETHPrice() public {
        uint256 tokenToETHPrice = priceOracle.getTokenToETHPrice(token);
        // 1 TOKEN = $1, 1 ETH = $2000, 所以 1 TOKEN = 0.0005 ETH
        uint256 expectedPrice = (1 * 10**8 * 1e18) / (2000 * 10**8);
        assertEq(tokenToETHPrice, expectedPrice);
    }
    
    function testGetTokenUSDValue() public {
        uint256 amount = 100 * 10**18; // 100 tokens
        uint256 usdValue = priceOracle.getTokenUSDValue(token, amount);
        assertEq(usdValue, 100 * 10**8); // $100
    }
    
    function testGetETHUSDValue() public {
        uint256 amount = 0.1 ether; // 0.1 ETH
        uint256 usdValue = priceOracle.getETHUSDValue(amount);
        assertEq(usdValue, 200 * 10**8); // $200
    }
    
    function testCompareBids() public {
        uint256 tokenAmount = 200 * 10**18; // 200 tokens = $200
        uint256 ethAmount = 0.1 ether; // 0.1 ETH = $200
        
        int256 comparison = priceOracle.compareBids(
            token,
            tokenAmount,
            address(0),
            ethAmount
        );
        assertEq(comparison, 0); // 相等
        
        // 测试不同的出价
        uint256 higherTokenAmount = 300 * 10**18; // 300 tokens = $300
        comparison = priceOracle.compareBids(
            token,
            higherTokenAmount,
            address(0),
            ethAmount
        );
        assertEq(comparison, 1); // 第一个更高
        
        uint256 lowerTokenAmount = 100 * 10**18; // 100 tokens = $100
        comparison = priceOracle.compareBids(
            token,
            lowerTokenAmount,
            address(0),
            ethAmount
        );
        assertEq(comparison, -1); // 第一个更低
    }
    
    function testAddPriceFeed() public {
        address newToken = makeAddr("newToken");
        MockV3Aggregator newPriceFeed = new MockV3Aggregator(8, 5 * 10**8);
        
        priceOracle.addPriceFeed(newToken, address(newPriceFeed));
        
        assertTrue(priceOracle.isTokenSupported(newToken));
        assertEq(priceOracle.getTokenPrice(newToken), 5 * 10**8);
    }
    
    function testRemovePriceFeed() public {
        priceOracle.removePriceFeed(token);
        
        assertFalse(priceOracle.isTokenSupported(token));
        
        vm.expectRevert("Token not supported");
        priceOracle.getTokenPrice(token);
    }
    
    function testGetSupportedTokens() public {
        address[] memory supportedTokens = priceOracle.getSupportedTokens();
        assertEq(supportedTokens.length, 2); // ETH + token
        assertEq(supportedTokens[0], address(0));
        assertEq(supportedTokens[1], token);
    }
    
    function testGetPriceFeedInfo() public {
        (
            address priceFeed,
            uint8 decimals,
            string memory description
        ) = priceOracle.getPriceFeedInfo(token);
        
        assertEq(priceFeed, address(tokenPriceFeed));
        assertEq(decimals, 8);
        // MockV3Aggregator的描述是"v0.8/tests/MockV3Aggregator.sol"
        assertEq(description, "v0.8/tests/MockV3Aggregator.sol");
    }
    
    function testOnlyOwnerCanAddPriceFeed() public {
        address newToken = makeAddr("newToken");
        MockV3Aggregator newPriceFeed = new MockV3Aggregator(8, 1 * 10**8);
        
        vm.prank(makeAddr("nonOwner"));
        vm.expectRevert();
        priceOracle.addPriceFeed(newToken, address(newPriceFeed));
    }
    
    function testOnlyOwnerCanRemovePriceFeed() public {
        vm.prank(makeAddr("nonOwner"));
        vm.expectRevert();
        priceOracle.removePriceFeed(token);
    }
    
    function testCannotRemoveETHSupport() public {
        vm.expectRevert("Cannot remove ETH support");
        priceOracle.removePriceFeed(address(0));
    }
    
    function testInvalidPriceData() public {
        // 设置无效的价格数据
        ethPriceFeed.updateRoundData(1, 0, block.timestamp, block.timestamp);
        
        vm.expectRevert("Invalid price data");
        priceOracle.getETHPrice();
    }
    
    function testPriceFeedNotSet() public {
        address unsupportedToken = makeAddr("unsupportedToken");
        
        vm.expectRevert("Token not supported");
        priceOracle.getTokenPrice(unsupportedToken);
    }
    
    function testUpdatePriceFeed() public {
        // 更新价格
        ethPriceFeed.updateRoundData(2, 2500 * 10**8, block.timestamp, block.timestamp);
        
        uint256 newEthPrice = priceOracle.getETHPrice();
        assertEq(newEthPrice, 2500 * 10**8);
    }
}
