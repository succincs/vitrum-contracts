// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/VitrumIdentity.sol";

contract VitrumIdentityTest is Test {
    VitrumIdentity public identity;

    address public owner = address(this);
    address public backendSigner;
    uint256 public backendPrivateKey;

    address public user1 = address(0x1);
    address public user2 = address(0x2);
    address public user3 = address(0x3);

    string public constant TEST_URI = "ipfs://QmTest123";
    string public constant TEST_URI_2 = "ipfs://QmTest456";

    event IdentityMinted(address indexed user, uint256 tokenId, string uri);
    event ScoreClaimed(address indexed user, uint256 score);
    event ReputationSlashed(address indexed user);
    event BackendSignerUpdated(
        address indexed oldSigner,
        address indexed newSigner
    );

    function setUp() public {
        // Generate backend signer keypair
        backendPrivateKey = 0xA11CE;
        backendSigner = vm.addr(backendPrivateKey);

        // Deploy identity contract with backend signer
        identity = new VitrumIdentity(backendSigner);
    }

    // ============ MINT IDENTITY TESTS ============

    function test_MintIdentity_Success() public {
        vm.prank(user1);

        vm.expectEmit(true, false, false, true);
        emit IdentityMinted(user1, 1, TEST_URI);

        identity.mintIdentity(TEST_URI);

        // Verify NFT was minted
        assertEq(identity.ownerOf(1), user1);
        assertEq(identity.tokenURI(1), TEST_URI);
        assertTrue(identity.hasIdentity(user1));
    }

    function test_MintIdentity_MultipleUsers() public {
        // User 1 mints
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // User 2 mints
        vm.prank(user2);
        identity.mintIdentity(TEST_URI_2);

        // User 3 mints
        vm.prank(user3);
        identity.mintIdentity(TEST_URI);

        // Verify all minted correctly with incremental tokenIds
        assertEq(identity.ownerOf(1), user1);
        assertEq(identity.ownerOf(2), user2);
        assertEq(identity.ownerOf(3), user3);

        assertTrue(identity.hasIdentity(user1));
        assertTrue(identity.hasIdentity(user2));
        assertTrue(identity.hasIdentity(user3));
    }

    function test_MintIdentity_RevertIfAlreadyExists() public {
        // First mint succeeds
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // Second mint by same user should fail
        vm.prank(user1);
        vm.expectRevert("Identity already exists");
        identity.mintIdentity(TEST_URI_2);
    }

    function test_MintIdentity_WithEmptyURI() public {
        vm.prank(user1);
        identity.mintIdentity("");

        assertEq(identity.tokenURI(1), "");
        assertTrue(identity.hasIdentity(user1));
    }

    // ============ HAS IDENTITY TESTS ============

    function test_HasIdentity_ReturnsFalseBeforeMint() public {
        assertFalse(identity.hasIdentity(user1));
        assertFalse(identity.hasIdentity(user2));
    }

    function test_HasIdentity_ReturnsTrueAfterMint() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        assertTrue(identity.hasIdentity(user1));
        assertFalse(identity.hasIdentity(user2)); // user2 hasn't minted
    }

    // ============ SOULBOUND TOKEN TESTS ============

    function test_Soulbound_CannotTransferToOtherUser() public {
        // Mint NFT to user1
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // Try to transfer from user1 to user2
        vm.prank(user1);
        vm.expectRevert("Soulbound: non-transferable");
        identity.transferFrom(user1, user2, 1);
    }

    function test_Soulbound_CannotSafeTransferToOtherUser() public {
        // Mint NFT to user1
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // Try to safe transfer from user1 to user2
        vm.prank(user1);
        vm.expectRevert("Soulbound: non-transferable");
        identity.safeTransferFrom(user1, user2, 1);
    }

    function test_Soulbound_CannotApproveAndTransfer() public {
        // Mint NFT to user1
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // User1 approves user2
        vm.prank(user1);
        identity.approve(user2, 1);

        // User2 tries to transfer (should fail even with approval)
        vm.prank(user2);
        vm.expectRevert("Soulbound: non-transferable");
        identity.transferFrom(user1, user2, 1);
    }

    // ============ ERC721 STANDARD TESTS ============

    function test_ERC721_BalanceOf() public {
        assertEq(identity.balanceOf(user1), 0);

        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        assertEq(identity.balanceOf(user1), 1);
    }

    function test_ERC721_Name() public {
        assertEq(identity.name(), "Vitrum Identity");
    }

    function test_ERC721_Symbol() public {
        assertEq(identity.symbol(), "VID");
    }

    function test_ERC721_OwnerOf() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        assertEq(identity.ownerOf(1), user1);
    }

    function test_ERC721_RevertOwnerOfNonexistentToken() public {
        vm.expectRevert();
        identity.ownerOf(999);
    }

    function test_ERC721_TokenURIAfterMint() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        assertEq(identity.tokenURI(1), TEST_URI);
    }

    // ============ EDGE CASE TESTS ============

    function test_EdgeCase_VeryLongURI() public {
        string memory longURI = "ipfs://QmVeryLongHashWithLotsOfCharactersToTestEdgeCasesInTheSmartContractImplementation12345678901234567890";

        vm.prank(user1);
        identity.mintIdentity(longURI);

        assertEq(identity.tokenURI(1), longURI);
    }

    function test_EdgeCase_TokenIdIncrementsCorrectly() public {
        // Mint 5 identities
        for (uint i = 1; i <= 5; i++) {
            address user = address(uint160(i));
            vm.prank(user);
            identity.mintIdentity(TEST_URI);
            assertEq(identity.ownerOf(i), user);
        }
    }

    // ============ FUZZ TESTS ============

    function testFuzz_MintIdentity_DifferentAddresses(address user) public {
        // Skip zero address and contract address
        vm.assume(user != address(0));
        vm.assume(user != address(identity));
        vm.assume(user.code.length == 0); // Not a contract

        vm.prank(user);
        identity.mintIdentity(TEST_URI);

        assertTrue(identity.hasIdentity(user));
        assertEq(identity.ownerOf(1), user);
    }

    function testFuzz_MintIdentity_DifferentURIs(string memory uri) public {
        vm.prank(user1);
        identity.mintIdentity(uri);

        assertEq(identity.tokenURI(1), uri);
        assertTrue(identity.hasIdentity(user1));
    }

    function testFuzz_HasIdentity_RandomAddresses(address user) public {
        // Before any mint, all addresses should return false
        assertFalse(identity.hasIdentity(user));
    }

    // ============ HELPER FUNCTIONS (for Reputation Tests) ============

    function _claimScore(address user, uint256 score) internal {
        uint256 userNonce = identity.nonce(user);
        bytes memory signature = _generateSignature(user, score, userNonce);
        vm.prank(user);
        identity.claimScore(score, userNonce, signature);
    }

    function _generateSignature(
        address user,
        uint256 score,
        uint256 userNonce
    ) internal view returns (bytes memory) {
        bytes32 messageHash = keccak256(
            abi.encodePacked(user, score, userNonce, address(identity))
        );
        bytes32 ethSignedMessageHash = keccak256(
            abi.encodePacked("\x19Ethereum Signed Message:\n32", messageHash)
        );
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(
            backendPrivateKey,
            ethSignedMessageHash
        );
        return abi.encodePacked(r, s, v);
    }

    // ============ CONSTRUCTOR TESTS (Reputation) ============

    function test_Constructor_SetsBackendSigner() public {
        assertEq(identity.backendSigner(), backendSigner);
    }

    function test_Constructor_RevertInvalidSigner() public {
        vm.expectRevert("Invalid signer address");
        new VitrumIdentity(address(0));
    }

    // ============ CLAIM SCORE TESTS ============

    function test_ClaimScore_Success() public {
        // First mint identity
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // Then claim score
        uint256 score = 75;
        uint256 userNonce = identity.nonce(user1);
        bytes memory signature = _generateSignature(user1, score, userNonce);

        vm.prank(user1);
        vm.expectEmit(true, false, false, true);
        emit ScoreClaimed(user1, score);

        identity.claimScore(score, userNonce, signature);

        // Verify score was set
        assertEq(identity.getScore(user1), score);
        assertEq(identity.nonce(user1), userNonce + 1);
        assertGt(identity.lastUpdated(user1), 0);
    }

    function test_ClaimScore_MaxScore() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        _claimScore(user1, 100); // MAX_SCORE

        assertEq(identity.getScore(user1), 100);
    }

    function test_ClaimScore_UpdateExistingScore() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // First claim
        _claimScore(user1, 50);
        assertEq(identity.getScore(user1), 50);

        // Update score
        _claimScore(user1, 80);
        assertEq(identity.getScore(user1), 80);
        assertEq(identity.nonce(user1), 2); // Nonce incremented twice
    }

    function test_ClaimScore_RevertNoIdentity() public {
        uint256 score = 75;
        uint256 userNonce = identity.nonce(user1);
        bytes memory signature = _generateSignature(user1, score, userNonce);

        vm.prank(user1);
        vm.expectRevert("No identity NFT");
        identity.claimScore(score, userNonce, signature);
    }

    function test_ClaimScore_RevertInvalidNonce() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        uint256 score = 75;
        uint256 wrongNonce = 999;
        bytes memory signature = _generateSignature(user1, score, wrongNonce);

        vm.prank(user1);
        vm.expectRevert("Invalid nonce");
        identity.claimScore(score, wrongNonce, signature);
    }

    function test_ClaimScore_RevertScoreExceedsMaximum() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        uint256 score = 101; // > MAX_SCORE (100)
        uint256 userNonce = identity.nonce(user1);
        bytes memory signature = _generateSignature(user1, score, userNonce);

        vm.prank(user1);
        vm.expectRevert("Score exceeds maximum");
        identity.claimScore(score, userNonce, signature);
    }

    function test_ClaimScore_RevertInvalidSignature() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        uint256 score = 75;
        uint256 userNonce = identity.nonce(user1);

        // Generate signature with wrong private key
        uint256 wrongPrivateKey = 0xBADBEEF;
        bytes32 messageHash = keccak256(
            abi.encodePacked(user1, score, userNonce, address(identity))
        );
        bytes32 ethSignedMessageHash = keccak256(
            abi.encodePacked("\x19Ethereum Signed Message:\n32", messageHash)
        );
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(
            wrongPrivateKey,
            ethSignedMessageHash
        );
        bytes memory wrongSignature = abi.encodePacked(r, s, v);

        vm.prank(user1);
        vm.expectRevert("Invalid signature");
        identity.claimScore(score, userNonce, wrongSignature);
    }

    function test_ClaimScore_NonceIncrementsCorrectly() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        assertEq(identity.nonce(user1), 0);

        _claimScore(user1, 50);
        assertEq(identity.nonce(user1), 1);

        _claimScore(user1, 75);
        assertEq(identity.nonce(user1), 2);

        _claimScore(user1, 100);
        assertEq(identity.nonce(user1), 3);
    }

    // ============ GET SCORE TESTS ============

    function test_GetScore_InitiallyZero() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        assertEq(identity.getScore(user1), 0);
    }

    function test_GetScore_AfterClaim() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        _claimScore(user1, 85);

        assertEq(identity.getScore(user1), 85);
    }

    function test_GetScore_UserWithoutIdentity() public {
        // Should return 0 for user without identity
        assertEq(identity.getScore(user1), 0);
    }

    // ============ SLASH TESTS ============

    function test_Slash_Success() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        _claimScore(user1, 100);
        assertEq(identity.getScore(user1), 100);

        // Owner slashes user
        vm.expectEmit(true, false, false, false);
        emit ReputationSlashed(user1);

        identity.slash(user1);

        assertEq(identity.getScore(user1), 0);
        assertGt(identity.lastUpdated(user1), 0);
    }

    function test_Slash_CanClaimAgainAfterSlash() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        _claimScore(user1, 80);
        identity.slash(user1);
        assertEq(identity.getScore(user1), 0);

        // User can claim again after being slashed
        _claimScore(user1, 60);
        assertEq(identity.getScore(user1), 60);
    }

    function test_Slash_RevertNotOwner() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        _claimScore(user1, 100);

        // Non-owner tries to slash
        vm.prank(user2);
        vm.expectRevert();
        identity.slash(user1);
    }

    // ============ UPDATE BACKEND SIGNER TESTS ============

    function test_UpdateBackendSigner_Success() public {
        address newSigner = address(0xBEEF);

        vm.expectEmit(true, true, false, false);
        emit BackendSignerUpdated(backendSigner, newSigner);

        identity.updateBackendSigner(newSigner);

        assertEq(identity.backendSigner(), newSigner);
    }

    function test_UpdateBackendSigner_RevertInvalidAddress() public {
        vm.expectRevert("Invalid signer address");
        identity.updateBackendSigner(address(0));
    }

    function test_UpdateBackendSigner_RevertNotOwner() public {
        address newSigner = address(0xBEEF);

        vm.prank(user1);
        vm.expectRevert();
        identity.updateBackendSigner(newSigner);
    }

    function test_UpdateBackendSigner_OldSignaturesInvalid() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        // Generate signature with old signer
        uint256 score = 75;
        uint256 userNonce = identity.nonce(user1);
        bytes memory oldSignature = _generateSignature(
            user1,
            score,
            userNonce
        );

        // Update signer
        address newSigner = address(0xBEEF);
        identity.updateBackendSigner(newSigner);

        // Old signature should fail
        vm.prank(user1);
        vm.expectRevert("Invalid signature");
        identity.claimScore(score, userNonce, oldSignature);
    }

    // ============ GET NFT DATA TESTS ============

    function test_GetNFTData_WithIdentity() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        _claimScore(user1, 75);

        (
            uint256 tokenId,
            string memory uri,
            uint256 score,
            bool hasNFT
        ) = identity.getNFTData(user1);

        assertEq(tokenId, 1);
        assertEq(uri, TEST_URI);
        assertEq(score, 75);
        assertTrue(hasNFT);
    }

    function test_GetNFTData_WithoutIdentity() public {
        (
            uint256 tokenId,
            string memory uri,
            uint256 score,
            bool hasNFT
        ) = identity.getNFTData(user1);

        assertEq(tokenId, 0);
        assertEq(uri, "");
        assertEq(score, 0);
        assertFalse(hasNFT);
    }

    function test_GetNFTData_MultipleUsers() public {
        // Mint for multiple users
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);
        _claimScore(user1, 85);

        vm.prank(user2);
        identity.mintIdentity(TEST_URI_2);
        _claimScore(user2, 95);

        // Check user1 data
        (uint256 id1, string memory uri1, uint256 score1, bool has1) = identity
            .getNFTData(user1);
        assertEq(id1, 1);
        assertEq(uri1, TEST_URI);
        assertEq(score1, 85);
        assertTrue(has1);

        // Check user2 data
        (uint256 id2, string memory uri2, uint256 score2, bool has2) = identity
            .getNFTData(user2);
        assertEq(id2, 2);
        assertEq(uri2, TEST_URI_2);
        assertEq(score2, 95);
        assertTrue(has2);
    }

    // ============ INTEGRATION TESTS ============

    function test_Integration_CompleteUserJourney() public {
        // 1. Mint identity
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);
        assertTrue(identity.hasIdentity(user1));
        assertEq(identity.getScore(user1), 0);

        // 2. Claim initial score
        _claimScore(user1, 50);
        assertEq(identity.getScore(user1), 50);

        // 3. Improve score
        _claimScore(user1, 75);
        assertEq(identity.getScore(user1), 75);

        // 4. Get slashed
        identity.slash(user1);
        assertEq(identity.getScore(user1), 0);

        // 5. Recover score
        _claimScore(user1, 60);
        assertEq(identity.getScore(user1), 60);
    }

    function test_Integration_MultipleUsersIndependent() public {
        // Mint for all users
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        vm.prank(user2);
        identity.mintIdentity(TEST_URI);

        vm.prank(user3);
        identity.mintIdentity(TEST_URI);

        // Set different scores
        _claimScore(user1, 50);
        _claimScore(user2, 75);
        _claimScore(user3, 100);

        // Verify independent scores
        assertEq(identity.getScore(user1), 50);
        assertEq(identity.getScore(user2), 75);
        assertEq(identity.getScore(user3), 100);

        // Slash user2, shouldn't affect others
        identity.slash(user2);
        assertEq(identity.getScore(user1), 50);
        assertEq(identity.getScore(user2), 0);
        assertEq(identity.getScore(user3), 100);
    }

    function test_Integration_SignatureReplayPrevention() public {
        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        uint256 score = 75;
        uint256 userNonce = identity.nonce(user1);
        bytes memory signature = _generateSignature(user1, score, userNonce);

        // First claim succeeds
        vm.prank(user1);
        identity.claimScore(score, userNonce, signature);
        assertEq(identity.getScore(user1), 75);

        // Try to replay same signature - should fail
        vm.prank(user1);
        vm.expectRevert("Invalid nonce");
        identity.claimScore(score, userNonce, signature);
    }

    // ============ FUZZ TESTS (Reputation) ============

    function testFuzz_ClaimScore_DifferentScores(uint256 score) public {
        // Bound score to valid range (0-100)
        score = bound(score, 0, 100);

        vm.prank(user1);
        identity.mintIdentity(TEST_URI);

        _claimScore(user1, score);

        assertEq(identity.getScore(user1), score);
    }

    function testFuzz_GetScore_AnyAddress(address user) public {
        // Should return 0 for any address without claimed score
        uint256 score = identity.getScore(user);
        assertEq(score, 0);
    }
}
