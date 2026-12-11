## Deployed Contracts (Arbitrum Testnet)

The Vitrum smart contracts have been successfully deployed on **Arbitrum Testnet** with the following addresses:

```ts
VitrumIdentity: 0xB25c93f98e05a3db58fae281c9226281D2C1078D
VitrumVote:     0x310869f0312a0A0c607e2D5BdF57F4a1aaBed1A2
```

**Network:** Arbitrum Sepolia (Testnet)
These addresses should be used for frontend integration, testing, and verification.

---

# Vitrum – Decentralized Identity & Reputation System

Vitrum is a blockchain-based digital identity and reputation system that leverages **Soulbound NFTs**, **signature-based reputation scoring** powered by an **Alchemy backend**, and an **on-chain voting mechanism** for influencers.

## Table of Contents

* [Overview](#overview)
* [System Architecture](#system-architecture)
* [Smart Contracts](#smart-contracts)
* [System Flow](#system-flow)
* [Setup & Installation](#setup--installation)
* [Testing](#testing)
* [Deployment](#deployment)
* [Security Considerations](#security-considerations)

---

## Overview

Vitrum consists of **two core smart contracts** that work together:

1. **VitrumIdentity** – A Soulbound NFT representing on-chain identity with an integrated reputation score
2. **VitrumVote** – A voting platform for influencers gated by reputation score

### Key Features

✅ **Soulbound Identity NFT** – Non-transferable NFT permanently bound to a wallet
✅ **Off-chain Reputation Scoring** – Alchemy backend analyzes wallet activity
✅ **Cryptographic Verification** – Secure signature-based score validation
✅ **Voting System** – Only high-reputation users can vote
✅ **Slash Mechanism** – Owner can reset reputation for rule violations
✅ **Dynamic NFT Properties** – Score stored on-chain as NFT state (not metadata)
✅ **Gas Efficient** – Score updates without re-minting NFTs

---

## Gas Cost Summary

| Operation               | Gas Cost | Paid By     | Frequency          |
| ----------------------- | -------- | ----------- | ------------------ |
| `mintIdentity()`        | ~135,000 | User        | Once per lifetime  |
| `claimScore()`          | ~108,000 | User        | Every score update |
| `vote()`                | ~72,000  | User        | Per influencer     |
| `getScore()`            | ~2,600   | Free (view) | Unlimited          |
| `hasIdentity()`         | ~2,400   | Free (view) | Unlimited          |
| `getVotes()`            | ~2,400   | Free (view) | Unlimited          |
| `slash()`               | ~28,000  | Owner       | When penalizing    |
| `updateBackendSigner()` | ~30,000  | Owner       | Key rotation       |

**User Cost Summary**

* **Initial setup:** ~135k gas (mint identity, once)
* **Score update:** ~108k gas per update
* **Voting:** ~72k gas per influencer

**Optimization Tip:**
Deploying on Layer 2 networks like **Arbitrum** reduces gas costs by up to **100x** compared to Ethereum mainnet.

---

## Key Design Decisions

**Why is the score stored inside the NFT instead of metadata?**

* Enables score updates without re-minting
* Allows other smart contracts to read the score on-chain
* No IPFS updates required for every score change

**Why does the user pay gas to update their score?**

* Fully decentralized control
* Backend does not need to sponsor gas fees
* Users choose when to update (e.g. during low gas)

**Why is a backend signature required?**

* Reputation calculation is computationally complex
* Prevents users from self-assigning scores
* Ensures authenticity of off-chain analysis

---

## System Architecture

```
User Wallet
   ↓
VitrumIdentity (Soulbound NFT + Score)
   ↓ (score >= 100)
VitrumVote (Influencer Voting)
   ↑
Alchemy Backend (off-chain analysis + signature)
```

---

## Smart Contracts

### 1. VitrumIdentity.sol

**Purpose:**
A Soulbound ERC-721 NFT that represents a user's digital identity with an on-chain reputation score.

**Key Properties:**

* One NFT per address (lifetime)
* Non-transferable (Soulbound Token)
* Reputation score stored as dynamic on-chain state
* Signature-based verification
* Nonce-based replay protection
* OpenZeppelin v5 compatible (`_update` hook)

---

### 2. VitrumVote.sol

**Purpose:**
An on-chain voting system for influencers, gated by minimum reputation score.

**Key Properties:**

* Minimum score required: **100**
* One vote per influencer per user
* Votes are immutable and permanent
* Reads score directly from `VitrumIdentity`

---

## System Flow (High Level)

1. User mints a Soulbound Identity NFT
2. Backend analyzes wallet activity off-chain
3. Backend signs `(user, score, nonce, contract)`
4. User claims score on-chain (pays gas)
5. User with score ≥ 100 can vote for influencers

---

## Deployment (Arbitrum Testnet)

### Deployment Order

1. Deploy `VitrumIdentity(backendSigner)`
2. Deploy `VitrumVote(identityAddress)`

### Deployed Addresses (Arbitrum Testnet)

```ts
VitrumIdentity: 0xB25c93f98e05a3db58fae281c9226281D2C1078D
VitrumVote:     0x310869f0312a0A0c607e2D5BdF57F4a1aaBed1A2
```

---

## Security Considerations

* **Soulbound Risk:** Loss of wallet = loss of identity
* **Backend Signer Risk:** Mitigated via signer rotation
* **Replay Attacks:** Prevented using per-user nonces
* **Centralization Risk:** Owner controls slashing & signer updates
* **Front-running:** Minimal impact due to per-user actions

---

## License

MIT License

## Contributing

Contributions are welcome. Feel free to open a Pull Request.

## Contact

For questions or support, please open an issue on GitHub.

---

**Built with ❤️ using**

* Solidity ^0.8.20
* OpenZeppelin Contracts v5
* Foundry
* Alchemy (Backend)

