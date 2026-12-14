// Ready Referral module. Tests the module on its own, with a stand-in gateway. The dApp's own
// AppGateway.test.js covers how its booking uses it.
const { expect } = require('chai');
const { ethers, upgrades } = require('hardhat');

describe('Referral module', function () {
  const Action = { JoinedWithCode: 0n, InvitedJoined: 1n, BookingCompleted: 2n, InvitedBookingCompleted: 3n };

  async function deployModule({ named = true } = {}) {
    const [platform, admin, inviter, invited, stranger] = await ethers.getSigners();
    const gateway = await (await ethers.getContractFactory('ReferralGatewayHarness')).deploy();
    const referral = await upgrades.deployProxy(
      await ethers.getContractFactory('AssetReferralMain'),
      [platform.address],
      { kind: 'uups' }
    );
    await (await referral.setGateway(await gateway.getAddress())).wait();
    await (await gateway.setReferralMain(await referral.getAddress())).wait();
    if (named) {
      await (await referral.setReferralAdmin(admin.address)).wait();
    }
    return { referral, gateway, platform, admin, inviter, invited, stranger };
  }

  async function codeOf(gateway, signer) {
    await (await gateway.connect(signer).createReferralCode()).wait();
    return (await gateway.getReferralAccount(signer.address)).code;
  }

  it('gives a user one code, the same every time, owned by them', async function () {
    const { referral, gateway, inviter } = await deployModule();
    await expect(gateway.connect(inviter).createReferralCode()).to.emit(referral, 'ReferralCodeCreated');
    const code = (await gateway.getReferralAccount(inviter.address)).code;
    expect(code).to.not.equal('0x00000000');

    await expect(gateway.connect(inviter).createReferralCode()).to.not.emit(referral, 'ReferralCodeCreated');
    expect((await gateway.getReferralAccount(inviter.address)).code).to.equal(code);
    expect(await gateway.referralCodeOwner(code)).to.equal(inviter.address);
  });

  it('gives both sides points for a code, waiting until claimed', async function () {
    const { gateway, inviter, invited } = await deployModule();
    const code = await codeOf(gateway, inviter);

    await (await gateway.connect(invited).applyReferralCode(code)).wait();

    const newcomer = await gateway.getReferralAccount(invited.address);
    expect(newcomer.invitedBy).to.equal(inviter.address);
    expect(newcomer.readyToClaim).to.equal(50n);
    expect(newcomer.points).to.equal(0n);
    expect(newcomer.code).to.not.equal('0x00000000');

    const host = await gateway.getReferralAccount(inviter.address);
    expect(host.invitedCount).to.equal(1n);
    expect(host.readyToClaim).to.equal(50n);

    const waiting = await gateway.getReferralReadyToClaim(invited.address);
    expect(waiting.map((entry) => entry.action)).to.deep.equal([Action.JoinedWithCode]);
    expect(waiting[0].other).to.equal(inviter.address);
  });

  it("refuses an unknown code, one's own code, and a second code", async function () {
    const { referral, gateway, inviter, invited, stranger } = await deployModule();
    const code = await codeOf(gateway, inviter);
    const otherCode = await codeOf(gateway, stranger);

    await expect(gateway.connect(invited).applyReferralCode('0x12345678'))
      .to.be.revertedWithCustomError(referral, 'ReferralCodeNotFound');
    await expect(gateway.connect(inviter).applyReferralCode(code))
      .to.be.revertedWithCustomError(referral, 'OwnReferralCode');

    await (await gateway.connect(invited).applyReferralCode(code)).wait();
    await expect(gateway.connect(invited).applyReferralCode(otherCode))
      .to.be.revertedWithCustomError(referral, 'ReferralCodeAlreadyApplied');
  });

  it('gives points for a completed booking to the guest and the inviter, once per booking', async function () {
    const { gateway, inviter, invited, stranger } = await deployModule();
    await (await gateway.connect(invited).applyReferralCode(await codeOf(gateway, inviter))).wait();

    await (await gateway.completeBooking(invited.address, 7)).wait();
    await (await gateway.completeBooking(invited.address, 7)).wait();
    await (await gateway.completeBooking(stranger.address, 8)).wait();

    expect((await gateway.getReferralAccount(invited.address)).readyToClaim).to.equal(100n);
    expect((await gateway.getReferralAccount(inviter.address)).readyToClaim).to.equal(150n);
    expect((await gateway.getReferralAccount(stranger.address)).readyToClaim).to.equal(50n);

    const fromBooking = (await gateway.getReferralReadyToClaim(inviter.address))[1];
    expect(fromBooking.action).to.equal(Action.InvitedBookingCompleted);
    expect(fromBooking.bookingId).to.equal(7n);
    expect(fromBooking.other).to.equal(invited.address);
  });

  it('moves waiting points to the balance on claim and keeps them as history', async function () {
    const { referral, gateway, inviter, invited } = await deployModule();
    await (await gateway.connect(invited).applyReferralCode(await codeOf(gateway, inviter))).wait();
    await (await gateway.completeBooking(invited.address, 1)).wait();

    await expect(gateway.connect(invited).claimReferralPoints())
      .to.emit(referral, 'ReferralPointsClaimed')
      .withArgs(invited.address, 100n, 100n);

    const account = await gateway.getReferralAccount(invited.address);
    expect(account.points).to.equal(100n);
    expect(account.readyToClaim).to.equal(0n);
    expect(await gateway.getReferralReadyToClaim(invited.address)).to.have.length(0);
    const history = await gateway.getReferralHistory(invited.address);
    expect(history.map((entry) => entry.action)).to.deep.equal([Action.JoinedWithCode, Action.BookingCompleted]);

    await expect(gateway.connect(invited).claimReferralPoints())
      .to.be.revertedWithCustomError(referral, 'NothingToClaim');
  });

  it('takes the level discount off the price once the claimed points reach it', async function () {
    const { gateway, admin, invited } = await deployModule();
    await (await gateway.connect(admin).setReferralPoints({
      joinedWithCode: 0, invitedJoined: 0, bookingCompleted: 600, invitedBookingCompleted: 0,
    })).wait();

    let [discounted, discount] = await gateway.connect(invited).quote(1000);
    expect([discounted, discount]).to.deep.equal([1000n, 0n]);

    await (await gateway.completeBooking(invited.address, 1)).wait();
    [discounted] = await gateway.connect(invited).quote(1000);
    expect(discounted).to.equal(1000n); // earned, not claimed: no level yet

    await (await gateway.connect(invited).claimReferralPoints()).wait();
    const account = await gateway.getReferralAccount(invited.address);
    expect([account.level, account.discountPercent]).to.deep.equal([1n, 3n]);
    [discounted, discount] = await gateway.connect(invited).quote(1000);
    expect([discounted, discount]).to.deep.equal([970n, 30n]);

    // A guest-less read, as a quote made without a wallet, takes nothing off.
    expect(await gateway.referralDiscountPercent(ethers.ZeroAddress)).to.equal(0n);
  });

  it('lets only the dApp owner change points and levels, and keeps levels in order', async function () {
    const { referral, gateway, admin, stranger } = await deployModule();
    const points = { joinedWithCode: 10, invitedJoined: 20, bookingCompleted: 30, invitedBookingCompleted: 40 };
    const levels = [
      { fromPoints: 0, discountPercent: 0 },
      { fromPoints: 100, discountPercent: 2 },
      { fromPoints: 200, discountPercent: 4 },
      { fromPoints: 300, discountPercent: 8 },
    ];

    await expect(gateway.connect(stranger).setReferralPoints(points))
      .to.be.revertedWithCustomError(referral, 'NotReferralAdmin');
    await expect(gateway.connect(stranger).setReferralLevels(levels))
      .to.be.revertedWithCustomError(referral, 'NotReferralAdmin');

    await (await gateway.connect(admin).setReferralPoints(points)).wait();
    await (await gateway.connect(admin).setReferralLevels(levels)).wait();
    const settings = await gateway.getReferralSettings();
    expect(settings.points.invitedBookingCompleted).to.equal(40n);
    expect(settings.levels[3].fromPoints).to.equal(300n);
    expect(settings.admin).to.equal(admin.address);

    const unordered = levels.map((level) => ({ ...level }));
    unordered[2].fromPoints = 100;
    await expect(gateway.connect(admin).setReferralLevels(unordered))
      .to.be.revertedWithCustomError(referral, 'ReferralLevelsOutOfOrder');
    const notFromZero = levels.map((level) => ({ ...level }));
    notFromZero[0].fromPoints = 1;
    await expect(gateway.connect(admin).setReferralLevels(notFromZero))
      .to.be.revertedWithCustomError(referral, 'ReferralLevelsOutOfOrder');
    const tooMuch = levels.map((level) => ({ ...level }));
    tooMuch[3].discountPercent = 101;
    await expect(gateway.connect(admin).setReferralLevels(tooMuch))
      .to.be.revertedWithCustomError(referral, 'ReferralDiscountTooHigh');
  });

  it('lets anybody change the programme of a dApp with no owner, and only the platform name one', async function () {
    const { referral, gateway, admin, stranger } = await deployModule({ named: false });
    const points = { joinedWithCode: 1, invitedJoined: 2, bookingCompleted: 3, invitedBookingCompleted: 4 };

    expect((await gateway.getReferralSettings()).admin).to.equal(ethers.ZeroAddress);
    await (await gateway.connect(stranger).setReferralPoints(points)).wait();
    expect((await gateway.getReferralSettings()).points.invitedBookingCompleted).to.equal(4n);

    await expect(referral.connect(stranger).setReferralAdmin(stranger.address)).to.be.reverted;
    await (await referral.setReferralAdmin(admin.address)).wait();
    await expect(gateway.connect(stranger).setReferralPoints(points))
      .to.be.revertedWithCustomError(referral, 'NotReferralAdmin');
  });

  it('accepts module calls only from its gateway', async function () {
    const { referral, stranger } = await deployModule();
    await expect(referral.connect(stranger).ensureCode(stranger.address))
      .to.be.revertedWithCustomError(referral, 'NotGateway');
    await expect(referral.connect(stranger).bookingCompleted(stranger.address, 1))
      .to.be.revertedWithCustomError(referral, 'NotGateway');
  });

  it('leaves bookings alone until the module is connected', async function () {
    const gateway = await (await ethers.getContractFactory('ReferralGatewayHarness')).deploy();
    const [, guest] = await ethers.getSigners();
    const [discounted, discount] = await gateway.connect(guest).quote(1000);
    expect([discounted, discount]).to.deep.equal([1000n, 0n]);
    await (await gateway.completeBooking(guest.address, 1)).wait();
    await expect(gateway.getReferralAccount(guest.address))
      .to.be.revertedWithCustomError(gateway, 'ReferralModuleNotConnected');
  });
});
