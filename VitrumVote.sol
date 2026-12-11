// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IVitrumReputation {
    function getScore(address user) external view returns (uint256);
}

contract VitrumVote {
    IVitrumReputation public reputation;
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

    constructor(address reputationAddress) {
        reputation = IVitrumReputation(reputationAddress);
    }

    function vote(address influencer) external {
        require(influencer != address(0), "Invalid influencer");
        require(!hasVoted[msg.sender][influencer], "Already voted");

        uint256 score = reputation.getScore(msg.sender);
        require(score >= MIN_SCORE_TO_VOTE, "Score too low");

        hasVoted[msg.sender][influencer] = true;
        totalVotes[influencer] += 1;

        emit Voted(msg.sender, influencer, score);
    }

    function getVotes(address influencer)
        external
        view
        returns (uint256)
    {
        return totalVotes[influencer];
    }
}
