# Outbreak transmission and hospitalization

## Research question

I wanted to know whether the proportion of reported illnesses leading to
hospitalization differs between foodborne, waterborne, and
person-to-person outbreaks. I compare the groups in CDC outbreak
records, rather than trying to estimate the effect of transmission mode
itself.

## Data and provenance

The `waterborne` dataset is a collection of outbreak records from the
CDC National Outbreak Reporting System (NORS), obtained through the CDC
open-data API
(<https://data.cdc.gov/api/v3/views/5xkq-dg7x/query.json>). The dataset
contains a list of records, with some fields missing from individual
entries. I convert this list into a rectangular table before analysis.
The records cover multiple decades, and the results should not be
interpreted as representative of all infections in the population.

Show R code

``` r

library(finalproject)
data("waterborne", package = "finalproject")
stopifnot(is.list(waterborne))
```

Show R code

``` r

get_field <- function(z, k) {
  v <- z[[k]]
  if (is.null(v) || length(v) == 0L) return(NA_character_)
  as.character(v[[1]])
}
keys <- c("year", "state", "primary_mode", "illnesses", "hospitalizations", "etiology", "setting")
out <- as.data.frame(lapply(keys, function(k) vapply(waterborne, get_field, character(1), k = k)),
                     stringsAsFactors = FALSE)
names(out) <- keys
for (k in c("year", "illnesses", "hospitalizations"))
  out[[k]] <- suppressWarnings(as.numeric(gsub(",", "", out[[k]])))
cat("Total outbreak records:", nrow(out), "\n")
```

    Total outbreak records: 66713 

Show R code

``` r

cat("Missing hospitalization counts:", sum(is.na(out$hospitalizations)), "\n")
```

    Missing hospitalization counts: 8558 

Show R code

``` r

mode_counts <- head(sort(table(out$primary_mode), decreasing = TRUE), 12)

cat(
  "Transmission labels (most frequent):\n",
  paste(names(mode_counts), as.integer(mode_counts),
        sep = ": ", collapse = "\n"),
  "\n",
  sep = ""
)
```

    Transmission labels (most frequent):
    Person-to-person: 32414
    Food: 24729
    Indeterminate/unknown: 5677
    Water: 3106
    Animal contact: 655
    Environmental contamination other than food/water: 132

Show R code

``` r

mode <- tolower(trimws(out$primary_mode))
out$mode <- ifelse(grepl("^food", mode), "Foodborne",
                   ifelse(grepl("^water", mode), "Waterborne",
                          ifelse(grepl("person", mode), "Person-to-person", NA_character_)))
valid <- !is.na(out$mode) & is.finite(out$illnesses) & out$illnesses > 0 &
         is.finite(out$hospitalizations) & out$hospitalizations >= 0 &
         out$hospitalizations <= out$illnesses
analysis <- out[valid, ]
analysis$mode <- factor(analysis$mode, levels = c("Foodborne", "Waterborne", "Person-to-person"))
analysis$decade <- factor(floor(analysis$year / 10) * 10)
cat("Outbreaks eligible for hospitalization analysis:", nrow(analysis), "\n")
```

    Outbreaks eligible for hospitalization analysis: 52083 

Show R code

``` r

if (nrow(analysis) < 10L) stop("Too few valid outbreaks: check transmission labels and source data.")
```

## Descriptive results

For each group, I divided the total number of hospitalizations by the
total number of reported illnesses. This gives a rate across reported
illnesses, rather than an average of the individual outbreak rates.

Show R code

``` r

by_mode <- split(analysis, analysis$mode, drop = TRUE)
tab <- do.call(rbind, lapply(names(by_mode), function(k) {
  z <- by_mode[[k]]
  data.frame(mode = k, outbreaks = nrow(z), illnesses = sum(z$illnesses),
             hospitalizations = sum(z$hospitalizations),
             hospitalized_pct = round(100 * sum(z$hospitalizations) / sum(z$illnesses), 2))
}))
rownames(tab) <- NULL
knitr::kable(tab)
```

| mode             | outbreaks | illnesses | hospitalizations | hospitalized_pct |
|:-----------------|----------:|----------:|-----------------:|-----------------:|
| Foodborne        |     20989 |    396142 |            22677 |             5.72 |
| Waterborne       |      2238 |    112224 |             4738 |             4.22 |
| Person-to-person |     28856 |    868883 |            14768 |             1.70 |

Outbreaks, reported illnesses, and hospitalizations by transmission mode
{.table .caption-top}

Show R code

``` r

barplot(tab$hospitalized_pct, names.arg = tab$mode,
        col = c("#3173a5", "#459d91", "#d48b43"),
        ylab = "Hospitalizations per 100 reported illnesses",
        main = "Hospitalization proportion by transmission mode")
```

![](outbreak_severity_files/figure-html/outbreak-figure-1.png)

Observed hospitalization proportion among reported illnesses, by
transmission mode

## Missingness

Show R code

``` r

out$has_hosp <- !is.na(out$hospitalizations)
missing_tab <- aggregate(has_hosp ~ mode, data = out[!is.na(out$mode), ],
                         FUN = function(x) 100 * mean(!x))
names(missing_tab)[2] <- "missing_hospitalization_pct"
knitr::kable(missing_tab, digits = 1)
```

| mode             | missing_hospitalization_pct |
|:-----------------|----------------------------:|
| Foodborne        |                        15.1 |
| Person-to-person |                        11.0 |
| Waterborne       |                        27.9 |

A missing hospitalization count does not mean that nobody was
hospitalized. I left those outbreaks out of the main comparison and
checked how often hospitalization data were missing in each group.

## Regression analysis

I fit a quasi-binomial regression using the hospitalization proportion
and the number of reported illnesses. I adjusted for decade and a broad
pathogen category. The quasi-binomial model allows more variation than a
basic binomial model, but it does not remove all differences between
outbreaks.

Show R code

``` r

analysis$etiology_group <- ifelse(grepl("norovirus", analysis$etiology, ignore.case = TRUE), "Norovirus",
  ifelse(grepl("salmonella", analysis$etiology, ignore.case = TRUE), "Salmonella",
  ifelse(grepl("escherichia|e[.] coli|shiga", analysis$etiology, ignore.case = TRUE), "E. coli/STEC", "Other/unknown")))
analysis$etiology_group[is.na(analysis$etiology_group)] <- "Other/unknown"
analysis <- analysis[!is.na(analysis$decade), ]
analysis$hosp_fraction <- analysis$hospitalizations / analysis$illnesses
fit <- glm(hosp_fraction ~ mode + decade + etiology_group,
           weights = illnesses, family = quasibinomial(), data = analysis)
co <- summary(fit)$coefficients
terms <- grep("^mode", rownames(co))
model_tab <- data.frame(contrast = rownames(co)[terms],
                        odds_ratio = exp(co[terms, 1]),
                        lower_95 = exp(co[terms, 1] - 1.96 * co[terms, 2]),
                        upper_95 = exp(co[terms, 1] + 1.96 * co[terms, 2]))
knitr::kable(model_tab, digits = 2)
```

|                      | contrast             | odds_ratio | lower_95 | upper_95 |
|:---------------------|:---------------------|-----------:|---------:|---------:|
| modeWaterborne       | modeWaterborne       |       1.88 |     1.70 |     2.08 |
| modePerson-to-person | modePerson-to-person |       0.55 |     0.51 |     0.59 |

Foodborne outbreaks are the reference group. Odds ratios above 1 suggest
higher hospitalization odds than foodborne outbreaks, and values below 1
suggest lower odds, after the included adjustments. These are
approximate intervals; people within the same outbreak are not
independent.

## What the results show

Show R code

``` r

best <- tab[which.max(tab$hospitalized_pct), ]
worst <- tab[which.min(tab$hospitalized_pct), ]
cat(sprintf("Among the included records, %s outbreaks had the highest observed hospitalization proportion (%.2f%%), while %s outbreaks had the lowest (%.2f%%).\n", best$mode, best$hospitalized_pct, worst$mode, worst$hospitalized_pct))
```

    Among the included records, Foodborne outbreaks had the highest observed hospitalization proportion (5.72%), while Person-to-person outbreaks had the lowest (1.70%).

Foodborne outbreaks had the highest overall hospitalization proportion
(5.72%), followed by waterborne (4.22%) and person-to-person outbreaks
(1.70%). After adjusting for decade and pathogen category, however,
waterborne outbreaks had higher estimated hospitalization odds than
foodborne outbreaks (OR = 1.88, 95% CI: 1.70–2.08). This difference
between the unadjusted and adjusted results suggests that outbreak
characteristics affect the comparison.

## Limitations

These data only include outbreaks that were reported and investigated.
Mild illnesses may be missed, hospitalization counts are sometimes
missing, and reporting practices changed over the decades. Pathogens,
settings, and the people affected also differ across outbreaks. Even
with adjustments, I cannot separate those differences from transmission
mode. The findings describe the reported outbreaks in this dataset, not
the hospitalization risk for every infection. For background on outbreak
surveillance, see Collier et al. ([2021](#ref-Collier2021)) and Adam et
al. ([2016](#ref-Adam2016)). Hospitalization counts were missing for
27.9% of waterborne outbreaks, compared with 15.1% of foodborne and
11.0% of person-to-person outbreaks. This uneven missingness may affect
the comparisons.

## References

Adam, E. A., J. S. Yoder, L. H. Gould, M. C. Hlavsa, and J. W. Gargano.
2016. “Giardiasis Outbreaks in the United States, 1971–2011.”
*Epidemiology and Infection* 144 (13): 2790–801.
<https://doi.org/10.1017/S0950268815003040>.

Collier, Sarah A., Li Deng, Elizabeth A. Adam, et al. 2021. “Estimate of
Burden and Direct Healthcare Cost of Infectious Waterborne Disease in
the United States.” *Emerging Infectious Diseases* 27 (1): 140–49.
<https://doi.org/10.3201/eid2701.190676>.
