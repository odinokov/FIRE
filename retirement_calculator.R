# Retirement Principal Calculator. The core below requires only base R and stats.
# All core rates are fractions. The Shiny interface uses percentage points.
model_version <- "2.0.0"
max_seed <- 2147483647

checked <- function(x, label, min_val, max_val, step) {
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x) ||
      x < min_val || x > max_val ||
      (step == 1 && x != floor(x)) || abs(x / step - round(x / step)) > 1e-7)
    stop(label, " is missing or outside its supported range or increment.", call. = FALSE)
  x
}

check_price <- function(x) checked(x, "Share price", 0.01, 100000, 0.01)

# With nonnegative cash flows and positive gross returns, the minimum is
# the sum of discounted withdrawals. Only yrs - 1 updates affect that sum.
path_costs <- function(general, premium, health_cpi, rets, inflation) {
  n <- nrow(rets)
  total <- rep(general + premium, n)
  for (t in seq_len(ncol(rets))) {
    general <- general * ((1 + inflation[, t]) / (1 + rets[, t]))
    premium <- premium * ((1 + health_cpi) / (1 + rets[, t]))
    total <- total + (general + premium)
  }
  if (any(!is.finite(total)) || any(total < 0))
    stop("Calculation exceeded numerical limits.", call. = FALSE)
  total
}

simulate_costs <- function(sims, yrs, general, premium, health_cpi, mu, sigma, cpi, cpi_sd) {
  periods <- yrs - 1L
  rets <- matrix(pmax(rnorm(sims * periods, mu, sigma), -0.95), sims, periods)
  inflation <- matrix(0, sims, periods)
  phi <- 0.6
  innovation <- cpi_sd * sqrt(1 - phi^2)
  for (t in seq_len(periods)) {
    pi_t <- if (t == 1L) rnorm(sims, cpi, cpi_sd) else
      (1 - phi) * cpi + phi * inflation[, t - 1L] + rnorm(sims, 0, innovation)
    inflation[, t] <- pmax(pi_t, -0.50)
  }
  path_costs(general, premium, health_cpi, rets, inflation)
}

covered <- function(costs, amount) {
  costs <= amount + pmin(0.0001, 128 * .Machine$double.eps * abs(amount))
}

grid_ceiling <- function(costs, step) {
  if (any(!is.finite(costs)) || any(costs < 0) || any(costs > 1e12))
    stop("The estimate or its interval exceeds the supported $1 trillion range.", call. = FALSE)
  lower <- floor(costs / step) * step
  ans <- ifelse(covered(costs, lower), lower, lower + step)
  if (any(ans > 1e12)) stop("Rounded balance exceeds the supported range.", call. = FALSE)
  ans
}

fit_costs <- function(costs, target, precision) {
  n <- length(costs)
  bps <- round(target * 10000)
  target <- bps / 10000
  k <- ceiling(bps * n / 10000)
  costs <- sort(costs)
  principal <- grid_ceiling(costs[k], precision)
  fit <- mean(covered(costs, principal))
  if (fit < target || (principal > 0 && mean(covered(costs, principal - precision)) >= target))
    stop("Could not verify the minimum supported balance.", call. = FALSE)
  # Central binomial ranks for the population quantile, using one-based indexing.
  ranks <- qbinom(c(0.025, 0.975), n, target) + c(0, 1)
  if (any(ranks < 1 | ranks > n)) stop("Too few paths for this interval.")
  list(principal = principal, fit = fit, interval = grid_ceiling(costs[ranks], precision))
}

wilson_ci <- function(p, n) {
  z <- qnorm(0.975)
  denom <- 1 + z^2 / n
  center <- (p + z^2 / (2 * n)) / denom
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / denom
  pmin(1, pmax(0, c(center - half, center + half)))
}

required_principal <- function(
    monthly_target, retire_age, death_age, nominal_return, return_sd,
    cpi, cpi_sd, health_insurance_cpi, annual_health_insurance_premium,
    tax_rate, sims = 10000L, target = 0.95, precision = 1000, rng = 20261213L
) {
  checked(monthly_target, "Monthly spending", 0, 100000, 0.01)
  checked(annual_health_insurance_premium, "Annual premium", 0, 100000, 0.01)
  checked(retire_age, "Retirement age", 19, 104, 1)
  checked(death_age, "End age", 20, 105, 1)
  if (death_age <= retire_age) stop("End age must exceed retirement age.", call. = FALSE)
  checked(nominal_return, "Mean return", 0, 1, 0.0001)
  checked(return_sd, "Return SD", 0, 0.30, 0.0001)
  checked(cpi, "Mean inflation", 0, 0.20, 0.0001)
  checked(cpi_sd, "Inflation SD", 0, 0.10, 0.0001)
  checked(health_insurance_cpi, "Premium growth", 0, 0.20, 0.0001)
  checked(tax_rate, "Withdrawal tax", 0, 0.60, 0.005)
  checked(target, "Success target", 0.68, 0.995, 0.005)
  checked(sims, "Simulation count", 1000, 20000, 1)
  checked(precision, "Dollar grid", 1, 1000000, 1)
  checked(rng, "Seed", 0, max_seed, 1)
  yrs <- as.integer(death_age - retire_age)
  general <- 12 * monthly_target / (1 - tax_rate)
  premium <- annual_health_insurance_premium / (1 - tax_rate)
  exact <- yrs == 1L || general + premium == 0 ||
    (return_sd == 0 && (cpi_sd == 0 || monthly_target == 0))

  if (exact) {
    cost <- path_costs(general, premium, health_insurance_cpi,
                       matrix(nominal_return, 1, yrs - 1L), matrix(cpi, 1, yrs - 1L))
    principal <- grid_ceiling(cost, precision)
    interval <- rep(principal, 2)
    fit <- success <- 1
    ci <- c(1, 1)
  } else {
    # Preserve the caller's RNG state, including Shiny's process-wide stream.
    old_seed <- get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
    on.exit({
      if (is.null(old_seed)) rm(".Random.seed", envir = .GlobalEnv)
      else assign(".Random.seed", old_seed, envir = .GlobalEnv)
    }, add = TRUE)
    set.seed(rng, kind = "Mersenne-Twister", normal.kind = "Inversion")
    draw <- function() simulate_costs(sims, yrs, general, premium, health_insurance_cpi,
                                      nominal_return, return_sd, cpi, cpi_sd)
    fitted <- fit_costs(draw(), target, precision)
    principal <- fitted$principal
    interval <- fitted$interval
    fit <- fitted$fit
    # The second independent batch evaluates the frozen balance exactly once.
    success <- mean(covered(draw(), principal))
    ci <- wilson_ci(success, sims)
  }
  list(principal = principal, gross_annual_need = general + premium,
       principal_ci = interval, fit_percent = 100 * fit,
       success_percent = 100 * success, success_ci = 100 * ci,
       retire_age = retire_age, years = yrs, target = target, seed = rng,
       exact = exact, sims = sims)
}

# The app runs in the same file. Source with FIRE_CORE_ONLY=1 for base R tests.
usd <- function(x, digits = 0L) {
  paste0("$", formatC(x, format = "f", digits = digits, big.mark = ",", decimal.mark = "."))
}

fire_ui <- function() {
  fluidPage(
    titlePanel("How much to retire today?"),
    p("Use today's US dollars. Enter 10.33 for 10.33%. The first annual withdrawal is due now."),
    sidebarLayout(
      sidebarPanel(
        h4("Spending and horizon"),
        numericInput("monthly_target", "Net monthly spending excluding health premiums ($)", 5000, 0, 100000, 0.01),
        numericInput("retire_age", "Your age at retirement today", 40, 19, 104, 1),
        numericInput("death_age", "End age (exclusive)", 90, 20, 105, 1),
        h4("Markets and inflation"),
        numericInput("nom_return", "Arithmetic annual return (%)", 10.33, 0, 100, 0.01),
        numericInput("return_sd", "Annual return SD (%)", 15.2, 0, 30, 0.01),
        numericInput("cpi", "Mean annual CPI inflation (%)", 2.5, 0, 20, 0.01),
        numericInput("cpi_sd", "Annual CPI inflation SD (%)", 1, 0, 10, 0.01),
        h4("Health insurance"),
        numericInput("annual_health_prem", "Annual premium ($)", 6000, 0, 100000, 0.01),
        numericInput("health_cpi", "Annual premium growth (%)", 5, 0, 20, 0.01),
        h4("Simulation settings"),
        numericInput("tax_rate", "Effective withdrawal tax (%)", 0, 0, 60, 0.5),
        numericInput("target", "Success target (%)", 95, 68, 99.5, 0.5),
        numericInput("voo_price", "VOO price today ($ per share)", 663, 0.01, 100000, 0.01),
        numericInput("seed", "Simulation seed", 20261213, 0, max_seed, 1),
        textOutput("budget"),
        actionButton("run_sim", "Calculate", class = "btn-primary"),
        actionButton("redraw", "Run with a new seed"),
        tags$script(HTML("
          document.addEventListener('keydown', function(e) {
            if (e.key === 'Enter' && e.target.type === 'number') {
              e.preventDefault();
              e.target.blur();
              document.getElementById('run_sim').click();
            }
          });
        "))
      ),
      mainPanel(
        tags$div(`aria-live` = "polite", uiOutput("result_box")),
        hr(),
        p("The end age is exclusive. Ages 40 to 90 fund 50 annual withdrawals, at ages 40 through 89."),
        p("Use the same seed to compare scenarios. The example price affects only the share count."),
        p("This model assumes independent annual returns, persistent inflation, fixed premium growth and tax on both spending streams. No other income, accumulation or bequest is assumed."),
        p("Monte Carlo intervals measure sampling error only. Future market conditions can differ."),
        p("Shiny processes the inputs on the computer running this app.")
      )
    )
  )
}

fire_server <- function(input, output, session) {
  params <- reactive({
    list(monthly_target = input$monthly_target, retire_age = input$retire_age,
         death_age = input$death_age, nominal_return = input$nom_return / 100,
         return_sd = input$return_sd / 100, cpi = input$cpi / 100,
         cpi_sd = input$cpi_sd / 100, health_insurance_cpi = input$health_cpi / 100,
         annual_health_insurance_premium = input$annual_health_prem,
         tax_rate = input$tax_rate / 100, target = input$target / 100, rng = as.numeric(input$seed))
  })
  last <- reactiveVal(NULL)
  output$budget <- renderText({
    tryCatch({
      spending <- 12 * checked(input$monthly_target, "Monthly spending", 0, 100000, 0.01)
      premium <- checked(input$annual_health_prem, "Premium", 0, 100000, 0.01)
      tax <- checked(input$tax_rate, "Withdrawal tax", 0, 60, 0.5) / 100
      gross <- (spending + premium) / (1 - tax)
      paste("First withdrawal", usd(gross, 2), "·", usd(spending, 2), "spending +",
            usd(premium, 2), "insurance +", usd(max(0, gross - spending - premium), 2), "tax")
    }, error = function(e) conditionMessage(e))
  })
  calculate <- function(args) {
    tryCatch({
      old <- last()
      if (!is.null(old$result) && identical(old$args, args)) return(invisible(NULL))
      check_price(input$voo_price)
      result <- do.call(required_principal, args)
      last(list(args = args, result = result))
    }, error = function(e) last(list(args = args, error = conditionMessage(e))))
  }
  observeEvent(input$run_sim, calculate(params()))
  observeEvent(input$redraw, {
    args <- params()
    seed <- as.numeric(sample.int(max_seed, 1L))
    if (isTRUE(seed == args$rng)) seed <- 0
    args$rng <- seed
    updateNumericInput(session, "seed", value = seed)
    calculate(args)
  })
  output$result_box <- renderUI({
    prev <- last()
    if (is.null(prev)) return(p("Enter your assumptions, then press Calculate."))
    if (!identical(prev$args, params())) return(p("Assumptions changed. Calculate again."))
    price <- tryCatch(check_price(input$voo_price), error = function(e) NA_real_)
    if (is.na(price)) return(tags$p(role = "alert", "Enter a valid share price."))
    if (!is.null(prev$error)) return(tags$p(role = "alert", prev$error))
    res <- prev$result
    shares <- formatC(res$principal / price, format = "f", digits = 2, big.mark = ",", decimal.mark = ".")
    tagList(
      h3("Estimated balance at retirement today"),
      h2(usd(res$principal)),
      if (res$years == 1) p(sprintf("1 annual withdrawal · age %d", res$retire_age))
      else p(sprintf("%d annual withdrawals · ages %d–%d", res$years, res$retire_age,
                     res$retire_age + res$years - 1)),
      p("First gross withdrawal", usd(res$gross_annual_need, 2)),
      if (res$principal > 0) p(sprintf("Initial gross withdrawal rate %.2f%%",
                                      100 * res$gross_annual_need / res$principal))
      else p("Initial gross withdrawal rate · no withdrawals"),
      p(sprintf("Selected success target %.1f%%", res$target * 100)),
      if (res$exact) p("Funding under these fixed cash flows is 100% · deterministic")
      else tagList(
        p("95% Monte Carlo interval for the balance", paste(usd(res$principal_ci), collapse = " – ")),
        p(sprintf("Survival on the 10,000 fitting paths %.2f%%", res$fit_percent)),
        p(sprintf("Independent check on 10,000 new paths %.2f%% (95%% Wilson interval %.2f%% – %.2f%%)",
                  res$success_percent, res$success_ci[1], res$success_ci[2])),
        if (res$success_percent < res$target * 100)
          p("The independent check fell below the selected target. The balance has been left unchanged.")
      ),
      h4(paste("≈", shares, "VOO shares at", usd(price, 2), "each")),
      p(sprintf("Model %s · R · seed %d · rounded up to $1,000", model_version, res$seed))
    )
  })
}

if (Sys.getenv("FIRE_CORE_ONLY") != "1") {
  library(shiny)
  shinyApp(ui = fire_ui(), server = fire_server)
}
