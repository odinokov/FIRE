# Changelog

## 2026-12-16 · HTML calculator

- Remove both simulated success rates and the Wilson interval from the results. Keep the independent check and its below-target warning.
- Show the withdrawal count and age range as the user edits either age. Use the same wording in the result.
- Group the main inputs and first withdrawal breakdown in one form. Keep a summary of rates visible when advanced settings are closed.
- Reveal invalid settings on submission. Test age changes, hidden inputs and both layouts in Chromium.
- No changes to the numerical model or Shiny app.

## 2.0.0 · 2026-12-13

Changes since [the audited revision](https://github.com/odinokov/FIRE/commit/9994730453638f882e5cfe2707520e86fcbce389). The identifiers below correspond to the 14 audit findings.

### Migration

- Both interfaces accept percentage points. Enter `10.33` for a 10.33% return. In R code, keep using fractional rates such as `0.1033`.
- The valuation date is retirement today. Enter monthly spending excluding the separate health premium. The end age is exclusive.
- Both apps default to seed `20261213`. For a new sample, choose **Run with a new seed**. R callers must pass an integer seed or omit `rng`. The previous `rng = NULL` is unsupported.
- In R, `success_percent` and `success_ci` now describe an independent evaluation sample. Use `fit_percent` for the fitting sample and `principal_ci` for the balance interval. Results change with the new estimator and sampling design.

### Calculations

- **F04** Replaced antithetic pairs with two independent batches of 10,000 paths. Report a binomial rank interval for the balance and a Wilson interval for the frozen balance's success probability on new paths. Keep below-target checks visible.
- **F05** Replaced bisection with discounted path costs and an empirical quantile. Round up once and verify that the preceding $1,000 increment fails for every positive estimate.
- **F06** Handle one-year and deterministic scenarios directly in both engines. One year at default costs requires exactly $66,000.
- **F12** Bound ages, rates, monetary inputs, sample sizes, seeds and dollar increments before simulation. Distinguish estimates outside the $1 trillion limit from failure to fund a path.

### Inputs and results

- **F01** Reject missing values, fractional ages, invalid increments and nonfinite inputs. Keep explicit zero budgets valid.
- **F02** Use one valuation date for spending, premiums, the share quote and the required balance. Display the number and timing of withdrawals.
- **F07** Separate premiums from spending and preview the first gross withdrawal, including tax.
- **F08** Invalidate stale estimates on model changes. Cache the estimate for quote-only edits and support replay by seed.
- **F09** Add synchronized numeric alternatives to both HTML sliders, percentage text for assistive technology and keyboard controls.
- **F13** Label the initial gross withdrawal rate and price-based approximate share equivalent. Remove any implication of a guaranteed withdrawal rate.
- **F14** Align input increments and result fields across HTML and Shiny. Document local and server-side data handling and the different random number generators.

### Evidence and tests

- **F03** Publish five reproducible 2,000,000-path scenarios. Raising return SD from 15.2% to 19.7% raises the estimated balance by 57.67% under the other defaults.
- **F10** Identify defaults as scenario assumptions. Correct the inflation series and distinguish the original Trinity study from Pfau's update.
- **F11** Add JavaScript, R, Shiny and Chromium tests, shared path and binomial-rank fixtures, a 1,000-seed grid check and automated verification of the [sensitivity table](README.md#sensitivity-to-assumptions). Run the suite on pushes and pull requests.
