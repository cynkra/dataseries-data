# FSO SDMX (disseminate.stats.swiss) fetcher.
#
# FSO migrated the turnover / production statistics (retail, industry,
# construction) off the dead PX-Web STAT-TAB onto an SDMX 2.1 REST endpoint at
# https://disseminate.stats.swiss/rest/ under agency CH1.KEU. This module is the
# SDMX sibling of source_fso.R (PX-Web) and source_fso_excel.R (DAM xlsx).
#
# Two halves:
#   1. data  — GET SDMX-CSV (Accept: application/vnd.sdmx.data+csv) from
#              .../rest/data/<agency>,<flow>,<version>/all?detail=dataonly.
#              The CSV has one column per DSD dimension (NOGA, ADJUSTMENT,
#              INDICATOR_KE, UNIT_MEASURE, FREQ) + TIME_PERIOD + OBS_VALUE. We map
#              TIME_PERIOD (YYYY-MM monthly / YYYY-Qn quarterly) to an ISO
#              first-of-period date via R/dates.R.
#   2. labels — GET the structure (Accept: application/vnd.sdmx.structure+json)
#              from .../rest/dataflow/<agency>/<flow>/<version>?references=all and
#              read the four enumerated codelists (CL_NOGA_KE, CL_INDICATOR_KE,
#              CL_SEASONAL_ADJUST, CL_PRICES_RESULT_TYPE) to turn dimension codes
#              into labels, and the DSD concepts to name the dimensions, in the
#              repo dimensions/levels meta shape so write_dataset() consumes the
#              result unchanged. The codelist prints codes in front of the labels
#              and the NOGA sections in capitals; tidy_level_labels() (R/labels.R)
#              strips the codes and recases the sections, borrowing the casing of
#              Eurostat's NACE Rev. 2 section names.
#
# get_text() in http.R sets no custom headers, so we build the httr2 requests here
# with the right Accept header, reusing .with_retry() from http.R for backoff.

suppressPackageStartupMessages({
  library(dplyr)
  library(httr2)
})

.SDMX_BASE <- "https://disseminate.stats.swiss/rest"

# The DSD dimensions we publish, in order (FREQ is dropped — constant per flow,
# already encoded as the frequency). Each maps to one enumerated codelist.
.SDMX_DIM_CODELISTS <- c(
  NOGA         = "CL_NOGA_KE",
  ADJUSTMENT   = "CL_SEASONAL_ADJUST",
  INDICATOR_KE = "CL_INDICATOR_KE",
  UNIT_MEASURE = "CL_PRICES_RESULT_TYPE"
)

# An httr2 GET with a given Accept header + the shared retry/backoff policy.
# `lang` sets Accept-Language: disseminate.stats.swiss serves its structure
# (codelist names) localized per header — verified de/fr/it on CL_NOGA_KE.
.sdmx_get <- function(url, accept, lang = NULL) {
  req <- request(url) |> req_headers(Accept = accept)
  if (!is.null(lang)) req <- req |> req_headers(`Accept-Language` = lang)
  req |>
    req_timeout(120) |>
    .with_retry() |>
    req_perform()
}

# GET the SDMX-CSV data and return it as a tibble (dimension columns + TIME_PERIOD
# + OBS_VALUE). detail=dataonly drops attribute columns we don't need.
.sdmx_data <- function(agency, flow, version) {
  url <- sprintf("%s/data/%s,%s,%s/all?detail=dataonly", .SDMX_BASE, agency, flow, version)
  resp <- .sdmx_get(url, "application/vnd.sdmx.data+csv")
  readr::read_csv(resp_body_string(resp), show_col_types = FALSE,
                  col_types = readr::cols(.default = readr::col_character()))
}

# GET the structure once per language and return list(codelists = codelist_id ->
# (code -> i18n label object), concepts = DSD dimension id -> i18n name). Only the
# four enumerated codelists we publish are read (`codelists`, CH1.KEU's by
# default); a failed non-en language skips that language.
.sdmx_codelists <- function(agency, flow, version, codelists = .SDMX_DIM_CODELISTS) {
  url <- sprintf("%s/dataflow/%s/%s/%s?references=all", .SDMX_BASE, agency, flow, version)
  read_one <- function(lang) {
    resp <- .sdmx_get(url, "application/vnd.sdmx.structure+json",
                      lang = if (lang == "en") NULL else lang)
    doc <- jsonlite::fromJSON(resp_body_string(resp), simplifyVector = FALSE)
    out <- list()
    for (cl in doc$data$codelists) {
      if (!cl$id %in% codelists) next
      lbls <- list()
      for (code in cl$codes) {
        nm <- code$name %||% code$names[[lang]] %||% code$names[[1]] %||% code$id
        lbls[[code$id]] <- as.character(nm)
      }
      out[[cl$id]] <- lbls
    }
    # Dimension names: each DSD dimension points at a concept ("...Concept=X").
    names_by_id <- list()
    for (sch in doc$data$conceptSchemes) for (cc in sch$concepts)
      names_by_id[[cc$id]] <- as.character(cc$name %||% cc$names[[lang]] %||% cc$id)
    for (dd in doc$data$dataStructures[[1]]$dataStructureComponents$dimensionList$dimensions) {
      nm <- names_by_id[[sub("^.*\\.", "", dd$conceptIdentity)]]
      if (!is.null(nm)) out$.concepts[[dd$id]] <- nm
    }
    out
  }
  base <- read_one("en")
  out <- lapply(base, function(lbls) lapply(lbls, function(l) list(en = l)))
  for (L in c("de", "fr", "it")) {
    loc <- tryCatch(read_one(L), error = function(e) NULL)
    if (is.null(loc)) next
    for (clid in names(out)) for (code in names(out[[clid]])) {
      v <- loc[[clid]][[code]]
      if (!is.null(v) && nzchar(v)) out[[clid]][[code]][[L]] <- v
    }
  }
  list(concepts = out$.concepts, codelists = out[names(out) != ".concepts"])
}

# The date the publisher last released a flow, for meta `updated`. The flow's
# structure carries no last-update annotation, but disseminate.stats.swiss
# versions every release with an "Actual" content constraint (CR_A_* / CR_B_*,
# alternating) whose validFrom is the release timestamp; the live one has no
# validTo. One small GET per flow, `?references=contentconstraint`. The UTC
# timestamp is turned into the Swiss calendar date. Any failure gives NA, so a
# metadata outage never blocks the dataset.
.sdmx_release_date <- function(agency, flow, version) {
  tryCatch({
    url <- sprintf("%s/dataflow/%s/%s/%s?references=contentconstraint",
                   .SDMX_BASE, agency, flow, version)
    doc <- jsonlite::fromJSON(
      resp_body_string(.sdmx_get(url, "application/vnd.sdmx.structure+json")),
      simplifyVector = FALSE)
    from <- character()
    for (cc in doc$data$contentConstraints) {
      if (!identical(cc$type, "Actual") || is.null(cc$validFrom)) next
      if (!is.null(cc$validTo)) next            # superseded release
      from <- c(from, cc$validFrom)
    }
    if (!length(from)) return(NA_character_)
    ts <- as.POSIXct(max(from), format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")
    as.character(as.Date(ts, tz = "Europe/Zurich"))
  }, error = function(e) NA_character_)
}

# Proper-case NOGA section names (lang -> code -> label) from Eurostat's NACE
# Rev. 2, the EU classification NOGA is built on. Eurostat has no Italian; a
# language it cannot serve is simply absent (Italian is sentence-cased instead).
.sdmx_noga_case_ref <- function() {
  ref <- lapply(setNames(nm = c("en", "de", "fr")), .eurostat_nace_labels)
  Filter(Negate(is.null), ref)
}

# Build the contract `dimensions` meta for a set of dimension columns, using the
# codelist label maps. Only the codes actually present in `data` are emitted as
# levels (write_dataset() then flags `$data` per level; here every level is real).
.sdmx_dimensions <- function(data, dim_cols, structure) {
  codelists <- structure$codelists
  noga_ref <- if ("NOGA" %in% dim_cols) .sdmx_noga_case_ref()
  setNames(lapply(dim_cols, function(d) {
    clid <- .SDMX_DIM_CODELISTS[[d]]
    lbls <- codelists[[clid]]
    present <- unique(as.character(data[[d]]))
    dim <- list(
      label = structure$concepts[[d]] %||% list(en = d),
      levels = setNames(lapply(present, function(code) {
        list(label = lbls[[code]] %||% list(en = code))
      }), present)
    )
    tidy_level_labels(dim, case_ref = if (d == "NOGA") noga_ref)
  }), dim_cols)
}

# Fetch one CH1.KEU SDMX flow into the dataset contract.
#
#   agency/flow/version  — e.g. "CH1.KEU", "DF_KEU_M1", "1.0.0"
#   title                — list(en=...) catalog title
#   noga_keep            — optional character vector: keep only these NOGA codes
#                          (the project stores a curated slice; the full flow spans
#                          every NOGA section). NULL keeps all.
fso_sdmx_fetch <- function(dataset_id, agency, flow, version, title = NULL,
                           noga_keep = NULL) {
  raw <- .sdmx_data(agency, flow, version)
  structure <- .sdmx_codelists(agency, flow, version)

  dim_cols <- names(.SDMX_DIM_CODELISTS)  # NOGA, ADJUSTMENT, INDICATOR_KE, UNIT_MEASURE
  stopifnot(all(c(dim_cols, "TIME_PERIOD", "OBS_VALUE") %in% names(raw)))

  periods <- as.character(raw$TIME_PERIOD)
  data <- raw |>
    dplyr::transmute(
      NOGA = as.character(NOGA),
      ADJUSTMENT = as.character(ADJUSTMENT),
      INDICATOR_KE = as.character(INDICATOR_KE),
      UNIT_MEASURE = as.character(UNIT_MEASURE),
      date = as.Date(to_iso(as.character(TIME_PERIOD))),
      value = suppressWarnings(as.numeric(OBS_VALUE))
    ) |>
    dplyr::filter(!is.na(value))

  if (!is.null(noga_keep)) {
    data <- dplyr::filter(data, NOGA %in% noga_keep)
  }

  data <- data |>
    dplyr::select(dplyr::all_of(c(dim_cols, "date", "value"))) |>
    dplyr::arrange(dplyr::across(dplyr::all_of(c(dim_cols, "date"))))

  meta <- list(
    title = title %||% list(en = flow),   # curated title = the datasheet's
    source = list(
      url = sprintf("https://www.bfs.admin.ch/asset/en/%s", flow)
    ),
    license = "fso",
    frequency = infer_frequency(periods),
    updated = .sdmx_release_date(agency, flow, version),
    dimensions = .sdmx_dimensions(data, dim_cols, structure)
  )

  list(id = dataset_id, data = data, meta = meta)
}

# ---- sliced SDMX (for cubes too big to pull whole) ---------------------------
# fso_sdmx_fetch() above pulls an entire flow (fine for CH1.KEU). Other flows —
# vehicle registrations, vacant dwellings — are millions of rows at canton/
# municipality granularity, so we pull a single pre-sliced KEY pinned to the
# national total instead. Returns a tidy data.frame of the requested dim columns
# + date + value; the per-dataset wrapper selects the meaningful dim and attaches
# meta. `key` is the dot-separated SDMX key in DSD dimension order ("" segment =
# all of that dim).
sdmx_sliced <- function(agency, flow, version, key, dim_cols) {
  url  <- sprintf("%s/data/%s,%s,%s/%s?detail=dataonly", .SDMX_BASE, agency, flow, version, key)
  resp <- .sdmx_get(url, "application/vnd.sdmx.data+csv")
  raw  <- as.data.frame(readr::read_csv(resp_body_string(resp), show_col_types = FALSE,
            col_types = readr::cols(.default = readr::col_character())))
  stopifnot(all(c(dim_cols, "TIME_PERIOD", "OBS_VALUE") %in% names(raw)))
  out <- raw[, dim_cols, drop = FALSE]
  out$date  <- as.Date(to_iso(as.character(raw$TIME_PERIOD)))
  out$value <- suppressWarnings(as.numeric(raw$OBS_VALUE))
  out <- out[!is.na(out$value) & !is.na(out$date), , drop = FALSE]
  out[order(out$date), , drop = FALSE]
}

# The fuel dimension shared by both new-registration datasets: curated codes in
# display order, nested under the Total. The labels live in each datasheet's
# ## Labels block (attach_labels), not here.
.ivs_fuel_dim <- function(data) {
  fuel_codes <- c("_T", "PC", "PH", "DC", "DH", "HP", "HD", "EL", "FC", "GA", "_O", "NM")
  fuel_codes <- fuel_codes[fuel_codes %in% unique(data$fuel)]
  kids <- setdiff(fuel_codes, "_T")
  list(
    levels = setNames(lapply(fuel_codes, function(x) list()), fuel_codes),
    hierarchy = list("_T" = setNames(lapply(kids, function(x) list()), kids))
  )
}

# New registrations of passenger cars, national monthly, split by fuel (the
# EV-transition overlay). Pinned: Switzerland total, owner total, NEW vehicles,
# passenger cars. SDMX CH1.MFZ_IVS / DF_IVS_0_GENERAL_M.
fso_sdmx_new_vehicles <- function(dataset_id = "ch_fso_new_vehicles") {
  flow <- c("CH1.MFZ_IVS", "DF_IVS_0_GENERAL_M", "1.0.0")   # agency, flow, version
  d <- sdmx_sliced(flow[1], flow[2], flow[3], "_T._T.N.100..M",
    c("UV_HGDE_KT", "UV_RV_OWNER_TYPE", "UV_RV_REGISTRATION_TYPE",
      "UV_RV_VEHICLE_GROUP_AND_TYPE", "UV_RV_FUEL", "FREQ"))
  data <- data.frame(fuel = d$UV_RV_FUEL, date = d$date, value = d$value, stringsAsFactors = FALSE)
  data <- data[order(data$fuel, data$date), ]

  meta <- list(
    source = list(url = "https://www.bfs.admin.ch/asset/en/px-x-1103020200_120"),
    license = "fso", frequency = "monthly", topic = "Mobility",
    updated = .sdmx_release_date(flow[1], flow[2], flow[3]),
    dimensions = list(fuel = .ivs_fuel_dim(data))
  )
  list(id = dataset_id, data = data, meta = meta)
}

# The same flow with the canton segment open: new passenger-car registrations by
# canton and fuel, monthly. Canton codes are the BFS numbers 1..26 plus _T
# (Switzerland). _U (canton unknown, a few thousand cars since 2005) is dropped,
# so the cantons sum slightly below _T and _T is not declared as their parent.
# maps.dataseries.org joins the canton codes to its boundary file.
fso_sdmx_new_vehicles_canton <- function(dataset_id = "ch_fso_new_vehicles_canton") {
  flow <- c("CH1.MFZ_IVS", "DF_IVS_0_GENERAL_M", "1.0.0")   # agency, flow, version
  d <- sdmx_sliced(flow[1], flow[2], flow[3], "._T.N.100..M",
    c("UV_HGDE_KT", "UV_RV_OWNER_TYPE", "UV_RV_REGISTRATION_TYPE",
      "UV_RV_VEHICLE_GROUP_AND_TYPE", "UV_RV_FUEL", "FREQ"))
  data <- data.frame(canton = sub("^0+", "", d$UV_HGDE_KT), fuel = d$UV_RV_FUEL,
                     date = d$date, value = d$value, stringsAsFactors = FALSE)
  data <- data[data$canton != "_U", , drop = FALSE]
  cantons <- intersect(c("_T", as.character(1:26)), unique(data$canton))
  if (length(setdiff(as.character(1:26), cantons)))
    stop("new_vehicles_canton: expected cantons 1..26, missing ",
         paste(setdiff(as.character(1:26), cantons), collapse = ", "))
  data <- data[order(match(data$canton, cantons), data$fuel, data$date), , drop = FALSE]

  meta <- list(
    source = list(url = "https://www.bfs.admin.ch/asset/en/px-x-1103020200_120"),
    license = "fso", frequency = "monthly", topic = "Mobility",
    updated = .sdmx_release_date(flow[1], flow[2], flow[3]),
    dimensions = list(
      canton = list(levels = setNames(lapply(cantons, function(x) list()), cantons)),
      fuel   = .ivs_fuel_dim(data)
    )
  )
  list(id = dataset_id, data = data, meta = meta)
}

# Vacant dwellings, national annual: count + the official vacancy rate
# (Leerwohnungsziffer). SDMX CH1.LWZ / DF_LWZ_1 version 1.1.0, sliced to Switzerland
# total. Version 1.0.0 stopped at the 2025 count; 1.1.0 carries 2026 (published
# 2026-09-10). 1.1.0 renamed the measure codes (V -> OBS, PC -> RATE) and widened
# the key to WOHN_ANZAHL.LEERWOHN_TYP.MEASURE_DIMENSION.FREQ with the same
# national code 8100; we map them back so the series codes (V, PC) stay stable.
# The rate has no value for 1995-96 (status O = missing): dropped by sdmx_sliced.
fso_sdmx_vacant_dwellings <- function(dataset_id = "ch_fso_vacant_dwellings") {
  flow <- c("CH1.LWZ", "DF_LWZ_1", "1.1.0")   # agency, flow, version
  d <- sdmx_sliced(flow[1], flow[2], flow[3], "8100._T._T..A",
    c("GR_KT_GDE", "WOHN_ANZAHL", "LEERWOHN_TYP", "MEASURE_DIMENSION", "FREQ"))
  d <- d[d$MEASURE_DIMENSION %in% c("OBS", "RATE"), , drop = FALSE]
  measure <- c(OBS = "V", RATE = "PC")[d$MEASURE_DIMENSION]
  data <- data.frame(measure = unname(measure), date = d$date, value = d$value,
                     stringsAsFactors = FALSE)
  data <- data[order(data$measure, data$date), ]

  meta <- list(
    source = list(url = "https://www.bfs.admin.ch/asset/en/DF_LWZ_1"),
    license = "fso", frequency = "annual", topic = "Construction and housing",
    updated = .sdmx_release_date(flow[1], flow[2], flow[3]),
    dimensions = list(measure = list(
      levels = list(
        PC = list(),
        V  = list()
      )
    ))
  )
  list(id = dataset_id, data = data, meta = meta)
}

# Foreign cross-border commuters (Grenzgaenger), quarterly, by canton of work.
# SDMX CH1.GGS / DF_GGS_1, DSD order NOGA.CNTRY.FREQ.SEX.WORK_CANTON; sliced to the
# national total over NOGA/country/sex, leaving the 26-canton breakdown (+ _T total).
# Model-based estimate, so values are NON-integer; do not round.
fso_sdmx_cross_border_commuters <- function(dataset_id = "ch_fso_cross_border_commuters") {
  flow <- c("CH1.GGS", "DF_GGS_1", "1.0.0")   # agency, flow, version
  d <- sdmx_sliced(flow[1], flow[2], flow[3], "_T._T.Q._T.",
                   c("NOGA", "CNTRY", "FREQ", "SEX", "WORK_CANTON"))
  data <- data.frame(canton = d$WORK_CANTON, date = d$date, value = d$value,
                     stringsAsFactors = FALSE)
  data <- data[order(data$canton, data$date), , drop = FALSE]

  # Standard BFS canton numbering (1=ZH .. 26=JU); _T = Switzerland total.
  # Canton display labels live in the datasheet ## Labels block.
  present <- unique(as.character(data$canton))
  levels <- setNames(lapply(present, function(x) list()), present)
  kids <- setdiff(present, "_T")

  meta <- list(
    source = list(url = "https://www.bfs.admin.ch/asset/en/px-x-0302010000_101"),
    license = "fso", frequency = "quarterly", topic = "Labour",
    updated = .sdmx_release_date(flow[1], flow[2], flow[3]),
    dimensions = list(canton = list(
      levels = levels,
      hierarchy = if (length(kids)) list("_T" = setNames(lapply(kids, function(x) list()), kids))
    ))
  )
  list(id = dataset_id, data = data, meta = meta)
}

# Detailed permanent resident population by nationality x sex, annual (STATPOP).
# SDMX CH1.STATPOP / DF_STATPOP_REGLING_PERM, DSD order
# REG_LING.NATIONALITY_CATEGORY.SEX.AGE.FREQ; sliced to permanent
# residents, all language regions, age total, annual. Concept-distinct from
# ch_fso_pop (the 1861- demographic balance) — this is the recent nationality/sex
# stock. Value = year-end stock.
# Read from DF_STATPOP_REGLING_PERM (permanent residents only, no POPULATION_TYPE
# dimension): DF_STATPOP_REGLING stops at 2024, REGLING_PERM carries 2025 and gives
# identical values for 2010-2024.
fso_sdmx_pop_detail <- function(dataset_id = "ch_fso_pop_detail") {
  flow <- c("CH1.STATPOP", "DF_STATPOP_REGLING_PERM", "1.0.0")   # agency, flow, version
  d <- sdmx_sliced(flow[1], flow[2], flow[3], "_T..._T.A",
                   c("REG_LING", "NATIONALITY_CATEGORY", "SEX", "AGE", "FREQ"))
  data <- data.frame(nationality = d$NATIONALITY_CATEGORY, sex = d$SEX,
                     date = d$date, value = d$value, stringsAsFactors = FALSE)
  data <- data[order(data$nationality, data$sex, data$date), , drop = FALSE]

  # Total-first level order; the labels live in the datasheet ## Labels block.
  mk <- function(present, total = "_T") {
    keys <- intersect(c(total, setdiff(present, total)), present)
    levels <- setNames(lapply(keys, function(x) list()), keys)
    kids <- setdiff(keys, total)
    list(levels = levels,
         hierarchy = if (length(kids)) setNames(list(setNames(lapply(kids, function(x) list()), kids)), total))
  }

  meta <- list(
    source = list(url = "https://www.bfs.admin.ch/asset/en/DF_STATPOP_REGLING_PERM"),
    license = "fso", frequency = "annual", topic = "Population",
    updated = .sdmx_release_date(flow[1], flow[2], flow[3]),
    dimensions = list(
      nationality = mk(unique(as.character(data$nationality))),
      sex         = mk(unique(as.character(data$sex)))
    )
  )
  list(id = dataset_id, data = data, meta = meta)
}

# BESTA employment-outlook index, quarterly, by economic division (issue #62).
# FSO retired PX table px-x-0602000000_105 (PX-Web answers 400, its DAM asset has
# no master any more, only a "related-replaced" link) and moved the cube to SDMX
# CH1.BESTA / DF_BESTA_PREV1, DSD order NOGA.PREVISIONS.WEIGHT.FREQ. Key `.5.1.Q`
# pins the composite index (PREVISIONS 5) weighted by jobs (WEIGHT 1), as before.
# The flow starts in 1991-Q3 but is empty until 2004-Q1; empty cells are dropped.
#
# The SDMX flow codes the divisions as NOGA letters ("B-S", "24_25"); the PX cube
# used division ranges ("5-96", "24-25"). We map back to the PX codes so the
# published series ids, the datasheet default and the `noga-range` hierarchy stay
# as they were. Same 20 divisions and periods; checked 2026-12-09 against the last
# PX-Web vintage, a few dozen 2004-2019 cells come out 0.01 higher (rounding of the
# two-decimal values differs between the channels). Labels come from CL_NOGA_KE.
.BESTA_OUTLOOK_NOGA <- c(                      # PX code = SDMX code, display order
  "5-96"  = "B-S",   "5-43"  = "B-F",   "10-33" = "C",     "24-25" = "24_25",
  "26"    = "26",    "28"    = "28",    "41-43" = "F",     "45-96" = "G-S",
  "45-47" = "G",     "49-53" = "H",     "55-56" = "I",     "58-63" = "J",
  "62-63" = "62_63", "64-66" = "K",     "68-75" = "L_M",   "77-82" = "N",
  "84"    = "O",     "85"    = "P",     "86-88" = "Q",     "90-96" = "R_S"
)

fso_sdmx_besta_outlook <- function(dataset_id = "ch_fso_besta_outlook") {
  flow <- c("CH1.BESTA", "DF_BESTA_PREV1", "1.0.0")   # agency, flow, version
  d <- sdmx_sliced(flow[1], flow[2], flow[3], ".5.1.Q",
                   c("NOGA", "PREVISIONS", "WEIGHT", "FREQ"))
  to_px <- setNames(names(.BESTA_OUTLOOK_NOGA), .BESTA_OUTLOOK_NOGA)
  got <- unique(d$NOGA)
  if (length(setdiff(got, names(to_px))) || length(setdiff(names(to_px), got)))
    stop("besta_outlook: NOGA codes changed upstream; unmapped: ",
         paste(setdiff(got, names(to_px)), collapse = ", "), "; missing: ",
         paste(setdiff(names(to_px), got), collapse = ", "))

  data <- tibble::tibble(Wirtschaftsabteilung = unname(to_px[d$NOGA]),
                         date = d$date, value = d$value) |>
    dplyr::arrange(Wirtschaftsabteilung, date)

  # Labels: CL_NOGA_KE in en/de/fr/it, code prefix stripped and capitals recased
  # while still keyed by the SDMX code, then re-keyed to the PX code.
  structure <- .sdmx_codelists(flow[1], flow[2], flow[3])
  cl <- structure$codelists$CL_NOGA_KE
  sdmx_codes <- unname(.BESTA_OUTLOOK_NOGA)
  dim <- list(
    label = structure$concepts$NOGA,
    levels = setNames(lapply(sdmx_codes, function(code) {
      list(label = cl[[code]] %||% list(en = code))
    }), sdmx_codes)
  )
  dim <- tidy_level_labels(dim, case_ref = .sdmx_noga_case_ref())
  names(dim$levels) <- names(.BESTA_OUTLOOK_NOGA)

  meta <- list(
    source = list(url = "https://www.bfs.admin.ch/asset/en/px-x-0602000000_105"),
    license = "fso", frequency = "quarterly", topic = "Labour",
    updated = .sdmx_release_date(flow[1], flow[2], flow[3]),
    dimensions = list(Wirtschaftsabteilung = dim)
  )
  list(id = dataset_id, data = data, meta = meta)
}

`%||%` <- function(a, b) if (is.null(a)) b else a
