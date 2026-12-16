# Retirement principal calculator

[Open the calculator](https://odinokov.github.io/FIRE/) · [Changelog](changelog.md) · [MIT license](LICENSE)

How much would you need invested **if you retired today**? FIRE estimates a starting balance in today's US dollars for a fixed number of annual withdrawals. The result depends strongly on the assumed distribution of returns.

In the HTML calculator, the withdrawal count and ages update as you type. Expand **Advanced settings** to edit market and inflation assumptions, insurance growth, the VOO price or the simulation seed. **Run with a new seed** is in the same section.

## Example

1. Enter monthly spending **excluding health insurance**. At $5,000 a month plus a $6,000 annual premium, the first withdrawal is $66,000 before any tax adjustment. At a 20% effective tax rate it is $82,500. Check the breakdown above Calculate.
2. If your $5,000 monthly budget already includes $500 of insurance, enter $4,500 and a $6,000 annual premium. At zero tax that gives $60,000 for year one.
3. Enter your age today and an **exclusive** end age. Ages 40 to 90 give 50 payments, starting now and ending at age 89. Ages 50 to 100 give the same result at the same seed. Age sets the horizon only.
4. Enter annual rates in **percentage points**. Type `10.33` for 10.33%. Choose a success target, then press Calculate. Keep the seed fixed when comparing scenarios. Use **Run with a new seed** for a fresh sample.

The model starts at the first withdrawal. It omits accumulation, inflation before retirement, mortality probabilities, contributions, pensions, other income and a terminal bequest. A path succeeds if every payment can be made, including when the last payment exhausts the balance.

## Inputs

Both interfaces require a value in every field. Zero spending or a zero premium is valid. The bounds are software limits. The defaults define an illustrative scenario.

| Input | Default | Supported range | Increment |
|---|---:|---:|---:|
| Monthly net spending excluding premiums | $5,000 | $0–100,000 | $0.01 |
| Annual net health premium | $6,000 | $0–100,000 | $0.01 |
| Retirement age today | 40 | 19–104 | 1 year |
| End age, strictly later | 90 | 20–105 | 1 year |
| Mean nominal simple return, arithmetic | 10.33% | 0–100% | 0.01 pp |
| Return standard deviation (SD) | 15.20% | 0–30% | 0.01 pp |
| Mean CPI inflation | 2.50% | 0–20% | 0.01 pp |
| CPI inflation SD | 1.00% | 0–10% | 0.01 pp |
| Annual premium growth | 5.00% | 0–20% | 0.01 pp |
| Effective tax on all withdrawals | 0% | 0–60% | 0.5 pp |
| Success target | 95% | 68–99.5% | 0.5 pp |
| VOO share price today, editable example | $663 | $0.01–100,000 | $0.01 |
| Simulation seed | 20261213 | 0–2,147,483,647 | 1 |

CPI means consumer price index. The unit pp means percentage points. The price is a manual input. Editing it updates only the approximate fractional share equivalent. The quote has no effect on the portfolio model. Editing an assumption invalidates the previous estimate.

## Reading the result

- **Estimated balance** is the smallest multiple of $1,000 that funds at least the chosen fraction of 10,000 fitting paths. The calculator verifies that the previous grid point fails for every positive estimate.
- **Initial gross withdrawal rate** equals the first withdrawal divided by that balance. It describes this scenario only.
- **95% Monte Carlo interval for the balance** measures how precisely those paths locate the target quantile. Both limits are rounded up to the same dollar grid.
- **Independent check** evaluates the same balance on 10,000 new paths without refitting. The HTML calculator warns if the observed success rate falls below the target. It keeps both simulated success rates and the 95% Wilson interval internal. Shiny still displays them.

Both intervals describe sampling error conditional on the model. They exclude uncertainty in the assumptions and future market structure. One payment, zero costs or fully deterministic cash flows use direct arithmetic without sampling intervals.

At seed `20261213`, the default JavaScript run estimates **$2,318,000** (95% Monte Carlo interval $2,265,000–$2,364,000). It funds 95.01% of fitting paths and 95.38% of new paths. R estimates **$2,295,000** ($2,242,000–$2,341,000) and funds 95.46% of new paths. The engines use different random number generators. Record the model version, engine, seed and inputs to reproduce a result.

## Sensitivity to assumptions

Raising the annual return SD from 15.2% to 19.7% increases the estimated balance by **57.67%** in this scenario. At a fixed $2.28 million, the share of funded paths falls from 95.09% to 84.43%.

Each row uses 2,000,000 independent JavaScript paths, a 50-year horizon, a 95% target and seed `20261213`. Only the named inputs change. Reusing the same shocks across rows makes comparisons less noisy. The amounts below show the continuous estimates and their 95% Monte Carlo intervals to the nearest dollar, before applying the app's $1,000 grid. The last column evaluates a prespecified balance.

| Scenario | Required balance | 95% MC interval | Survival at $2.28M |
|---|---:|---:|---:|
| Defaults | $2,270,100 | $2,266,809–$2,273,419 | 95.09% |
| Return SD 19.7% | $3,579,160 | $3,571,380–$3,586,555 | 84.43% |
| Mean return 8% | $3,627,986 | $3,621,666–$3,634,392 | 79.12% |
| Mean 8% and SD 19.7% | $6,278,800 | $6,262,211–$6,294,957 | 63.90% |
| Premium growth 2.5% | $2,151,612 | $2,148,667–$2,154,794 | 96.09% |

The larger sample explains why the first row differs from the default app run. Reproduce all five rows with `node tests/sensitivity.mjs --check`.

## Model and estimation

Let `M` be net monthly spending, `H` the annual premium, `h` its fixed annual growth rate and `τ` the effective withdrawal tax. At year `t`, beginning with year zero, the gross withdrawal is

```text
W(t) = [12 M × product(1 + inflation[j], j < t) + H × (1 + h)^t] / (1 − τ)
```

The empty product equals one. Each payment precedes that year's return. All gross returns are positive, so the minimum starting balance on each path is the sum of its discounted payments.

```text
C = sum(W(t) / product(1 + return[j], j < t), t = 0,…,T−1)
```

Only the first `T−1` returns and inflation rates matter. This also captures sequence risk. An early loss affects more subsequent payments than a late loss of the same size.

- Annual nominal simple returns are independent normal draws floored at −95%. Enter an arithmetic mean after any modeled fees. The model omits volatility clustering, jumps and changing market regimes.
- Annual inflation starts with a normal draw of mean `μ` and SD `s`. Subsequent values follow `(1−φ)μ + φ × previous inflation + s × sqrt(1−φ²) × Z`, with `φ = 0.6` and independent standard normal shocks `Z`. Inflation is floored at −50% before it enters the next step. Return and inflation shocks are independent. The specified means and SDs apply before clipping. Floors can change realized moments, especially at extreme settings.
- The two batches use disjoint pseudo-random draws. JavaScript uses Mulberry32 and Box–Muller. R uses Mersenne Twister and inversion. R draws by year and JavaScript draws by path.
- Sort the fitting costs. For target `p` and sample size `n`, take one-based rank `ceil(np)` using integer basis points, then round the cost up. Sub-cent tolerance absorbs floating-point noise at exact grid boundaries. The estimate and its interval have a $1 trillion reporting limit. A range error means the model exceeded its numerical support.
- For the [order-statistic interval](https://pmc.ncbi.nlm.nih.gov/articles/PMC6294150/), use ranks `qbinom(0.025,n,p)` and `qbinom(0.975,n,p)+1`, where [qbinom](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/Binomial.html) is the binomial quantile. At 95% and 10,000 paths the ranks are 9,457 and 9,543. Discrete ranks and ties can make coverage conservative. Only the fresh evaluation sample enters the [Wilson interval](https://www.itl.nist.gov/div898/handbook/prc/section2/prc241.htm).

## What the historical sources establish

No historical series is downloaded or fitted by this model. The defaults and stress values are explicit scenario choices. In particular, the model does not infer a return distribution from VOO, which [Vanguard](https://investor.vanguard.com/tools-calculators/etf-fund-comparison-tool?Ticker=voo) launched in 2010.

- The persistence estimates previously cited from [ECB Working Paper 370, page 15, note 6](https://www.ecb.europa.eu/pub/pdf/scpwps/ecbwp370.pdf#page=16) concern quarterly Greek wholesale prices. They cannot calibrate annual US CPI inflation. The coefficient 0.6 is an assumption.
- [BLS research on US total premiums](https://www.bls.gov/opub/mlr/2024/article/measuring-total-premium-inflation-for-health-insurance-in-the-cpi.htm) and [Milliman's retiree medical costs](https://www.milliman.com/en/insight/retiree-health-cost-index-2025) cover different concepts. Neither establishes a constant 50-year personal premium growth rate.
- For US 30-year historical windows, inflation-adjusted spending and 50% stocks, [Cooley, Hubbard and Walz (1998), Table 3](https://athenaconsulenza.it/wp-content/uploads/2025/05/Retirement-Savings-Choosing-a-withdrawal-rate-that-is-sustainable.pdf) report 95% and 76% success for 4% and 5% initial withdrawals, respectively (1926–1995, corporate bonds). [Pfau's update](https://retirementresearcher.com/safe-withdrawal-rates-for-retirement-and-the-trinity-study/) reports 100% and 68% (1926–2014, intermediate government bonds, beginning-of-year withdrawals). These historical fractions cannot be substituted for this simulator's 50-year probabilities.

## Run locally and reproduce the checks

Open `index.html` directly for an offline, browser-only calculation. It has no build step, external scripts, analytics or quote service. The hosted static page also calculates locally. Shiny sends inputs to its R process. With local Shiny this is your machine. With a hosted instance the operator's server receives the inputs.

```r
install.packages("shiny")
shiny::runApp("retirement_calculator.R")
```

For programmatic use in a separate R session, **supply rates as fractions**. The base R core accepts integer `sims` per batch from 1,000 to 20,000 (default 10,000), integer dollar `precision` from 1 to 1,000,000 (default 1,000) and an integer `rng` seed. The end age retains the argument name `death_age`.

```r
Sys.setenv(FIRE_CORE_ONLY = "1")
source("retirement_calculator.R", encoding = "UTF-8")
Sys.unsetenv("FIRE_CORE_ONLY")
required_principal(
  monthly_target = 5000, retire_age = 40, death_age = 90,
  nominal_return = 0.1033, return_sd = 0.152, cpi = 0.025, cpi_sd = 0.01,
  health_insurance_cpi = 0.05, annual_health_insurance_premium = 6000,
  tax_rate = 0, target = 0.95, rng = 20261213
)
```

From the repository root, use Node.js 24, R with Shiny and a Python virtual environment.

```sh
node --test tests/test.mjs
node tests/grid.mjs
node tests/sensitivity.mjs --check
Rscript tests/test.R
Rscript tests/shiny.R
python -m pip install playwright==1.60.0
python -m playwright install chromium
python tests/browser.py
python tests/shiny_browser.py
```

The suites use seven shared three-payment examples in [paths.csv](tests/paths.csv) and compare all 64 supported probability targets with [binomial ranks](tests/ranks.csv) computed with SciPy. The browser checks exercise both standalone HTML and a local Shiny server. [GitHub Actions](.github/workflows/tests.yml) runs these checks on pushes and pull requests.
