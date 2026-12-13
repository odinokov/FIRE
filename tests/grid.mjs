// Repeat the original rounding audit on the new model. Check the balance
// against the unrounded path costs without using the engine's successRate.
import {engine, defaults} from './engine.mjs';
import assert from 'node:assert/strict';

const trials = 1000;
const n = 10000;
const targetCount = 9500;
for (let seed = 0; seed < trials; seed++) {
  const paths = engine.simulateCosts(defaults, engine.normalGenerator(seed), n);
  const {principal} = engine.fitCosts(paths, 0.95);
  let funded = 0, previous = 0;
  for (const cost of paths) {
    if (cost <= principal) funded++;
    if (cost <= principal - 1000) previous++;
  }
  assert.equal(principal % 1000, 0, 'Off grid at seed ' + seed);
  assert(funded >= targetCount, 'Below target at seed ' + seed);
  assert(previous < targetCount, 'Excess balance at seed ' + seed);
}
console.log('All 1,000 default fits passed at the chosen amount and failed one grid step lower.');
