const hre = require("hardhat");

async function main() {
  console.log("Deploying PredictionMarket to XRPL EVM Sidechain...\n");

  const [deployer] = await hre.ethers.getSigners();
  console.log("Deployer:", deployer.address);
  
  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log("Balance:", hre.ethers.formatEther(balance), "XRP\n");

  const PredictionMarket = await hre.ethers.getContractFactory("PredictionMarket");
  const market = await PredictionMarket.deploy();
  await market.waitForDeployment();

  const address = await market.getAddress();
  console.log("✅ PredictionMarket deployed to:", address);
  console.log("\nExplorer:", `https://explorer.xrplevm.org/address/${address}`);
  
  console.log("\nContract Settings:");
  console.log("- Platform Fee:", (await market.feeBps()).toString(), "bps (2%)");
  console.log("- Min Bet:", hre.ethers.formatEther(await market.minBet()), "XRP");
  console.log("- Min Duration:", (await market.minDuration() / 3600n).toString(), "hours");
  console.log("- Initial Liquidity:", hre.ethers.formatEther(await market.initialLiquidity()), "virtual shares");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
