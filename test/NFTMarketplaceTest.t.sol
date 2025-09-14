// SPDX-License-Identifier: MIT
pragma solidity ^0.8.22;

import "forge-std/Test.sol";
import "../src/NFTMarketplace.sol";

contract NFTMarketplaceTest is Test {
    NFTMarketplace public nftMarketplace;
    address public owner;
    address public user1;
    address public user2;
    
    function setUp() public {
        owner = address(this);
        user1 = makeAddr("user1");
        user2 = makeAddr("user2");
        
        nftMarketplace = new NFTMarketplace();
    }
    
    function testMintNFT() public {
        string memory tokenURI = "https://example.com/token/1";
        
        vm.prank(owner);
        uint256 tokenId = nftMarketplace.mintNFT(user1, tokenURI);
        
        assertEq(tokenId, 1);
        assertEq(nftMarketplace.ownerOf(tokenId), user1);
        assertEq(nftMarketplace.tokenURI(tokenId), tokenURI);
        assertEq(nftMarketplace.totalSupply(), 1);
    }
    
    function testBatchMintNFT() public {
        string[] memory tokenURIs = new string[](3);
        tokenURIs[0] = "https://example.com/token/1";
        tokenURIs[1] = "https://example.com/token/2";
        tokenURIs[2] = "https://example.com/token/3";
        
        vm.prank(owner);
        uint256[] memory tokenIds = nftMarketplace.batchMintNFT(user1, tokenURIs);
        
        assertEq(tokenIds.length, 3);
        assertEq(tokenIds[0], 1);
        assertEq(tokenIds[1], 2);
        assertEq(tokenIds[2], 3);
        assertEq(nftMarketplace.totalSupply(), 3);
        
        for (uint256 i = 0; i < tokenIds.length; i++) {
            assertEq(nftMarketplace.ownerOf(tokenIds[i]), user1);
            assertEq(nftMarketplace.tokenURI(tokenIds[i]), tokenURIs[i]);
        }
    }
    
    function testBurnNFT() public {
        string memory tokenURI = "https://example.com/token/1";
        
        vm.prank(owner);
        uint256 tokenId = nftMarketplace.mintNFT(user1, tokenURI);
        
        vm.prank(user1);
        nftMarketplace.burnNFT(tokenId);
        
        vm.expectRevert();
        nftMarketplace.ownerOf(tokenId);
    }
    
    function testOnlyOwnerCanMint() public {
        string memory tokenURI = "https://example.com/token/1";
        
        vm.prank(user1);
        vm.expectRevert();
        nftMarketplace.mintNFT(user2, tokenURI);
    }
    
    function testGetCurrentTokenId() public {
        assertEq(nftMarketplace.getCurrentTokenId(), 0);
        
        vm.prank(owner);
        nftMarketplace.mintNFT(user1, "https://example.com/token/1");
        
        assertEq(nftMarketplace.getCurrentTokenId(), 1);
    }
}
