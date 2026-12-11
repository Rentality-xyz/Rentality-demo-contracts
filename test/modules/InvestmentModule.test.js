// Ready Investments module, copied into every dApp by Rentality Studio. Do not edit.
//
// Tests the module on its own, against a stand-in asset contract, with a plain account playing the
// gateway. The dApp's own AppGateway.test.js covers how the gateway reaches it.
const { expect } = require('chai');
const { ethers, upgrades } = require('hardhat');

describe('Investments module', function () {
  const ether = (value) => ethers.parseEther(String(value));

  async function deployModule() {
    const [admin, gateway, owner, stranger, alice, bob] = await ethers.getSigners();
    const assets = await (await ethers.getContractFactory('InvestmentAssetMock')).deploy();
    await (await assets.setOwner(1, owner.address)).wait();
    const investments = await upgrades.deployProxy(
      await ethers.getContractFactory('AssetInvestmentMain'),
      [admin.address, await assets.getAddress()],
      { kind: 'uups' }
    );
    await (await investments.setGateway(gateway.address)).wait();
    const asGateway = investments.connect(gateway);
    return { investments, asGateway, admin, gateway, owner, stranger, alice, bob };
  }

  it('lets only the asset owner open a round, once per asset', async function () {
    const { investments, asGateway, owner, stranger } = await deployModule();

    await expect(asGateway.openRound(1, stranger.address, ether(1)))
      .to.be.revertedWithCustomError(investments, 'NotAssetOwner');
    await expect(asGateway.openRound(1, owner.address, 0))
      .to.be.revertedWithCustomError(investments, 'InvalidTargetAmount');

    await expect(asGateway.openRound(1, owner.address, ether(1)))
      .to.emit(investments, 'InvestmentOpened');
    await expect(asGateway.openRound(1, owner.address, ether(2)))
      .to.be.revertedWithCustomError(investments, 'RoundAlreadyExists');
  });

  it('refuses calls that do not come from the gateway', async function () {
    const { investments, owner } = await deployModule();
    await expect(investments.connect(owner).openRound(1, owner.address, ether(1)))
      .to.be.revertedWithCustomError(investments, 'NotGateway');
  });

  it('sends investments to the owner and closes the round at its target', async function () {
    const { investments, asGateway, owner, alice, bob } = await deployModule();
    await (await asGateway.openRound(1, owner.address, ether(3))).wait();

    const before = await ethers.provider.getBalance(owner.address);
    await (await asGateway.invest(1, alice.address, { value: ether(1) })).wait();
    await expect(asGateway.invest(1, bob.address, { value: ether(3) }))
      .to.be.revertedWithCustomError(investments, 'AmountAboveRemaining');
    await (await asGateway.invest(1, bob.address, { value: ether(2) })).wait();
    expect(await ethers.provider.getBalance(owner.address)).to.equal(before + ether(3));

    const round = await investments.getRound(1);
    expect(round.fundedAmount).to.equal(ether(3));
    expect(round.open).to.equal(false);
    expect(await investments.investorCount(1)).to.equal(2n);
    await expect(asGateway.invest(1, alice.address, { value: ether(1) }))
      .to.be.revertedWithCustomError(investments, 'RoundClosed');
  });

  it('takes income only once the round is closed, and splits it by what each put in', async function () {
    const { investments, asGateway, owner, stranger, alice, bob } = await deployModule();
    await (await asGateway.openRound(1, owner.address, ether(10))).wait();
    await (await asGateway.invest(1, alice.address, { value: ether(1) })).wait();
    await (await asGateway.invest(1, bob.address, { value: ether(3) })).wait();

    await expect(asGateway.payIncome(1, owner.address, { value: ether(1) }))
      .to.be.revertedWithCustomError(investments, 'RoundStillOpen');
    await expect(asGateway.closeRound(1, stranger.address))
      .to.be.revertedWithCustomError(investments, 'NotRoundCreator');
    await (await asGateway.closeRound(1, owner.address)).wait();

    await expect(asGateway.payIncome(1, stranger.address, { value: ether(1) }))
      .to.be.revertedWithCustomError(investments, 'NotRoundCreator');
    await (await asGateway.payIncome(1, owner.address, { value: ether(2) })).wait();

    expect(await investments.claimableBy(1, alice.address)).to.equal(ether(0.5));
    expect(await investments.claimableBy(1, bob.address)).to.equal(ether(1.5));

    const before = await ethers.provider.getBalance(bob.address);
    await (await asGateway.claimIncome(1, bob.address)).wait();
    expect(await ethers.provider.getBalance(bob.address)).to.equal(before + ether(1.5));
    await expect(asGateway.claimIncome(1, bob.address))
      .to.be.revertedWithCustomError(investments, 'NothingToClaim');

    await (await asGateway.payIncome(1, owner.address, { value: ether(4) })).wait();
    expect(await investments.claimableBy(1, alice.address)).to.equal(ether(1.5));
    expect(await investments.claimableBy(1, bob.address)).to.equal(ether(3));
  });
});
