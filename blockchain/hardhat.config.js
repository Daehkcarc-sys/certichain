require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config({ quiet: true });

// Optional: compile with the solc-js package from npm instead of downloading the
// compiler (useful on machines where binaries.soliditylang.org is blocked).
// Usage:  set USE_LOCAL_SOLC=1   (Windows)   /   USE_LOCAL_SOLC=1 npx hardhat test
if (process.env.USE_LOCAL_SOLC === "1") {
  const { subtask } = require("hardhat/config");
  const { TASK_COMPILE_SOLIDITY_GET_SOLC_BUILD } = require("hardhat/builtin-tasks/task-names");
  subtask(TASK_COMPILE_SOLIDITY_GET_SOLC_BUILD, async (args, hre, runSuper) => {
    const solc = require("solc");
    if (args.solcVersion === "0.8.28") {
      return {
        compilerPath: require.resolve("solc/soljson.js"),
        isSolcJs: true,
        version: args.solcVersion,
        longVersion: solc.version(),
      };
    }
    return runSuper();
  });
}

const AMOY_RPC_URL = process.env.AMOY_RPC_URL || "https://rpc-amoy.polygon.technology";
const DEPLOYER_PRIVATE_KEY = process.env.DEPLOYER_PRIVATE_KEY || "";

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  solidity: {
    version: "0.8.28",
    settings: { optimizer: { enabled: true, runs: 200 } },
  },
  networks: {
    // `npx hardhat node` -> local Ethereum network with 20 funded test accounts
    localhost: { url: "http://127.0.0.1:8545" },
    // Optional public testnet (free test POL from a faucet)
    amoy: {
      url: AMOY_RPC_URL,
      chainId: 80002,
      accounts: DEPLOYER_PRIVATE_KEY ? [DEPLOYER_PRIVATE_KEY] : [],
    },
  },
};
