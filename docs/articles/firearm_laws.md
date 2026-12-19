# Background-check laws and firearm mortality

## Research question

I wanted to see whether state firearm death rates changed after a
restrictive background-check law took effect. I focus on 2014–2024
because those years are covered continuously in the mortality data. This
comparison can show an association, but it cannot establish that a law
caused the change.

## Data and provenance

I use two datasets distributed with the BST260 project package:
`gunleg`, the RAND State Firearm Law Database (law classification,
direction of change, and effective year), and `cdcfiremort`, the
CDC/NCHS state firearm mortality series (state, year, and deaths per
100,000 residents). RAND source:
<https://www.rand.org/pubs/tools/TLA243-2-v4.html>; CDC source:
<https://www.cdc.gov/nchs/state-stats/deaths/firearms.html>. The
mortality data include 2005 and 2014–2024. I left out 2005 because there
is a gap before 2014. The law data may include statutes that are
superseded. This analysis uses the first recorded restrictive adoption
and therefore cannot measure later repeal precisely.

Show R code

``` r

library(finalproject)
data("gunleg", package = "finalproject")
data("cdcfiremort", package = "finalproject")
stopifnot(is.data.frame(gunleg), is.data.frame(cdcfiremort))
cat("Law records:", nrow(gunleg), "| Mortality records:", nrow(cdcfiremort), "\n")
```

    Law records: 1902 | Mortality records: 612 

## Exposure definition and cleaning

I identify background-check laws using the RAND `Law.Class` field and
restrict to laws recorded as making access more restrictive. I code a
state as exposed beginning in the first year of such a law between 2015
and 2023. This is a simple way to define adoption, but it does not
capture every later change to the law or differences in enforcement.

Show R code

``` r

stopifnot(all(c("State.Postal.Abbreviation", "Law.Class", "Effect", "Effective.Date.Year") %in% names(gunleg)))
cat("RAND law classes containing 'background':\n")
```

    RAND law classes containing 'background':

Show R code

``` r

print(unique(as.character(gunleg$Law.Class[grepl("background", gunleg$Law.Class, ignore.case = TRUE)])))
```

    [1] "background checks"

Show R code

``` r

cat("RAND effect values:\n")
```

    RAND effect values:

Show R code

``` r

print(unique(as.character(gunleg$Effect)))
```

    [1] "Restrictive" "Permissive" 

Show R code

``` r

laws <- gunleg[grepl("background", as.character(gunleg$Law.Class), ignore.case = TRUE) &
                 grepl("restrict", as.character(gunleg$Effect), ignore.case = TRUE), ]
laws$year <- suppressWarnings(as.integer(as.character(laws$Effective.Date.Year)))
laws$state <- as.character(laws$State.Postal.Abbreviation)
laws <- laws[!is.na(laws$year) & laws$year >= 2015 & laws$year <= 2023 &
               !is.na(laws$state), ]
if (nrow(laws) == 0L) stop("No laws matched the coding rule; inspect RAND Law.Class and Effect values above.")
adoption <- aggregate(year ~ state, laws, min)
names(adoption)[2] <- "adoption_year"

mort <- cdcfiremort
stopifnot(all(c("YEAR", "Location", "Death.Rate") %in% names(mort)))
mort$year <- as.integer(as.character(mort$YEAR))
mort$state <- state.abb[match(as.character(mort$Location), state.name)]
mort$state[as.character(mort$Location) == "District of Columbia"] <- "DC"
mort$rate <- suppressWarnings(as.numeric(gsub(",", "", as.character(mort$Death.Rate))))
mort <- mort[mort$year %in% 2014:2024 & !is.na(mort$state) & is.finite(mort$rate),
             c("state", "year", "rate")]
stopifnot(!anyDuplicated(mort[c("state", "year")]))
d <- merge(mort, adoption, by = "state", all.x = TRUE)
d$ever_adopt <- !is.na(d$adoption_year)
d$post <- as.integer(d$ever_adopt & d$year >= d$adoption_year)
cat("States with an identified adoption:", length(unique(adoption$state)), "\n")
```

    States with an identified adoption: 12 

Show R code

``` r

cat("Analysis state-years:", nrow(d), "\n")
```

    Analysis state-years: 561 

## Descriptive results

Show R code

``` r

adoption[order(adoption$adoption_year, adoption$state), ]
```

       state adoption_year
    1     CA          2015
    8     NV          2015
    10    OR          2015
    3     DE          2016
    4     FL          2018
    12    VT          2018
    7     NM          2019
    9     NY          2019
    11    VA          2020
    2     CO          2021
    5     MA          2022
    6     MN          2023

Table 1: First restrictive background-check adoption year by state,
2015–2023

Show R code

``` r

trend <- aggregate(rate ~ year + ever_adopt, d, mean)
plot(range(trend$year), range(trend$rate), type = "n", xlab = "Year",
     ylab = "Firearm deaths per 100,000", main = "Firearm mortality by adoption group")
for (g in c(FALSE, TRUE)) {
  z <- trend[trend$ever_adopt == g, ]
  lines(z$year, z$rate, type = "b", pch = if (g) 16 else 17,
        col = if (g) "#26649a" else "#ba6235", lwd = 2)
}
legend("topleft", c("Adopting states", "Other states"),
       col = c("#26649a", "#ba6235"), pch = c(16, 17), lty = 1, bty = "n")
```

![](firearm_laws_files/figure-html/fig-trends-1.png)

Figure 1: Average firearm death rate by eventual adoption status
(unweighted state means)

## Statistical analysis

I used a linear model with state and year fixed effects. This accounts
for differences that stay constant within states and for changes shared
across years. I also used a state-level bootstrap to get an interval for
the estimate. Because states adopted laws in different years, this model
is best treated as an exploratory comparison, not a causal estimate.

Show R code

``` r

fit <- lm(rate ~ post + factor(state) + factor(year), data = d)
co <- summary(fit)$coefficients
print(co["post", , drop = FALSE])
```

           Estimate Std. Error   t value  Pr(>|t|)
    post -0.4052898  0.3170584 -1.278281 0.2017445

Show R code

``` r

set.seed(260)
states <- unique(d$state)
boot <- replicate(250, {
  selected <- sample(states, length(states), replace = TRUE)
  pieces <- lapply(seq_along(selected), function(i) {
    z <- d[d$state == selected[i], ]
    z$bootstrap_state <- paste0("cluster_", i)
    z
  })
  z <- do.call(rbind, pieces)
  f <- try(lm(rate ~ post + factor(bootstrap_state) + factor(year), data = z), silent = TRUE)
  if (inherits(f, "try-error")) NA_real_ else unname(coef(f)["post"])
})
boot <- boot[is.finite(boot)]
if (length(boot) >= 30L) {
  ci <- quantile(boot, c(0.025, 0.975))
  cat(sprintf("State-cluster bootstrap 95%% interval: %.2f to %.2f deaths per 100,000\n", ci[1], ci[2]))
} else cat("Bootstrap interval unavailable due to insufficient successful replications.\n")
```

    State-cluster bootstrap 95% interval: -1.56 to 0.92 deaths per 100,000

The estimated difference after adoption was -0.41 firearm deaths per
100,000 residents (p = 0.202). The bootstrap 95% interval ranged from
-1.56 to 0.92, so the results do not provide strong evidence of a change
in firearm mortality after adoption. The estimate was similar when I
started the exposure in the following year (-0.49). These results are
exploratory and should not be interpreted as causal effects.

## Sensitivity check: exposure beginning the following year

Show R code

``` r

d$post_lag <- as.integer(d$ever_adopt & d$year > d$adoption_year)
fit_lag <- lm(rate ~ post_lag + factor(state) + factor(year), data = d)
data.frame(definition = c("Effective year", "Following year"),
           coefficient = round(c(coef(fit)["post"], coef(fit_lag)["post_lag"]), 3))
```

                 definition coefficient
    post     Effective year      -0.405
    post_lag Following year      -0.491

## Interpretation and limitations

Several things make these results hard to interpret as an effect of the
laws. States may have adopted other policies at the same time, and
states that changed their laws may already have been on different
mortality trends. My exposure measure does not fully track repeals or
replacements. I also give each state equal weight rather than weighting
by population. Finally, a standard fixed-effects model can be misleading
when states adopt at different times and the associations vary across
states. I would treat this as an initial look at the data rather than a
policy evaluation. A related study is Kagawa et al.
([2023](#ref-Kagawa2023)).

## References

Kagawa, Rose, Amanda Charbonneau, Christopher McCort, et al. 2023.
“Effects of Comprehensive Background-Check Policies on Firearm
Fatalities in 4 States.” *American Journal of Epidemiology* 192 (4):
539–48. <https://doi.org/10.1093/aje/kwac222>.
