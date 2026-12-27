const { expect } = require("chai");
const { ethers } = require("hardhat");
const { loadFixture } = require("@nomicfoundation/hardhat-toolbox/network-helpers");

const h = (s) => ethers.sha256(ethers.toUtf8Bytes(s));

describe("CertiChain - university counters (task M2)", function () {
  async function fixture() {
    const [admin, ensi, unc, nobody] = await ethers.getSigners();
    const c = await (await ethers.getContractFactory("CertiChain")).deploy();
    await c.addUniversity(ensi.address, "ENSI");
    await c.addUniversity(unc.address, "UNC");
    return { c, ensi, unc, nobody };
  }

  it("starts at zero", async function () {
    const { c, ensi } = await loadFixture(fixture);
    const [name, active, issued, revoked] = await c.universityStats(ensi.address);
    expect([name, active, issued, revoked]).to.deep.equal(["ENSI", true, 0n, 0n]);
  });

  it("counts single and batch issues per university", async function () {
    const { c, ensi, unc } = await loadFixture(fixture);
    await c.connect(ensi).issueDiploma(h("a"));
    await c.connect(ensi).issueBatch([h("b"), h("c")]);
    await c.connect(unc).issueDiploma(h("d"));
    expect((await c.universityStats(ensi.address)).issued).to.equal(3n);
    expect((await c.universityStats(unc.address)).issued).to.equal(1n);
    expect(await c.totalIssued()).to.equal(4n);
  });

  it("counts revocations for the issuer only", async function () {
    const { c, ensi, unc } = await loadFixture(fixture);
    await c.connect(ensi).issueDiploma(h("a"));
    await c.connect(ensi).revokeDiploma(h("a"), "fraud");
    expect((await c.universityStats(ensi.address)).revoked).to.equal(1n);
    expect((await c.universityStats(unc.address)).revoked).to.equal(0n);
  });

  it("keeps the counters of a suspended university", async function () {
    const { c, ensi } = await loadFixture(fixture);
    await c.connect(ensi).issueDiploma(h("a"));
    await c.setUniversityActive(ensi.address, false);
    await expect(c.connect(ensi).issueDiploma(h("b"))).to.be.reverted;
    const [, active, issued] = await c.universityStats(ensi.address);
    expect([active, issued]).to.deep.equal([false, 1n]);
  });

  it("rejects an unknown address", async function () {
    const { c, nobody } = await loadFixture(fixture);
    await expect(c.universityStats(nobody.address)).to.be.revertedWithCustomError(c, "UnknownUniversity");
  });
});
