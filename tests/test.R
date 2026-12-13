# Run with Rscript tests/test.R from the repository root. No packages required.
Sys.setenv(FIRE_CORE_ONLY = "1")
source("retirement_calculator.R", encoding = "UTF-8")
defaults <- list(monthly_target = 5000, retire_age = 40, death_age = 90, nominal_return = 0.1033,
                 return_sd = 0.152, cpi = 0.025, cpi_sd = 0.01, health_insurance_cpi = 0.05,
                 annual_health_insurance_premium = 6000, tax_rate = 0, target = 0.95)
run <- function(...) do.call(required_principal, modifyList(defaults, list(...), keep.null = TRUE))
flat <- function(end, tax = 0) run(death_age = end, nominal_return = 0, return_sd = 0, cpi = 0,
                                   cpi_sd = 0, health_insurance_cpi = 0, tax_rate = tax)
fails <- function(expr) {
  result <- tryCatch({force(expr); FALSE}, error = function(e) TRUE)
  stopifnot(result)
}
stopifnot(run(death_age = 41)$principal == 66000,
          run(monthly_target = 4500, death_age = 41)$principal == 60000,
          flat(42)$principal == 132000, flat(42, .20)$principal == 165000,
          flat(90)$principal == 3300000, run(return_sd = 0, cpi_sd = 0)$principal == 938000,
          run(monthly_target = 0, annual_health_insurance_premium = 0)$principal == 0,
          run(death_age = 41, monthly_target = 0, annual_health_insurance_premium = .01)$principal == 1000,
          run(death_age = 41, tax_rate = .6, monthly_target = 1e5,
              annual_health_insurance_premium = 1e5)$principal == 3250000,
          grid_ceiling(66000.01, 1000) == 67000)
fails(run(death_age = 40.5))
fails(run(death_age = 40.00000001))
fails(run(retire_age = 90))
fails(run(death_age = 106))
fails(run(nominal_return = 10.33))
fails(run(nominal_return = .10331))
fails(run(monthly_target = NULL))
fails(run(annual_health_insurance_premium = NA_real_))
fails(run(cpi = c(.02, .03)))
fails(run(cpi_sd = .11))
fails(run(return_sd = .31))
fails(run(health_insurance_cpi = -1))
fails(run(tax_rate = .001))
fails(run(target = .999))
fails(run(sims = 0))
fails(run(sims = 10000.5))
fails(run(sims = 20001))
fails(run(precision = 0))
fails(run(precision = Inf))
fails(run(rng = -1))
fails(run(rng = 1e-8))
fails(run(rng = 2147483648))
fails(check_price(.001))
fails(grid_ceiling(1e12+1, 1000))
fails(run(retire_age = 19, death_age = 105, cpi = .2, nominal_return = 0,
          return_sd = 0, cpi_sd = 0, monthly_target = 1e5))

# Common fixtures check both engines against discounted nominal payment schedules.
paths <- read.csv("tests/paths.csv")
for (i in seq_len(nrow(paths))) {
  x <- paths[i, ]
  v <- path_costs(x$spending, x$premium, x$growth,
                  matrix(c(x$r0, x$r1), 1), matrix(c(x$pi0, x$pi1), 1))
  stopifnot(abs(v - x$cost) < 1e-7)
}
stopifnot(identical(path_costs(60000, 6000, .05, matrix(0, 10, 0), matrix(0, 10, 0)), rep(66000, 10)))
set.seed(12345)
costs <- simulate_costs(10000, 50, 60000, 6000, .05, .1033, .152, .025, .01)
ranks <- read.csv("tests/ranks.csv")
stopifnot(nrow(ranks) == 64)
last <- 0
for (i in seq_len(nrow(ranks))) {
  target <- ranks$bps[i] / 10000
  q <- fit_costs(costs, target, 1000)
  stopifnot(all(qbinom(c(.025,.975), 10000, target)+c(0,1) == c(ranks$lower[i], ranks$upper[i])),
            q$principal >= last, mean(covered(costs, q$principal)) >= target,
            mean(covered(costs, q$principal - 1000)) < target,
            q$interval[1] <= q$principal, q$principal <= q$interval[2])
  last <- q$principal
}
prior <- .Random.seed
a <- run()
stopifnot(identical(prior, .Random.seed), identical(a, run()),
          a$principal == 2295000, abs(a$fit_percent - 95.01) < 1e-8,
          abs(a$success_percent - 95.46) < 1e-8, all(a$principal_ci == c(2242000, 2341000)),
          run(return_sd = .197)$principal == 3638000,
          run(retire_age = 19, death_age = 105, sims = 1000, target = .995, rng = max_seed)$years == 86,
          run(rng = 0, sims = 1001)$principal > 0)
cat("R core passed including 64 target ranks, common paths and independent validation.\n")
