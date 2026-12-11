// Ready Pricing module. Tests the module on its own, with a stand-in gateway. The dApp's own
// AppGateway.test.js covers how its booking quote uses it.
const { expect } = require('chai');
const { ethers, upgrades } = require('hardhat');

describe('Pricing module', function () {
  const ether = (value) => ethers.parseEther(String(value));

  async function deployModule() {
    const [admin, owner, otherOwner, stranger] = await ethers.getSigners();
    const gateway = await (await ethers.getContractFactory('PricingGatewayHarness')).deploy();
    const pricing = await upgrades.deployProxy(
      await ethers.getContractFactory('AssetPricingMain'),
      [admin.address],
      { kind: 'uups' }
    );
    await (await pricing.setGateway(await gateway.getAddress())).wait();
    await (await gateway.setPricingMain(await pricing.getAddress())).wait();
    return { pricing, gateway, admin, owner, otherOwner, stranger };
  }

  it('keeps each owner apart', async function () {
    const { pricing, gateway, owner, otherOwner } = await deployModule();

    await expect(gateway.connect(owner).setDurationDiscounts(3, 7, 30))
      .to.emit(pricing, 'DurationDiscountsSet')
      .withArgs(owner.address, 3, 7, 30);

    const own = await gateway.getDurationDiscounts(owner.address);
    expect([own.discount3Days, own.discount7Days, own.discount30Days]).to.deep.equal([3n, 7n, 30n]);
    const other = await gateway.getDurationDiscounts(otherOwner.address);
    expect([other.discount3Days, other.discount7Days, other.discount30Days]).to.deep.equal([0n, 0n, 0n]);
  });

  it('takes the longest step a booking reaches, and nothing below 3 days', async function () {
    const { gateway, owner } = await deployModule();
    await (await gateway.connect(owner).setDurationDiscounts(3, 7, 30)).wait();

    const cases = [[1, 0n], [2, 0n], [3, 3n], [6, 3n], [7, 7n], [29, 7n], [30, 30n], [90, 30n]];
    for (const [days, percent] of cases) {
      expect(await gateway.durationDiscountPercent(owner.address, days)).to.equal(percent);
    }
  });

  it('treats a step left at 0 as no step, so a longer booking keeps the shorter discount', async function () {
    const { gateway, owner } = await deployModule();
    await (await gateway.connect(owner).setDurationDiscounts(3, 7, 0)).wait();
    for (const [days, percent] of [[2, 0n], [3, 3n], [7, 7n], [29, 7n], [30, 7n], [90, 7n]]) {
      expect(await gateway.durationDiscountPercent(owner.address, days)).to.equal(percent);
    }

    await (await gateway.connect(owner).setDurationDiscounts(3, 0, 0)).wait();
    for (const [days, percent] of [[3, 3n], [7, 3n], [30, 3n]]) {
      expect(await gateway.durationDiscountPercent(owner.address, days)).to.equal(percent);
    }

    await (await gateway.connect(owner).setDurationDiscounts(0, 7, 0)).wait();
    for (const [days, percent] of [[3, 0n], [6, 0n], [7, 7n], [45, 7n]]) {
      expect(await gateway.durationDiscountPercent(owner.address, days)).to.equal(percent);
    }
  });

  it('takes the discount off the price', async function () {
    const { gateway, owner } = await deployModule();
    await (await gateway.connect(owner).setDurationDiscounts(3, 7, 30)).wait();

    const [discounted, discount] = await gateway.quote(owner.address, ether(1400), 7);
    expect(discount).to.equal(ether(98));
    expect(discounted).to.equal(ether(1302));
  });

  it('refuses a discount above 100%', async function () {
    const { pricing, gateway, owner } = await deployModule();
    await expect(gateway.connect(owner).setDurationDiscounts(3, 7, 101))
      .to.be.revertedWithCustomError(pricing, 'DiscountTooHigh')
      .withArgs(101);
  });

  it('refuses calls that do not come from the gateway', async function () {
    const { pricing, stranger } = await deployModule();
    await expect(pricing.connect(stranger).setDurationDiscounts(stranger.address, 1, 2, 3))
      .to.be.revertedWithCustomError(pricing, 'NotGateway');
  });

  it('charges the full price until the module is connected, and refuses its reads', async function () {
    const { owner } = await deployModule();
    const bare = await (await ethers.getContractFactory('PricingGatewayHarness')).deploy();

    const [discounted, discount] = await bare.quote(owner.address, ether(100), 30);
    expect(discounted).to.equal(ether(100));
    expect(discount).to.equal(0n);
    await expect(bare.getDurationDiscounts(owner.address))
      .to.be.revertedWithCustomError(bare, 'PricingModuleNotConnected');
  });
});
