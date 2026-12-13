// Common random numbers across the 50-year scenarios. No fitting / holdout
// split is needed for an externally specified amount of $2,280,000.
import {engine, defaults} from './engine.mjs';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
const n = 2_000_000;
const seed = 20261213;
const price = 2280000;
const [lo, hi] = engine.quantileRanks(n, defaults.target);
const dollars = x => '$' + Math.round(x).toLocaleString('en-US');
const lines = [
  '| Scenario | Required balance | 95% MC interval | Survival at $2.28M |',
  '|---|---:|---:|---:|'
];
let base;
for (const [label, overrides] of [
  ['Defaults', {}], ['Return SD 19.7%', {returnSd: .197}],
  ['Mean return 8%', {nomReturn: .08}], ['Mean 8% and SD 19.7%', {nomReturn: .08, returnSd: .197}],
  ['Premium growth 2.5%', {healthCpi: .025}]
]) {
  const costs = engine.simulateCosts({...defaults, ...overrides}, engine.normalGenerator(seed), n);
  costs.sort();
  const estimate = costs[Math.ceil(n * defaults.target) - 1];
  const interval = dollars(costs[lo-1]) + '–' + dollars(costs[hi-1]);
  if (!base) base = estimate;
  lines.push('| ' + [label, dollars(estimate), interval, (100 * engine.successRate(costs, price)).toFixed(2) + '%'].join(' | ') + ' |');
  if (overrides.returnSd === .197 && !overrides.nomReturn)
    console.log('Relative change at 19.7% SD', (100 * (estimate / base - 1)).toFixed(2) + '%');
}
console.log(lines.join('\n'));
if (process.argv.includes('--check')) {
  const doc = readFileSync(new URL('../README.md', import.meta.url), 'utf8');
  assert(doc.includes(lines.join('\n')), 'Regenerate the sensitivity table in README.md');
}
