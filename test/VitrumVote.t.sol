// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/VitrumVote.sol";
import "../src/VitrumIdentity.sol";

contract VitrumVoteTest is Test {
    VitrumVote public vote;
    VitrumIdentity public identity;

    address public owner = address(this);
    address public backendSigner;
    uint256 public backendPrivateKey;

    address public voter1 = address(0x1);
    address public voter2 = address(0x2);
    address public voter3 = address(0x3);
    address public influencer1 = address(0x10);
    address public influencer2 = address(0x20);
    address public lowScoreUser = address(0x99);

    event Voted(
        address indexed voter,
        address indexed influencer,
        uint256 voterScore
    );

    function setUp() public {
        // Generate backend signer keypair
        backendPrivateKey = 0xA11CE;
        backendSigner = vm.addr(backendPrivateKey);

        // Deploy contracts
        identity = new VitrumIdentity(backendSigner);
        vote = new VitrumVote(address(identity));

        // Mint identities for all users
        _mintIdentity(voter1);
        _mintIdentity(voter2);
        _mintIdentity(voter3);
        _mintIdentity(lowScoreUser);

        // Set up reputation scores
        _claimScore(voter1, 100); // Exactly MIN_SCORE_TO_VOTE
        _claimScore(voter2, 100); // Exactly MIN_SCORE_TO_VOTE
        _claimScore(voter3, 100); // Exactly MIN_SCORE_TO_VOTE
        _claimScore(lowScoreUser, 50); // Below MIN_SCORE_TO_VOTE
    }

    // ============ HELPER FUNCTIONS ============

    function _mintIdentity(address user) internal {
        vm.prank(user);
        identity.mintIdentity("ipfs://test");
    }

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

    // ============ CONSTRUCTOR TESTS ============

    function test_Constructor_Success() public {
        assertEq(address(vote.identity()), address(identity));
        assertEq(vote.MIN_SCORE_TO_VOTE(), 100);
    }

    function test_Constructor_WithDifferentIdentityContract() public {
        VitrumIdentity newIdentity = new VitrumIdentity(backendSigner);
        VitrumVote newVote = new VitrumVote(address(newIdentity));

        assertEq(address(newVote.identity()), address(newIdentity));
    }

    // ============ VOTE TESTS ============

    function test_Vote_Success() public {
        vm.prank(voter1);
        vm.expectEmit(true, true, false, true);
        emit Voted(voter1, influencer1, 100);

        vote.vote(influencer1);

        // Verify vote was recorded
        assertTrue(vote.hasVoted(voter1, influencer1));
        assertEq(vote.totalVotes(influencer1), 1);
        assertEq(vote.getVotes(influencer1), 1);
    }

    function test_Vote_MultipleVotersForSameInfluencer() public {
        // Voter1 votes for influencer1
        vm.prank(voter1);
        vote.vote(influencer1);

        // Voter2 votes for influencer1
        vm.prank(voter2);
        vote.vote(influencer1);

        // Voter3 votes for influencer1
        vm.prank(voter3);
        vote.vote(influencer1);

        // Verify total votes
        assertEq(vote.totalVotes(influencer1), 3);
        assertTrue(vote.hasVoted(voter1, influencer1));
        assertTrue(vote.hasVoted(voter2, influencer1));
        assertTrue(vote.hasVoted(voter3, influencer1));
    }

    function test_Vote_SameVoterForDifferentInfluencers() public {
        // Voter1 can vote for multiple influencers
        vm.startPrank(voter1);

        vote.vote(influencer1);
        vote.vote(influencer2);

        vm.stopPrank();

        // Verify votes
        assertTrue(vote.hasVoted(voter1, influencer1));
        assertTrue(vote.hasVoted(voter1, influencer2));
        assertEq(vote.totalVotes(influencer1), 1);
        assertEq(vote.totalVotes(influencer2), 1);
    }

    function test_Vote_WithExactlyMinScore() public {
        // voter2 has exactly 100 score (MIN_SCORE_TO_VOTE)
        vm.prank(voter2);
        vote.vote(influencer1);

        assertTrue(vote.hasVoted(voter2, influencer1));
        assertEq(vote.totalVotes(influencer1), 1);
    }

    function test_Vote_RevertInvalidInfluencer() public {
        vm.prank(voter1);
        vm.expectRevert("Invalid influencer");
        vote.vote(address(0));
    }

    function test_Vote_RevertAlreadyVoted() public {
        // First vote succeeds
        vm.prank(voter1);
        vote.vote(influencer1);

        // Second vote for same influencer fails
        vm.prank(voter1);
        vm.expectRevert("Already voted");
        vote.vote(influencer1);
    }

    function test_Vote_RevertScoreTooLow() public {
        // lowScoreUser has score of 50, below MIN_SCORE_TO_VOTE (100)
        vm.prank(lowScoreUser);
        vm.expectRevert("Score too low");
        vote.vote(influencer1);
    }

    function test_Vote_RevertNoScore() public {
        // Create a new user with identity but no score
        address newUser = address(0x123);
        _mintIdentity(newUser);

        // Score is 0 by default, should revert
        vm.prank(newUser);
        vm.expectRevert("Score too low");
        vote.vote(influencer1);
    }

    function test_Vote_AfterScoreUpdate() public {
        // lowScoreUser initially has score 50 (too low)
        vm.prank(lowScoreUser);
        vm.expectRevert("Score too low");
        vote.vote(influencer1);

        // lowScoreUser improves score to 100
        _claimScore(lowScoreUser, 100);

        // Now vote should succeed
        vm.prank(lowScoreUser);
        vote.vote(influencer1);

        assertTrue(vote.hasVoted(lowScoreUser, influencer1));
    }

    function test_Vote_AfterScoreSlashed() public {
        // voter1 votes successfully
        vm.prank(voter1);
        vote.vote(influencer1);
        assertTrue(vote.hasVoted(voter1, influencer1));

        // Owner slashes voter1's reputation
        identity.slash(voter1);
        assertEq(identity.getScore(voter1), 0);

        // voter1 cannot vote for influencer2 (score too low)
        vm.prank(voter1);
        vm.expectRevert("Score too low");
        vote.vote(influencer2);

        // But previous vote for influencer1 is still recorded
        assertTrue(vote.hasVoted(voter1, influencer1));
    }

    // ============ GET VOTES TESTS ============

    function test_GetVotes_InitiallyZero() public {
        assertEq(vote.getVotes(influencer1), 0);
        assertEq(vote.getVotes(influencer2), 0);
    }

    function test_GetVotes_AfterSingleVote() public {
        vm.prank(voter1);
        vote.vote(influencer1);

        assertEq(vote.getVotes(influencer1), 1);
        assertEq(vote.getVotes(influencer2), 0);
    }

    function test_GetVotes_IncrementsCorrectly() public {
        // 3 voters vote for influencer1
        vm.prank(voter1);
        vote.vote(influencer1);

        vm.prank(voter2);
        vote.vote(influencer1);

        vm.prank(voter3);
        vote.vote(influencer1);

        assertEq(vote.getVotes(influencer1), 3);
    }

    function test_GetVotes_IndependentForDifferentInfluencers() public {
        // voter1 votes for influencer1
        vm.prank(voter1);
        vote.vote(influencer1);

        // voter2 votes for influencer2
        vm.prank(voter2);
        vote.vote(influencer2);

        assertEq(vote.getVotes(influencer1), 1);
        assertEq(vote.getVotes(influencer2), 1);
    }

    // ============ HAS VOTED TESTS ============

    function test_HasVoted_InitiallyFalse() public {
        assertFalse(vote.hasVoted(voter1, influencer1));
        assertFalse(vote.hasVoted(voter2, influencer2));
    }

    function test_HasVoted_TrueAfterVote() public {
        vm.prank(voter1);
        vote.vote(influencer1);

        assertTrue(vote.hasVoted(voter1, influencer1));
        assertFalse(vote.hasVoted(voter1, influencer2));
        assertFalse(vote.hasVoted(voter2, influencer1));
    }

    function test_HasVoted_IndependentPerInfluencer() public {
        vm.startPrank(voter1);
        vote.vote(influencer1);
        vm.stopPrank();

        assertTrue(vote.hasVoted(voter1, influencer1));
        assertFalse(vote.hasVoted(voter1, influencer2));
    }

    // ============ INTEGRATION TESTS ============

    function test_Integration_CompleteVotingScenario() public {
        // Scenario: influencer1 competition

        // Round 1: Initial votes
        vm.prank(voter1);
        vote.vote(influencer1);

        vm.prank(voter2);
        vote.vote(influencer1);

        assertEq(vote.getVotes(influencer1), 2);

        // Round 2: voter3 also votes
        vm.prank(voter3);
        vote.vote(influencer1);

        assertEq(vote.getVotes(influencer1), 3);

        // Verify all voters are recorded
        assertTrue(vote.hasVoted(voter1, influencer1));
        assertTrue(vote.hasVoted(voter2, influencer1));
        assertTrue(vote.hasVoted(voter3, influencer1));

        // lowScoreUser cannot participate
        vm.prank(lowScoreUser);
        vm.expectRevert("Score too low");
        vote.vote(influencer1);
    }

    function test_Integration_MultipleInfluencersCompetition() public {
        // influencer1 gets 2 votes
        vm.prank(voter1);
        vote.vote(influencer1);

        vm.prank(voter2);
        vote.vote(influencer1);

        // influencer2 gets 1 vote
        vm.prank(voter3);
        vote.vote(influencer2);

        // Verify final tallies
        assertEq(vote.getVotes(influencer1), 2);
        assertEq(vote.getVotes(influencer2), 1);
    }

    function test_Integration_VoterImprovesScoreAndVotes() public {
        // lowScoreUser starts with score 50
        assertEq(identity.getScore(lowScoreUser), 50);

        // Cannot vote initially
        vm.prank(lowScoreUser);
        vm.expectRevert("Score too low");
        vote.vote(influencer1);

        // User improves their reputation to 100
        _claimScore(lowScoreUser, 100);

        // Now can vote
        vm.prank(lowScoreUser);
        vote.vote(influencer1);

        assertTrue(vote.hasVoted(lowScoreUser, influencer1));
        assertEq(vote.getVotes(influencer1), 1);
    }

    function test_Integration_ReputationChangesAfterVoting() public {
        // voter1 votes with score 100
        vm.prank(voter1);
        vote.vote(influencer1);

        uint256 voteCountBefore = vote.getVotes(influencer1);
        assertEq(voteCountBefore, 1);

        // voter1's reputation gets slashed
        identity.slash(voter1);

        // Vote count doesn't change (votes are immutable)
        assertEq(vote.getVotes(influencer1), voteCountBefore);

        // But voter1 can't vote for anyone else now
        vm.prank(voter1);
        vm.expectRevert("Score too low");
        vote.vote(influencer2);
    }

    // ============ EDGE CASE TESTS ============

    function test_EdgeCase_VoterVotesForThemselves() public {
        // Voter can vote for themselves as influencer
        vm.prank(voter1);
        vote.vote(voter1);

        assertTrue(vote.hasVoted(voter1, voter1));
        assertEq(vote.getVotes(voter1), 1);
    }

    function test_EdgeCase_HighVoteCount() public {
        // Create multiple voters and all vote for influencer1
        for (uint i = 1; i <= 10; i++) {
            address voter = address(uint160(0x1000 + i));
            _mintIdentity(voter);
            _claimScore(voter, 100);

            vm.prank(voter);
            vote.vote(influencer1);
        }

        assertEq(vote.getVotes(influencer1), 10);
    }

    function test_EdgeCase_InfluencerWithNoVotes() public {
        address newInfluencer = address(0x999);
        assertEq(vote.getVotes(newInfluencer), 0);
        assertFalse(vote.hasVoted(voter1, newInfluencer));
    }

    // ============ ACCESS CONTROL TESTS ============

    function test_Vote_AnyoneCanVoteWithSufficientScore() public {
        // Create random user with sufficient score
        address randomUser = address(0x777);
        _mintIdentity(randomUser);
        _claimScore(randomUser, 100);

        // Should be able to vote
        vm.prank(randomUser);
        vote.vote(influencer1);

        assertTrue(vote.hasVoted(randomUser, influencer1));
    }

    function test_Vote_NoOwnerPrivileges() public {
        // Owner cannot vote without meeting requirements
        // (owner doesn't have identity or score)
        vm.prank(owner);
        vm.expectRevert("Score too low");
        vote.vote(influencer1);
    }

    // ============ STATE IMMUTABILITY TESTS ============

    function test_Vote_CannotChangeAfterCast() public {
        vm.prank(voter1);
        vote.vote(influencer1);

        // Vote is permanent, cannot change to influencer2
        vm.prank(voter1);
        vm.expectRevert("Already voted");
        vote.vote(influencer1);
    }

    function test_Vote_CountersOnlyIncrease() public {
        uint256 initialCount = vote.getVotes(influencer1);

        vm.prank(voter1);
        vote.vote(influencer1);

        uint256 afterFirstVote = vote.getVotes(influencer1);
        assertEq(afterFirstVote, initialCount + 1);

        vm.prank(voter2);
        vote.vote(influencer1);

        uint256 afterSecondVote = vote.getVotes(influencer1);
        assertEq(afterSecondVote, afterFirstVote + 1);
    }

    // ============ FUZZ TESTS ============

    function testFuzz_Vote_DifferentInfluencers(address influencer) public {
        // Skip invalid addresses
        vm.assume(influencer != address(0));

        vm.prank(voter1);
        vote.vote(influencer);

        assertTrue(vote.hasVoted(voter1, influencer));
        assertEq(vote.getVotes(influencer), 1);
    }

    function testFuzz_Vote_MultipleValidVoters(uint8 voterCount) public {
        // Bound to reasonable number of voters (1-20)
        voterCount = uint8(bound(voterCount, 1, 20));

        for (uint8 i = 0; i < voterCount; i++) {
            address voter = address(uint160(0x2000 + i));
            _mintIdentity(voter);
            _claimScore(voter, 100);

            vm.prank(voter);
            vote.vote(influencer1);
        }

        assertEq(vote.getVotes(influencer1), voterCount);
    }

    function testFuzz_GetVotes_AnyAddress(address influencer) public {
        // Should return 0 for any address without votes
        assertEq(vote.getVotes(influencer), 0);
    }

    function testFuzz_HasVoted_InitiallyFalseForAnyPair(
        address voter,
        address influencer
    ) public {
        assertFalse(vote.hasVoted(voter, influencer));
    }
}
