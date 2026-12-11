// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @title VitrumReputation
 * @dev Smart contract untuk sistem reputasi/scoring berbasis signature verification
 *
 * Arsitektur:
 * 1. Backend Alchemy menganalisis wallet user off-chain
 * 2. Backend menghitung score dan membuat signature
 * 3. User claim score on-chain dengan signature tersebut
 * 4. Contract verify signature dan update score
 *
 * Keamanan:
 * - Signature cryptographic dari backend yang terpercaya
 * - Nonce untuk mencegah replay attack
 * - Identity NFT wajib dimiliki
 * - Score maksimal 100
 */
contract VitrumReputation is Ownable {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;

    // Mapping untuk menyimpan score setiap address (max 100)
    mapping(address => uint256) private _score;

    // Mapping untuk menyimpan waktu terakhir score diupdate
    mapping(address => uint256) public lastUpdated;

    // Mapping untuk nonce setiap user (mencegah replay attack)
    // Nonce increment setiap kali claimScore berhasil
    mapping(address => uint256) public nonce;

    // Address backend Alchemy yang authorized untuk sign score
    address public backendSigner;

    // Reference ke VitrumIdentity contract
    IVitrumIdentity public identity;

    // Konstanta score maksimal
    uint256 public constant MAX_SCORE = 100;

    /**
     * @dev Event yang di-emit ketika user berhasil claim score
     * @param user Address yang claim score
     * @param score Score yang di-claim
     */
    event ScoreClaimed(address indexed user, uint256 score);

    /**
     * @dev Event yang di-emit ketika score user di-slash (reset ke 0)
     * @param user Address yang score-nya di-reset
     */
    event ReputationSlashed(address indexed user);

    /**
     * @dev Event yang di-emit ketika backend signer diupdate
     * @param oldSigner Address signer lama
     * @param newSigner Address signer baru
     */
    event BackendSignerUpdated(
        address indexed oldSigner,
        address indexed newSigner
    );

    /**
     * @dev Constructor - Menginisialisasi contract dengan backend signer dan identity contract
     * @param _backendSigner Address yang authorized untuk sign score (backend Alchemy)
     * @param _identityAddress Address dari VitrumIdentity contract
     */
    constructor(address _backendSigner, address _identityAddress)
        Ownable(msg.sender)
    {
        require(_backendSigner != address(0), "Invalid signer address");
        require(_identityAddress != address(0), "Invalid identity address");

        backendSigner = _backendSigner;
        identity = IVitrumIdentity(_identityAddress);
    }

    /**
     * @dev Fungsi untuk mendapatkan score dari suatu address
     * Fungsi view (read-only) yang tidak memerlukan gas
     *
     * @param user Address yang ingin dicek score-nya
     * @return uint256 Score dari address tersebut (0 jika belum pernah dapat score)
     *
     * Kegunaan:
     * - Dipanggil oleh VitrumVote untuk validasi voting eligibility
     * - Frontend dapat menampilkan score user
     * - Contract lain dapat mengintegrasikan score untuk logic mereka
     */
    function getScore(address user) external view returns (uint256) {
        return _score[user];
    }

    /**
     * @dev Fungsi untuk user claim score dengan signature dari backend Alchemy
     *
     * Flow lengkap:
     * 1. User request score dari backend Alchemy API
     * 2. Backend analyze wallet activity off-chain (tx history, holdings, dll)
     * 3. Backend calculate score (0-100) berdasarkan kriteria
     * 4. Backend buat signature: sign(userAddress, score, nonce, contractAddress)
     * 5. Backend return { score, nonce, signature } ke frontend
     * 6. User call fungsi ini dengan parameter tersebut
     * 7. Contract verify signature dan update score
     *
     * @param score Score yang diklaim (0-100)
     * @param userNonce Nonce user saat ini (harus match dengan nonce di contract)
     * @param signature ECDSA signature dari backend (65 bytes)
     *
     * Keamanan:
     * - User HARUS punya Identity NFT
     * - Nonce harus match (prevent replay attack)
     * - Score max 100
     * - Signature harus valid dari backendSigner
     * - Setiap claim sukses, nonce auto increment
     *
     * Revert jika:
     * - User tidak punya Identity NFT
     * - Nonce tidak match
     * - Score > 100
     * - Signature invalid (bukan dari backendSigner)
     */
    function claimScore(
        uint256 score,
        uint256 userNonce,
        bytes memory signature
    ) external {
        // 1. Validasi: User harus punya Identity NFT
        require(identity.hasIdentity(msg.sender), "No identity NFT");

        // 2. Validasi: Nonce harus match (mencegah replay attack)
        require(userNonce == nonce[msg.sender], "Invalid nonce");

        // 3. Validasi: Score tidak boleh lebih dari MAX_SCORE
        require(score <= MAX_SCORE, "Score exceeds maximum");

        // 4. Verify signature dari backend
        // Buat message hash yang sama seperti yang di-sign oleh backend
        bytes32 messageHash = keccak256(
            abi.encodePacked(msg.sender, score, userNonce, address(this))
        );

        // Convert ke Ethereum Signed Message format
        bytes32 ethSignedMessageHash = messageHash.toEthSignedMessageHash();

        // Recover signer address dari signature
        address recoveredSigner = ethSignedMessageHash.recover(signature);

        // Pastikan signer adalah backendSigner yang authorized
        require(recoveredSigner == backendSigner, "Invalid signature");

        // 5. Update score
        _score[msg.sender] = score;
        lastUpdated[msg.sender] = block.timestamp;

        // 6. Increment nonce untuk prevent reuse signature
        nonce[msg.sender]++;

        // 7. Emit event
        emit ScoreClaimed(msg.sender, score);
    }

    /**
     * @dev Fungsi untuk me-reset score user ke 0 (slash/penalti)
     * HANYA OWNER yang dapat memanggil fungsi ini (modifier onlyOwner)
     *
     * @param user Address yang akan di-slash (score direset ke 0)
     *
     * Alur eksekusi:
     * 1. Validasi: Cek apakah pemanggil adalah owner (otomatis oleh onlyOwner)
     * 2. Set score user menjadi 0 (hapus semua reputasi)
     * 3. Update timestamp terakhir perubahan score
     * 4. Emit event ReputationSlashed untuk tracking
     *
     * Kegunaan:
     * - Hukuman untuk user yang melanggar aturan
     * - Reset reputasi user yang bermasalah
     * - Revoke voting rights (karena score < 100)
     *
     * CATATAN PENTING:
     * - User tidak kehilangan Identity NFT, hanya score-nya
     * - Setelah di-slash, user harus claim score lagi dari backend
     * - Nonce tidak direset (tetap increment)
     *
     * Revert jika:
     * - Pemanggil bukan owner (modifier onlyOwner)
     */
    function slash(address user) external onlyOwner {
        _score[user] = 0;
        lastUpdated[user] = block.timestamp;

        emit ReputationSlashed(user);
    }

    /**
     * @dev Fungsi untuk update backend signer address
     * HANYA OWNER yang dapat memanggil fungsi ini
     *
     * @param newSigner Address baru untuk backend signer
     *
     * Kegunaan:
     * - Update backend signer jika private key backend compromised
     * - Migrasi ke backend server baru
     * - Rotasi security key secara berkala
     *
     * PENTING:
     * - Setelah update, signature lama dari signer lama tidak akan valid
     * - Backend harus segera menggunakan private key baru untuk signing
     *
     * Revert jika:
     * - Pemanggil bukan owner
     * - newSigner adalah address(0)
     */
    function updateBackendSigner(address newSigner) external onlyOwner {
        require(newSigner != address(0), "Invalid signer address");

        address oldSigner = backendSigner;
        backendSigner = newSigner;

        emit BackendSignerUpdated(oldSigner, newSigner);
    }
}

/**
 * @dev Interface untuk VitrumIdentity contract
 * Digunakan untuk mengecek apakah user memiliki Identity NFT
 */
interface IVitrumIdentity {
    function hasIdentity(address user) external view returns (bool);
}
