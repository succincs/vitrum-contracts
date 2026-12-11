// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @title VitrumIdentity
 * @dev Smart contract untuk identitas digital berbasis Soulbound NFT (SBT) dengan integrated reputation score
 * NFT ini tidak dapat ditransfer setelah di-mint (terikat ke address selamanya)
 * Score disimpan di dalam NFT sebagai dynamic property
 */
contract VitrumIdentity is ERC721URIStorage, Ownable {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;

    // ============ STATE VARIABLES ============

    // Counter untuk melacak ID token berikutnya yang akan di-mint
    uint256 private _tokenIdCounter;

    // Mapping untuk mengecek apakah suatu address sudah memiliki identity NFT
    mapping(address => bool) private _hasIdentity;

    // REPUTATION SCORE: Disimpan di dalam NFT sebagai dynamic property
    mapping(address => uint256) private _score;

    // Mapping untuk menyimpan waktu terakhir score diupdate
    mapping(address => uint256) public lastUpdated;

    // Mapping untuk nonce setiap user (mencegah replay attack)
    mapping(address => uint256) public nonce;

    // Address backend Alchemy yang authorized untuk sign score
    address public backendSigner;

    // Konstanta score maksimal (bisa dihapus jika perlu score > 100)
    uint256 public constant MAX_SCORE = 100;

    // ============ EVENTS ============

    /**
     * @dev Event yang di-emit ketika identity NFT berhasil di-mint
     */
    event IdentityMinted(address indexed user, uint256 tokenId, string uri);

    /**
     * @dev Event yang di-emit ketika user berhasil claim score
     */
    event ScoreClaimed(address indexed user, uint256 score);

    /**
     * @dev Event yang di-emit ketika score user di-slash (reset ke 0)
     */
    event ReputationSlashed(address indexed user);

    /**
     * @dev Event yang di-emit ketika backend signer diupdate
     */
    event BackendSignerUpdated(
        address indexed oldSigner,
        address indexed newSigner
    );

    // ============ CONSTRUCTOR ============

    /**
     * @dev Constructor - Menginisialisasi NFT collection dan backend signer
     * @param _backendSigner Address yang authorized untuk sign score (backend Alchemy)
     */
    constructor(address _backendSigner)
        ERC721("Vitrum Identity", "VID")
        Ownable(msg.sender)
    {
        require(_backendSigner != address(0), "Invalid signer address");
        backendSigner = _backendSigner;
    }

    // ============ IDENTITY NFT FUNCTIONS ============

    /**
     * @dev Fungsi untuk mint (membuat) identity NFT pertama kali
     * Setiap address hanya bisa mint 1 kali seumur hidup
     * Score awal = 0
     *
     * @param uri Link ke metadata JSON NFT (contoh: ipfs://Qm.../metadata.json)
     */
    function mintIdentity(string calldata uri) external {
        require(!_hasIdentity[msg.sender], "Identity already exists");

        _tokenIdCounter++;
        uint256 tokenId = _tokenIdCounter;

        _safeMint(msg.sender, tokenId);
        _setTokenURI(tokenId, uri);

        _hasIdentity[msg.sender] = true;
        _score[msg.sender] = 0; // Score awal = 0

        emit IdentityMinted(msg.sender, tokenId, uri);
    }

    /**
     * @dev Fungsi untuk mengecek apakah suatu address sudah memiliki identity NFT
     */
    function hasIdentity(address user) external view returns (bool) {
        return _hasIdentity[user];
    }

    // ============ REPUTATION SCORE FUNCTIONS ============

    /**
     * @dev Fungsi untuk user claim score dengan signature dari backend Alchemy
     * Score disimpan di dalam NFT sebagai dynamic property
     *
     * Flow lengkap:
     * 1. User request score dari backend Alchemy API
     * 2. Backend analyze wallet activity off-chain
     * 3. Backend calculate score dan buat signature
     * 4. User call fungsi ini dengan parameter tersebut
     * 5. Contract verify signature dan update score di dalam NFT
     *
     * @param score Score yang diklaim (0-100)
     * @param userNonce Nonce user saat ini (harus match dengan nonce di contract)
     * @param signature ECDSA signature dari backend (65 bytes)
     */
    function claimScore(
        uint256 score,
        uint256 userNonce,
        bytes memory signature
    ) external {
        // 1. Validasi: User harus punya Identity NFT
        require(_hasIdentity[msg.sender], "No identity NFT");

        // 2. Validasi: Nonce harus match (mencegah replay attack)
        require(userNonce == nonce[msg.sender], "Invalid nonce");

        // 3. Validasi: Score tidak boleh lebih dari MAX_SCORE
        require(score <= MAX_SCORE, "Score exceeds maximum");

        // 4. Verify signature dari backend
        bytes32 messageHash = keccak256(
            abi.encodePacked(msg.sender, score, userNonce, address(this))
        );
        bytes32 ethSignedMessageHash = messageHash.toEthSignedMessageHash();
        address recoveredSigner = ethSignedMessageHash.recover(signature);
        require(recoveredSigner == backendSigner, "Invalid signature");

        // 5. Update score di dalam NFT (dynamic property)
        _score[msg.sender] = score;
        lastUpdated[msg.sender] = block.timestamp;

        // 6. Increment nonce untuk prevent reuse signature
        nonce[msg.sender]++;

        // 7. Emit event
        emit ScoreClaimed(msg.sender, score);
    }

    /**
     * @dev Fungsi untuk mendapatkan score dari NFT
     * Score adalah dynamic property dari NFT
     *
     * @param user Address yang ingin dicek score-nya
     * @return uint256 Score dari NFT user tersebut
     */
    function getScore(address user) external view returns (uint256) {
        return _score[user];
    }

    /**
     * @dev Fungsi untuk me-reset score user ke 0 (slash/penalti)
     * HANYA OWNER yang dapat memanggil fungsi ini
     *
     * @param user Address yang akan di-slash (score direset ke 0)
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
     */
    function updateBackendSigner(address newSigner) external onlyOwner {
        require(newSigner != address(0), "Invalid signer address");

        address oldSigner = backendSigner;
        backendSigner = newSigner;

        emit BackendSignerUpdated(oldSigner, newSigner);
    }

    /**
     * @dev Fungsi untuk mendapatkan semua data NFT termasuk score
     *
     * @param user Address yang ingin dicek
     * @return tokenId Token ID dari NFT user
     * @return uri Metadata URI dari NFT
     * @return score Score dari NFT (dynamic property)
     * @return hasNFT Apakah user punya NFT
     */
    function getNFTData(address user)
        external
        view
        returns (
            uint256 tokenId,
            string memory uri,
            uint256 score,
            bool hasNFT
        )
    {
        hasNFT = _hasIdentity[user];
        if (hasNFT) {
            tokenId = tokenOfOwner(user);
            uri = tokenURI(tokenId);
            score = _score[user];
        }
    }

    /**
     * @dev Helper function untuk mendapatkan tokenId dari owner
     */
    function tokenOfOwner(address owner) public view returns (uint256) {
        require(_hasIdentity[owner], "User has no identity");
        // Karena setiap user hanya punya 1 NFT, kita bisa cari token mereka
        // Cara simple: loop dari 1 sampai _tokenIdCounter
        for (uint256 i = 1; i <= _tokenIdCounter; i++) {
            if (_ownerOf(i) == owner) {
                return i;
            }
        }
        revert("Token not found");
    }

    // ============ SOULBOUND TOKEN IMPLEMENTATION ============

    /**
     * @dev Hook internal yang dipanggil saat update kepemilikan NFT
     * Override fungsi ini untuk implementasi Soulbound Token (SBT)
     *
     * Di OpenZeppelin v5, _update menggantikan _beforeTokenTransfer
     *
     * Logika Soulbound:
     * - from == address(0) → MINTING (membuat NFT baru) → DIIZINKAN ✓
     * - to == address(0) → BURNING (menghancurkan NFT) → DIIZINKAN ✓
     * - Selain itu → TRANSFER antar user → DITOLAK ✗
     */
    function _update(
        address to,
        uint256 tokenId,
        address auth
    ) internal override returns (address) {
        address from = _ownerOf(tokenId);

        // Cek soulbound: hanya izinkan mint (from == 0) atau burn (to == 0)
        require(
            from == address(0) || to == address(0),
            "Soulbound: non-transferable"
        );

        return super._update(to, tokenId, auth);
    }
}
