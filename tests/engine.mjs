// Exercise the exact standalone script without a browser or a second JS implementation.
import {readFileSync} from 'node:fs';
export const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const core = html.match(/<script id="engine">([\s\S]+?)<\/script>/)[1];
export const engine = Function(core + `
  return {SIMS, PHI, STEP, MAX_SEED, normalGenerator, pathCost, simulateCosts,
    quantileRanks, fitCosts, gridCeiling, successRate, requiredPrincipal, wilsonCI};
`)();
export const defaults = {
  monthlyTarget: 5000, retireAge: 40, deathAge: 90, nomReturn: .1033,
  returnSd: .152, cpi: .025, cpiSd: .01, healthPremium: 6000,
  healthCpi: .05, taxRate: 0, target: .95
};
export function fixture(name) {
  const [header, ...lines] = readFileSync(new URL(name, import.meta.url), 'utf8').trim().split(/\r?\n/);
  return lines.map(line => {
    const fields = line.split(',');
    return Object.fromEntries(header.split(',').map((key, i) => [key, Number(fields[i])]));
  });
}
