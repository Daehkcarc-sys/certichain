// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title CertiChain - on-chain registry of diploma fingerprints
/// @notice The contract never stores a diploma itself, only its SHA-256 hash.
///         Personal data stays off-chain (GDPR friendly); the chain only proves
///         that a given document was issued by a given university at a given time
///         and that it has not been revoked since.
contract CertiChain {
    // ---------------------------------------------------------------------
    // Data model
    // ---------------------------------------------------------------------

    struct University {
        string name;      // e.g. "ENSI - Universite de la Manouba"
        bool active;      // the admin can suspend a university
        uint64 addedAt;
    }

    struct Diploma {
        address issuer;   // wallet of the university that issued it
        uint64 issuedAt;  // block timestamp
        bool revoked;
        uint64 revokedAt;
        string revokeReason;
    }

    /// The deployer: plays the role of the "Ministry", which accredits universities.
    address public immutable admin;

    mapping(address => University) public universities;
    mapping(bytes32 => Diploma) private diplomas;

    uint256 public totalIssued;
    uint256 public totalRevoked;

    // Tâche M2 : compteurs par université (lisibles gratuitement avec universityStats)
    mapping(address => uint256) public issuedBy;
    mapping(address => uint256) public revokedBy;

    // ---------------------------------------------------------------------
    // Events (they are the public, searchable audit log of the contract)
    // ---------------------------------------------------------------------

    event UniversityAdded(address indexed university, string name);
    event UniversityStatusChanged(address indexed university, bool active);
    event DiplomaIssued(bytes32 indexed diplomaHash, address indexed issuer, uint64 issuedAt);
    event DiplomaRevoked(bytes32 indexed diplomaHash, address indexed issuer, string reason);

    // ---------------------------------------------------------------------
    // Errors (cheaper than revert strings and easier to test)
    // ---------------------------------------------------------------------

    error NotAdmin();
    error NotAccreditedUniversity();
    error UniversityAlreadyRegistered();
    error UnknownUniversity();
    error EmptyName();
    error EmptyHash();
    error DiplomaAlreadyIssued();
    error DiplomaNotFound();
    error NotIssuer();
    error AlreadyRevoked();

    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAdmin();
        _;
    }

    modifier onlyActiveUniversity() {
        if (!universities[msg.sender].active) revert NotAccreditedUniversity();
        _;
    }

    constructor() {
        admin = msg.sender;
    }

    // ---------------------------------------------------------------------
    // Admin: accreditation of universities
    // ---------------------------------------------------------------------

    function addUniversity(address university, string calldata name) external onlyAdmin {
        if (bytes(name).length == 0) revert EmptyName();
        if (universities[university].addedAt != 0) revert UniversityAlreadyRegistered();
        universities[university] = University({name: name, active: true, addedAt: uint64(block.timestamp)});
        emit UniversityAdded(university, name);
    }

    function setUniversityActive(address university, bool active) external onlyAdmin {
        if (universities[university].addedAt == 0) revert UnknownUniversity();
        universities[university].active = active;
        emit UniversityStatusChanged(university, active);
    }

    // ---------------------------------------------------------------------
    // University: issue and revoke
    // ---------------------------------------------------------------------

    function issueDiploma(bytes32 diplomaHash) external onlyActiveUniversity {
        _issue(diplomaHash);
    }

    /// Issue a whole graduating class in one transaction (saves gas and time).
    function issueBatch(bytes32[] calldata hashes) external onlyActiveUniversity {
        for (uint256 i = 0; i < hashes.length; i++) {
            _issue(hashes[i]);
        }
    }

    function revokeDiploma(bytes32 diplomaHash, string calldata reason) external {
        Diploma storage d = diplomas[diplomaHash];
        if (d.issuer == address(0)) revert DiplomaNotFound();
        if (d.issuer != msg.sender) revert NotIssuer();
        if (d.revoked) revert AlreadyRevoked();
        d.revoked = true;
        d.revokedAt = uint64(block.timestamp);
        d.revokeReason = reason;
        totalRevoked++;
        revokedBy[msg.sender]++;
        emit DiplomaRevoked(diplomaHash, msg.sender, reason);
    }

    // ---------------------------------------------------------------------
    // Anyone (company, student, app): read-only verification, free of gas
    // ---------------------------------------------------------------------

    function verify(bytes32 diplomaHash)
        external
        view
        returns (
            bool exists,
            bool revoked,
            address issuer,
            string memory universityName,
            bool issuerActive,
            uint64 issuedAt,
            string memory revokeReason
        )
    {
        Diploma storage d = diplomas[diplomaHash];
        if (d.issuer == address(0)) {
            return (false, false, address(0), "", false, 0, "");
        }
        University storage u = universities[d.issuer];
        return (true, d.revoked, d.issuer, u.name, u.active, d.issuedAt, d.revokeReason);
    }

    /// Tâche M2 : nom, statut et compteurs d'une université, en un seul appel gratuit.
    function universityStats(address university)
        external
        view
        returns (string memory name, bool active, uint256 issued, uint256 revoked)
    {
        University storage u = universities[university];
        if (bytes(u.name).length == 0) revert UnknownUniversity();
        return (u.name, u.active, issuedBy[university], revokedBy[university]);
    }

    function _issue(bytes32 diplomaHash) private {
        if (diplomaHash == bytes32(0)) revert EmptyHash();
        if (diplomas[diplomaHash].issuer != address(0)) revert DiplomaAlreadyIssued();
        uint64 nowTs = uint64(block.timestamp);
        diplomas[diplomaHash] = Diploma({issuer: msg.sender, issuedAt: nowTs, revoked: false, revokedAt: 0, revokeReason: ""});
        totalIssued++;
        issuedBy[msg.sender]++;
        emit DiplomaIssued(diplomaHash, msg.sender, nowTs);
    }
}
