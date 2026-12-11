// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";

/**
 * @title VitrumIdentity
 * @dev Smart contract untuk identitas digital berbasis Soulbound NFT (SBT)
 * NFT ini tidak dapat ditransfer setelah di-mint (terikat ke address selamanya)
 */
contract VitrumIdentity is ERC721URIStorage {
    // Counter untuk melacak ID token berikutnya yang akan di-mint
    uint256 private _tokenIdCounter;

    // Mapping untuk mengecek apakah suatu address sudah memiliki identity NFT
    // address => apakah sudah punya identity (true/false)
    mapping(address => bool) private _hasIdentity;

    /**
     * @dev Event yang di-emit ketika identity NFT berhasil di-mint
     * @param user Address yang menerima identity NFT
     * @param tokenId ID unik dari NFT yang dibuat
     * @param uri Link metadata NFT (contoh: IPFS link)
     */
    event IdentityMinted(address indexed user, uint256 tokenId, string uri);

    /**
     * @dev Constructor - Dijalankan sekali saat deploy contract
     * Menginisialisasi NFT collection dengan nama "Vitrum Identity" dan symbol "VID"
     */
    constructor() ERC721("Vitrum Identity", "VID") {}

    /**
     * @dev Fungsi untuk mint (membuat) identity NFT pertama kali
     * Setiap address hanya bisa mint 1 kali seumur hidup
     *
     * @param uri Link ke metadata JSON NFT (contoh: ipfs://Qm.../metadata.json)
     *
     * Alur eksekusi:
     * 1. Validasi: Cek apakah user sudah punya identity (harus belum punya)
     * 2. Increment counter untuk mendapat tokenId baru
     * 3. Mint NFT ke address pemanggil fungsi (msg.sender)
     * 4. Set metadata URI untuk NFT tersebut
     * 5. Tandai bahwa address ini sudah punya identity
     * 6. Emit event IdentityMinted untuk tracking
     *
     * Revert jika:
     * - User sudah pernah mint identity sebelumnya
     */
    function mintIdentity(string calldata uri) external {
        require(!_hasIdentity[msg.sender], "Identity already exists");

        _tokenIdCounter++;
        uint256 tokenId = _tokenIdCounter;

        _safeMint(msg.sender, tokenId);
        _setTokenURI(tokenId, uri);

        _hasIdentity[msg.sender] = true;

        emit IdentityMinted(msg.sender, tokenId, uri);
    }

    /**
     * @dev Fungsi untuk mengecek apakah suatu address sudah memiliki identity NFT
     * Fungsi ini bersifat view (read-only, tidak mengubah state)
     *
     * @param user Address yang ingin dicek statusnya
     * @return bool True jika sudah punya identity, False jika belum
     *
     * Kegunaan:
     * - Digunakan oleh contract lain (VitrumReputation, VitrumVote) untuk validasi
     * - Frontend/DApp dapat mengecek status user sebelum melakukan aksi
     * - Tidak memerlukan gas karena hanya membaca data
     */
    function hasIdentity(address user) external view returns (bool) {
        return _hasIdentity[user];
    }

    /**
     * @dev Hook internal yang dipanggil SEBELUM setiap transfer NFT
     * Override fungsi ini untuk implementasi Soulbound Token (SBT)
     *
     * @param from Address pengirim (address(0) jika minting)
     * @param to Address penerima (address(0) jika burning)
     * @param tokenId ID token yang akan ditransfer
     * @param batchSize Jumlah token dalam batch transfer
     *
     * Logika Soulbound:
     * - from == address(0) → MINTING (membuat NFT baru) → DIIZINKAN ✓
     * - to == address(0) → BURNING (menghancurkan NFT) → DIIZINKAN ✓
     * - Selain itu → TRANSFER antar user → DITOLAK ✗
     *
     * Hasil:
     * - NFT tidak bisa ditransfer ke address lain setelah di-mint
     * - NFT terikat selamanya ke address yang pertama kali mint (Soulbound)
     * - Implementasi konsep "identity yang tidak bisa dipindahtangankan"
     *
     * Revert jika:
     * - Mencoba transfer NFT dari satu user ke user lain
     */
    function _beforeTokenTransfer(
        address from,
        address to,
        uint256 tokenId,
        uint256 batchSize
    ) internal override {
        require(
            from == address(0) || to == address(0),
            "Soulbound: non-transferable"
        );
        super._beforeTokenTransfer(from, to, tokenId, batchSize);
    }
}
