# FSO BESTA (job statistics) from SDMX, agency CH1.BESTA.
#
# With the 2026-11-26 release FSO moved the BESTA cubes off PX-Web and the DAM
# asset hub onto disseminate.stats.swiss. PX-Web answers 400 for them, and the
# DAM assets px-x-0602000000_10x lost their `master` link (every vintage, the
# archived ones too); each now carries only a `related-replaced` link to its
# SDMX dataflow:
#
#   px-x-0602000000_101  ->  DF_BESTA_EMPL1   ch_fso_besta
#   px-x-0602000000_102  ->  DF_BESTA_EMPL2   ch_fso_jobs_sex
#   px-x-0602000000_103  ->  DF_BESTA_VAC1    ch_fso_vacancies
#   px-x-0602000000_105  ->  DF_BESTA_PREV1   ch_fso_besta_outlook (own fetcher)
#
# The flows carry the same numbers under SDMX codes (NOGA "B-S" for the PX
# "5-96", region "CH01" for "1", ...). We map every code back to the PX one, so
# the stored column names, series ids, display defaults and hierarchies stay as
# they were, and keep exactly the levels the PX tables had: the flows add a few
# measures (seasonally adjusted vacancies, an FTE index) that are not published
# here. Level labels come from the flow's codelists, tidied with the SDMX codes
# (so the "B-S " prefix is stripped) before the codes are renamed.
#
# Values are taken as published: whole numbers for jobs (the PX FTE levels had one
# decimal, SDMX rounds them), two decimals for the vacancy index and rate (PX-Web
# showed one).

suppressPackageStartupMessages({
  library(dplyr)
})

.BESTA_FLOW <- c(agency = "CH1.BESTA", version = "1.0.0")

# SDMX NOGA (CL_NOGA_KE) -> PX `Wirtschaftsabteilung`, in the PX level order.
# Sections and aggregates are letters; divisions are the same numbers with `_`
# for the PX `-` between two adjacent divisions. L_M and R_S only exist in the
# vacancies table, R and S only in the jobs table.
.BESTA_NOGA <- c(
  "B-S" = "5-96", "B-F" = "5-43", "B" = "5-9", "C" = "10-33",
  "10-12" = "10-12", "13-15" = "13-15", "16-18" = "16-18", "19_20" = "19-20",
  "21" = "21", "22_23" = "22-23", "24_25" = "24-25", "26" = "26", "27" = "27",
  "28" = "28", "29_30" = "29-30", "31-33" = "31-33",
  "D" = "35", "E" = "36-39", "F" = "41-43", "41_42" = "41-42", "43" = "43",
  "G-S" = "45-96", "G" = "45-47", "45" = "45", "46" = "46", "47" = "47",
  "H" = "49-53", "49" = "49", "50_51" = "50-51", "52" = "52", "53" = "53",
  "I" = "55-56", "55" = "55", "56" = "56",
  "J" = "58-63", "58-60" = "58-60", "61" = "61", "62_63" = "62-63",
  "K" = "64-66", "64" = "64", "65" = "65", "66" = "66",
  "L" = "68", "L_M" = "68-75", "M" = "69-75", "69" = "69", "70" = "70", "71" = "71",
  "72" = "72", "73-75" = "73-75",
  "N" = "77-82", "78" = "78", "Nx78" = "77+79-82",
  "O" = "84", "P" = "85", "Q" = "86-88", "86" = "86", "87" = "87", "88" = "88",
  "R_S" = "90-96", "R" = "90-93", "S" = "94-96"
)

# One CH1.BESTA flow, sliced by `key`, into the dataset contract.
#
#   dims  — named list, one entry per published dimension, in column order:
#           <PX column name> = list(sdmx = <DSD dimension id>,
#                                   codelist = <codelist id>,
#                                   map = c(<sdmx code> = <PX code>, ...))
#           Rows with a code outside `map` are dropped; levels follow `map`'s order.
#   pin   — DSD dimensions the key fixes to one code; read and dropped.
#   table — the old PX table id: the BFS asset page for meta source.url.
.besta_sdmx_fetch <- function(dataset_id, flow, key, dims, pin = character(), table) {
  sdmx_dims <- vapply(dims, `[[`, "", "sdmx")
  dsd_cols  <- c(unname(sdmx_dims), pin)
  d <- sdmx_sliced(.BESTA_FLOW[["agency"]], flow, .BESTA_FLOW[["version"]], key, dsd_cols)

  for (col in names(dims)) {
    sd <- dims[[col]]$sdmx
    d <- d[d[[sd]] %in% names(dims[[col]]$map), , drop = FALSE]
  }
  if (!nrow(d)) stop(sprintf("%s: no rows left in %s after the code mapping", dataset_id, flow))

  codelists <- setNames(vapply(dims, `[[`, "", "codelist"), sdmx_dims)
  structure <- .sdmx_codelists(.BESTA_FLOW[["agency"]], flow, .BESTA_FLOW[["version"]],
                               codelists = codelists)
  noga_ref <- if (any(codelists == "CL_NOGA_KE")) .sdmx_noga_case_ref()

  dimensions <- list()
  data <- data.frame(row.names = seq_len(nrow(d)))
  for (col in names(dims)) {
    spec <- dims[[col]]
    present <- names(spec$map)[names(spec$map) %in% unique(d[[spec$sdmx]])]
    lbls <- structure$codelists[[spec$codelist]]
    dim <- list(
      label  = structure$concepts[[spec$sdmx]] %||% list(en = col),
      levels = setNames(lapply(present, function(code) {
        list(label = lbls[[code]] %||% list(en = code))
      }), present)
    )
    dim <- tidy_level_labels(dim, case_ref = if (spec$codelist == "CL_NOGA_KE") noga_ref)
    names(dim$levels) <- unname(spec$map[present])
    dimensions[[col]] <- dim
    data[[col]] <- unname(spec$map[d[[spec$sdmx]]])
  }
  data$date  <- d$date
  data$value <- d$value
  data <- data[do.call(order, c(lapply(names(dims), function(col)
                 match(data[[col]], names(dimensions[[col]]$levels))), list(data$date))), ,
               drop = FALSE]
  rownames(data) <- NULL

  meta <- list(
    source = list(url = sprintf("https://www.bfs.admin.ch/asset/en/%s", table)),
    license = "fso", frequency = "quarterly",
    updated = .sdmx_release_date(.BESTA_FLOW[["agency"]], flow, .BESTA_FLOW[["version"]]),
    dimensions = dimensions
  )
  list(id = dataset_id, data = data, meta = meta)
}

# Jobs by economic division (the BESTA headline), all occupation rates and both
# sexes together: DSD NOGA.OCCUPATION_RATE.SEX.FREQ, key ".0._T.Q".
fso_sdmx_besta <- function(dataset_id = "ch_fso_besta") {
  noga <- .BESTA_NOGA[!names(.BESTA_NOGA) %in% c("L_M", "R_S")]
  .besta_sdmx_fetch(dataset_id, "DF_BESTA_EMPL1", ".0._T.Q",
    dims = list(Wirtschaftsabteilung = list(sdmx = "NOGA", codelist = "CL_NOGA_KE", map = noga)),
    pin = c("OCCUPATION_RATE", "SEX", "FREQ"),
    table = "px-x-0602000000_101")
}

# Jobs by major region, sector, occupation rate and sex: DSD
# REGION.SECTOR.OCCUPATION_RATE.SEX.FREQ. The key keeps the six occupation-rate
# levels of the PX table; the flow's FTE index (9) and the 50-89% / 15-49% /
# <15% part-time split (2, 3, 4) were never in it.
fso_sdmx_jobs_sex <- function(dataset_id = "ch_fso_jobs_sex") {
  .besta_sdmx_fetch(dataset_id, "DF_BESTA_EMPL2", "..0+1+6+7+8+10..Q",
    dims = list(
      Grossregion = list(sdmx = "REGION", codelist = "CL_NUTS2024",
        map = c(CH0 = "0", CH01 = "1", CH02 = "2", CH03 = "3", CH04 = "4",
                CH05 = "5", CH06 = "6", CH07 = "7")),
      Wirtschaftssektor = list(sdmx = "SECTOR", codelist = "CL_NOGA_SECTOR__NOGAKE100",
        map = c("B-S" = "TOT", "B-F" = "2", "G-S" = "3")),
      `Beschäftigungsgrad` = list(sdmx = "OCCUPATION_RATE",
        codelist = "CL_OCCUPATION_RATE_EXTRA__BESTAOCCUPATION100",
        map = c("0" = "TOT", "1" = "1", "6" = "2", "7" = "3", "8" = "4", "10" = "4.1")),
      Geschlecht = list(sdmx = "SEX", codelist = "CL_sex__TOT",
        map = c("_T" = "TOT", "1" = "1", "2" = "2"))
    ),
    pin = "FREQ", table = "px-x-0602000000_102")
}

# Job vacancies by economic division: DSD NOGA.INDICATOR_VAC.FREQ. The count,
# the index and the rate, as in the PX table; the flow's seasonally adjusted
# variants are left out. Index and rate come with two decimals (PX-Web showed
# one), so they are not rounded.
fso_sdmx_vacancies <- function(dataset_id = "ch_fso_vacancies") {
  noga <- .BESTA_NOGA[c("B-S", "B-F", "C", "24_25", "26", "28", "F", "G-S", "G", "H",
                        "I", "J", "62_63", "K", "L_M", "Nx78", "O", "P", "Q", "R_S")]
  .besta_sdmx_fetch(dataset_id, "DF_BESTA_VAC1", ".VAC_NBR+VAC_NBR_INDEX+VAC_RATE.Q",
    dims = list(
      `Offene Stellen` = list(sdmx = "INDICATOR_VAC", codelist = "CL_BESTA_RESULT_DIFF",
        map = c(VAC_NBR = "1", VAC_NBR_INDEX = "2", VAC_RATE = "3")),
      Wirtschaftsabteilung = list(sdmx = "NOGA", codelist = "CL_NOGA_KE", map = noga)
    ),
    pin = "FREQ", table = "px-x-0602000000_103")
}

`%||%` <- function(a, b) if (is.null(a)) b else a
