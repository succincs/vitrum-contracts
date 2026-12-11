// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @dev Interface untuk VitrumIdentity contract
 * Score sekarang disimpan di dalam NFT Identity
 */
interface IVitrumIdentity {
    function getScore(address user) external view returns (uint256);
}

/**
 * @title VitrumVote
 * @dev Smart contract untuk voting influencer
 * Membaca score langsung dari NFT Identity
 */
contract VitrumVote {
    IVitrumIdentity public identity;
    uint256 public constant MIN_SCORE_TO_VOTE = 100;

    // voter => influencer => sudah vote?
    mapping(address => mapping(address => bool)) public hasVoted;

    // influencer => total vote
    mapping(address => uint256) public totalVotes;

    event Voted(
        address indexed voter,
        address indexed influencer,
        uint256 voterScore
    );

    /**
     * @dev Constructor
     * @param identityAddress Address dari VitrumIdentity contract
     */
    constructor(address identityAddress) {
        identity = IVitrumIdentity(identityAddress);
    }

    /**
     * @dev Fungsi untuk vote influencer
     * Score dibaca langsung dari NFT Identity
     *
     * @param influencer Address influencer yang divote
     */
    function vote(address influencer) external {
        require(influencer != address(0), "Invalid influencer");
        require(!hasVoted[msg.sender][influencer], "Already voted");

        // Baca score dari NFT Identity
        uint256 score = identity.getScore(msg.sender);
        require(score >= MIN_SCORE_TO_VOTE, "Score too low");

        hasVoted[msg.sender][influencer] = true;
        totalVotes[influencer] += 1;

        emit Voted(msg.sender, influencer, score);
    }

    /**
     * @dev Fungsi untuk mendapatkan total votes influencer
     */
    function getVotes(address influencer)
        external
        view
        returns (uint256)
    {
        return totalVotes[influencer];
    }
}
