import test from 'node:test';
import assert from 'node:assert/strict';
import {engine as E, defaults as d, fixture} from './engine.mjs';

const flat = {nomReturn: 0, returnSd: 0, cpi: 0, cpiSd: 0, healthCpi: 0};
const run = (change = {}, seed = 20261213) => E.requiredPrincipal({...d,...change}, seed);
const near = (a,b,epsilon=1e-7) => assert(Math.abs(a-b) < epsilon, a + ' differs from ' + b);

test('unavailable or unsafe inputs fail before allocating paths', () => {
  for (const key of Object.keys(d)) {
    for (const v of [undefined, null, NaN, Infinity, '', [1]]) assert.throws(() => run({[key]:v}));
  }
  const invalid = {
    retireAge: [18,40.1,40.00000001,105], deathAge: [40,40.5,106], monthlyTarget: [-1,1.001,100001],
    healthPremium: [-1,100001], healthCpi: [-.01,.201], cpi: [-.01,.21], cpiSd: [-.1,.11],
    nomReturn: [10.33,-.01,.10331], returnSd: [-.1,.31], vooPrice: [0,.001,100001],
    taxRate: [.001,.605,1], target: [0,.67,.999,.951,1]
  };
  for (const [k,vals] of Object.entries(invalid))
    for (const v of vals) assert.throws(() => run({[k]:v}), k);
  for (const v of [-1,1.5,.00000001,NaN,2147483648]) assert.throws(() => run({},v));
});

test('immediate withdrawals, tax, zero spending and grid ties', () => {
  assert.equal(run({deathAge:41}).principal,66000);
  assert.equal(run({deathAge:41,taxRate:.2}).grossNeed,82500);
  assert.equal(run({...flat,deathAge:42}).principal,132000);
  assert.equal(run({...flat,deathAge:42,taxRate:.2}).principal,165000);
  assert.equal(run(flat).principal,3300000);
  assert.equal(run({returnSd:0,cpiSd:0}).principal,938000);
  assert.equal(run({monthlyTarget:4500,deathAge:41}).principal,60000);
  assert.equal(run({monthlyTarget:0,healthPremium:0}).principal,0);
  assert.equal(run({monthlyTarget:0,healthPremium:.01,deathAge:41}).principal,1000);
  assert.equal(run({healthPremium:0,returnSd:0,nomReturn:.05,cpi:.05,cpiSd:0}).principal,3000000);
  assert.equal(E.gridCeiling(66000.01),67000);
  assert.throws(() => E.gridCeiling(1e12+1), /range/);
  assert.throws(() => E.gridCeiling(Infinity), /range/);
});

test('fixed paths agree with independently discounted nominal withdrawals', () => {
  for (const x of fixture('paths.csv'))
    near(E.pathCost(x.spending,x.premium,x.growth,[x.r0,x.r1],[x.pi0,x.pi1]),x.cost);
});

test('every allowed target matches reference binomial ranks and minimality', () => {
  const sample = E.simulateCosts(d, E.normalGenerator(12345), E.SIMS);
  const rows = fixture('ranks.csv');
  assert.equal(rows.length,64);
  let min = 0;
  for (const {bps,lower,upper} of rows) {
    const p = bps/10000;
    assert.deepEqual(E.quantileRanks(E.SIMS,p), [lower,upper]);
    const fit = E.fitCosts(sample.slice(),p);
    assert(fit.principal >= min);
    assert(E.successRate(sample,fit.principal) >= p);
    assert(E.successRate(sample,fit.principal-1000) < p);
    assert(fit.amountCI[0] <= fit.principal && fit.amountCI[1] >= fit.principal);
    min = fit.principal;
  }
  assert.throws(() => E.quantileRanks(10,.995), /Too few/);
});

test('frozen fit, independent check and reproducible repricing', () => {
  const a = run();
  assert.equal(a.principal,2318000);
  assert.deepEqual(a.amountCI,[2265000,2364000]);
  assert.deepEqual(a,run({retireAge:50,deathAge:100,vooPrice:400}));
  assert.notDeepEqual(a,run({},1));
  const stream = E.normalGenerator(a.seed);
  const fit = E.simulateCosts(d,stream,E.SIMS);
  const check = E.simulateCosts(d,stream,E.SIMS);
  assert.equal(a.fitRate,E.successRate(fit,a.principal));
  assert.equal(a.pHat,E.successRate(check,a.principal));
  assert.equal(a.pHat,.9538);
  near(a.ci[0],.9495085253373826);
  near(a.ci[1],.9577429577413913);
  assert(a.fitRate !== a.pHat);
  assert.equal(E.wilsonCI(0,E.SIMS)[0],0);
});

test('distributional controls, numerical limits and long horizon', () => {
  const costs = E.simulateCosts(d,E.normalGenerator(12345),100000);
  near(E.successRate(costs,2280000),.9511,.004);
  const stress = E.simulateCosts({...d,returnSd:.197},E.normalGenerator(12345),100000);
  near(E.successRate(stress,2280000),.8442,.006);
  const ratio = stress.sort()[94999]/costs.sort()[94999];
  assert(ratio > 1.50 && ratio < 1.65);
  assert(run({retireAge:19,deathAge:105,target:.995},E.MAX_SEED).yrs===86);
  assert.equal(run({deathAge:41,healthPremium:100000,monthlyTarget:100000,taxRate:.60},0).principal,3250000);
  assert.throws(() => run({...flat,retireAge:19,deathAge:105,cpi:.20,monthlyTarget:100000}),/range/);
});
