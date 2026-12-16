// Deploys CertiChain, accredits the demo universities and writes
// backend/app/chain/deployment.json so the FastAPI backend can find the contract.
const fs = require("fs");
const path = require("path");
const hre = require("hardhat");

async function main() {
  const { ethers, network } = hre;
  const signers = await ethers.getSigners();
  const admin = signers[0];
  console.log(`Network: ${network.name}  |  admin (ministry): ${admin.address}`);

  const factory = await ethers.getContractFactory("CertiChain");
  const contract = await factory.deploy();
  await contract.waitForDeployment();
  const address = await contract.getAddress();
  console.log(`CertiChain deployed at ${address}`);

  const unis = JSON.parse(fs.readFileSync(path.join(__dirname, "universities.json"), "utf8"));
  const registered = [];
  for (const u of unis) {
    // On a public testnet you usually have one wallet only: it then acts as every university.
    const signer = signers[u.accountIndex] || admin;
    const tx = await contract.addUniversity(signer.address, u.name);
    await tx.wait();
    console.log(`  accredited ${u.code.padEnd(5)} -> ${signer.address}`);
    registered.push({ code: u.code, name: u.name, address: signer.address });
    if (signer === admin) break; // same wallet cannot be registered twice
  }

  const artifact = await hre.artifacts.readArtifact("CertiChain");
  const out = {
    network: network.name,
    chainId: Number((await ethers.provider.getNetwork()).chainId),
    address,
    admin: admin.address,
    deployedAt: new Date().toISOString(),
    universities: registered,
    abi: artifact.abi,
  };
  const outDir = path.join(__dirname, "..", "..", "backend", "app", "chain");
  fs.mkdirSync(outDir, { recursive: true });
  const file = path.join(outDir, network.name === "amoy" ? "deployment.amoy.json" : "deployment.json");
  fs.writeFileSync(file, JSON.stringify(out, null, 2));
  console.log(`Deployment info written to ${path.relative(process.cwd(), file)}`);
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
