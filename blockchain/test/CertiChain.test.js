const { expect } = require("chai");
const { ethers } = require("hardhat");
const { loadFixture } = require("@nomicfoundation/hardhat-toolbox/network-helpers");

// Same idea as the backend: SHA-256 of the canonical diploma JSON, stored as bytes32.
const fingerprint = (obj) => ethers.sha256(ethers.toUtf8Bytes(JSON.stringify(obj)));

describe("CertiChain", function () {
  async function deployFixture() {
    const [admin, ensi, other, company] = await ethers.getSigners();
    const contract = await (await ethers.getContractFactory("CertiChain")).deploy();
    await contract.addUniversity(ensi.address, "ENSI");
    const hash = fingerprint({ student: "Amine", degree: "Ingenieur", year: 2026 });
    return { contract, admin, ensi, other, company, hash };
  }

  describe("Accreditation", function () {
    it("sets the deployer as admin", async function () {
      const { contract, admin } = await loadFixture(deployFixture);
      expect(await contract.admin()).to.equal(admin.address);
    });

    it("only the admin can accredit a university", async function () {
      const { contract, other } = await loadFixture(deployFixture);
      await expect(contract.connect(other).addUniversity(other.address, "Fake U"))
        .to.be.revertedWithCustomError(contract, "NotAdmin");
    });

    it("rejects a duplicate or nameless university", async function () {
      const { contract, ensi, other } = await loadFixture(deployFixture);
      await expect(contract.addUniversity(ensi.address, "ENSI again"))
        .to.be.revertedWithCustomError(contract, "UniversityAlreadyRegistered");
      await expect(contract.addUniversity(other.address, ""))
        .to.be.revertedWithCustomError(contract, "EmptyName");
    });

    it("emits UniversityAdded", async function () {
      const { contract, other } = await loadFixture(deployFixture);
      await expect(contract.addUniversity(other.address, "INSAT"))
        .to.emit(contract, "UniversityAdded").withArgs(other.address, "INSAT");
    });
  });

  describe("Issuing", function () {
    it("an accredited university can anchor a diploma hash", async function () {
      const { contract, ensi, hash } = await loadFixture(deployFixture);
      await expect(contract.connect(ensi).issueDiploma(hash))
        .to.emit(contract, "DiplomaIssued");
      const r = await contract.verify(hash);
      expect(r.exists).to.equal(true);
      expect(r.revoked).to.equal(false);
      expect(r.issuer).to.equal(ensi.address);
      expect(r.universityName).to.equal("ENSI");
      expect(r.issuerActive).to.equal(true);
      expect(await contract.totalIssued()).to.equal(1n);
    });

    it("a non accredited address cannot issue (this is the anti-forgery rule)", async function () {
      const { contract, other, hash } = await loadFixture(deployFixture);
      await expect(contract.connect(other).issueDiploma(hash))
        .to.be.revertedWithCustomError(contract, "NotAccreditedUniversity");
    });

    it("the same diploma cannot be issued twice, and the zero hash is refused", async function () {
      const { contract, ensi, hash } = await loadFixture(deployFixture);
      await contract.connect(ensi).issueDiploma(hash);
      await expect(contract.connect(ensi).issueDiploma(hash))
        .to.be.revertedWithCustomError(contract, "DiplomaAlreadyIssued");
      await expect(contract.connect(ensi).issueDiploma(ethers.ZeroHash))
        .to.be.revertedWithCustomError(contract, "EmptyHash");
    });

    it("issues a whole class in one transaction", async function () {
      const { contract, ensi } = await loadFixture(deployFixture);
      const hashes = [1, 2, 3].map((i) => fingerprint({ id: i }));
      await contract.connect(ensi).issueBatch(hashes);
      expect(await contract.totalIssued()).to.equal(3n);
      for (const h of hashes) expect((await contract.verify(h)).exists).to.equal(true);
    });

    it("a suspended university can no longer issue, and its diplomas show it", async function () {
      const { contract, ensi, hash } = await loadFixture(deployFixture);
      await contract.connect(ensi).issueDiploma(hash);
      await contract.setUniversityActive(ensi.address, false);
      expect((await contract.verify(hash)).issuerActive).to.equal(false);
      await expect(contract.connect(ensi).issueDiploma(fingerprint({ x: 1 })))
        .to.be.revertedWithCustomError(contract, "NotAccreditedUniversity");
    });
  });

  describe("Verification and revocation", function () {
    it("an unknown or modified diploma is reported as not found", async function () {
      const { contract, ensi, hash } = await loadFixture(deployFixture);
      await contract.connect(ensi).issueDiploma(hash);
      // One character changed in the document gives a completely different hash.
      const forged = fingerprint({ student: "Amine", degree: "Docteur", year: 2026 });
      const r = await contract.verify(forged);
      expect(r.exists).to.equal(false);
    });

    it("only the issuer can revoke, once, with a reason", async function () {
      const { contract, ensi, other, hash } = await loadFixture(deployFixture);
      await contract.connect(ensi).issueDiploma(hash);
      await expect(contract.connect(other).revokeDiploma(hash, "x"))
        .to.be.revertedWithCustomError(contract, "NotIssuer");
      await expect(contract.connect(ensi).revokeDiploma(hash, "Fraude a l'examen"))
        .to.emit(contract, "DiplomaRevoked").withArgs(hash, ensi.address, "Fraude a l'examen");
      const r = await contract.verify(hash);
      expect(r.revoked).to.equal(true);
      expect(r.revokeReason).to.equal("Fraude a l'examen");
      await expect(contract.connect(ensi).revokeDiploma(hash, "again"))
        .to.be.revertedWithCustomError(contract, "AlreadyRevoked");
      expect(await contract.totalRevoked()).to.equal(1n);
    });

    it("revoking an unknown diploma fails", async function () {
      const { contract, ensi } = await loadFixture(deployFixture);
      await expect(contract.connect(ensi).revokeDiploma(fingerprint({ z: 1 }), "x"))
        .to.be.revertedWithCustomError(contract, "DiplomaNotFound");
    });

    it("verification is a free read call: a company needs no wallet", async function () {
      const { contract, ensi, company, hash } = await loadFixture(deployFixture);
      await contract.connect(ensi).issueDiploma(hash);
      const r = await contract.connect(company).verify.staticCall(hash);
      expect(r.exists).to.equal(true);
    });
  });
});
