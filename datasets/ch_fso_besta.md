# Jobs by economic division (quarterly)

- **id**: ch_fso_besta
- **title**: Jobs by economic division | de: Beschäftigte nach Wirtschaftsabteilung | fr: Emplois par division économique | it: Impieghi per divisione economica
- **keywords**: employment | de: Beschäftigung | fr: emploi | it: occupazione
- **concept**: Labour / Employment / jobs
- **canonical**: yes
- **featured**: Employment
- **source**: fso
- **license**: fso (free reuse, attribution required)
- **frequency**: quarterly
- **coverage**: 1991-07 .. 2026-07
- **series**: 60
- **updated**: 2026-11-26 (release timestamp of the flow's live "Actual" content constraint)

## What is special
Number of jobs in Switzerland by industry, quarterly, down to two-digit divisions such as pharmaceuticals, financial services and health.

## Access
- **type**: fso-sdmx — FSO SDMX (disseminate.stats.swiss, agency CH1.BESTA), sliced to the headline
- **flow**: `CH1.BESTA/DF_BESTA_EMPL1/1.0.0`
- **call**: `fso_sdmx_besta("ch_fso_besta")` (`R/source_fso_sdmx_besta.R`)
- Until the 2026-08-27 release this came from PX table `px-x-0602000000_101`, first via
  PX-Web, then (after FSO broke the PX-Web cube on 2026-08-28, issue #33) as the DAM
  `.px`/CSV master. With the 2026-11-26 release FSO retired the PX table: PX-Web answers
  400 and the DAM asset (every vintage) lost its master link, keeping only a
  "related-replaced" link to this flow (issue #59).

## Parsing recipe
- One pre-sliced SDMX key `.0._T.Q` (DSD order `NOGA.OCCUPATION_RATE.SEX.FREQ`): all
  occupation rates together (`0` = full-time and part-time) and both sexes (`_T`),
  every NOGA code. ~8.5k rows, one GET.
- `NOGA` codes are mapped back to the PX range codes the dataset has always published
  (`B-S` → `5-96`, `B-F` → `5-43`, `B` → `5-9`, `C` → `10-33`, `19_20` → `19-20`,
  `L` → `68`, `M` → `69-75`, `N` → `77-82`, `Nx78` → `77+79-82`, `R` → `90-93`, …;
  table in `R/source_fso_sdmx_besta.R::.BESTA_NOGA`) and stored as
  `Wirtschaftsabteilung`. The flow's `L_M` and `R_S` aggregates were not in the PX
  table and are dropped.
- `TIME_PERIOD` (`YYYY-Qn`) → first-of-quarter ISO.
- Level labels from codelist `CL_NOGA_KE` (en/de/fr/it): code prefix dropped, section
  capitals recased by `tidy_level_labels()` against Eurostat NACE.
- Against the last PX vintage (8400 cells to 2026-Q2) every value is identical except
  2026-Q2 for `5-96`, `45-96`, `77-82` and `77+79-82` (the usual revision of the
  previous quarter, -6909 jobs in `77+79-82`).

## Dimensions
- `Wirtschaftsabteilung` (Economic division): 60 NOGA codes. `5-96` = total;
  `5-43` Sector II, `45-96` Sector III; `10-33` Manufacturing and its parts
  (`21` Pharmaceuticals, `26` Watches/electronics, ...); `41-43` Construction;
  service divisions `45`..`96`. Range codes like `10-12` are aggregates of the
  contained two-digit divisions.

The key pins the flow's `OCCUPATION_RATE` and `SEX` to their totals, so neither is a
dimension here: a one-option picker is pure noise. That leaves `Wirtschaftsabteilung` as
the single dimension.

## Labels
- **units**: Number of jobs | de: Anzahl Beschäftigte | fr: Nombre d'emplois | it: Numero di impieghi
- dim: Wirtschaftsabteilung
  - 5-96: Total | de: Total | fr: Total | it: Totale
  - 90-93: Arts, entertainment and recreation | de: Kunst, Unterhaltung und Erholung | fr: Arts, spectacles et activités récréatives | it: Attività artistiche, di intrattenimento e divertimento
  - 45-47: Wholesale and retail trade, repair of motor vehicles | de: Handel, Instandhaltung und Rep. von Kraftfahrzeugen | fr: Commerce, réparation d’automobiles et de motocycles | it: Commercio all'ingrosso e riparazione

## Display
- **split**: Wirtschaftsabteilung
- **single-select**:
- **default**: Wirtschaftsabteilung=5-96
- **transform**: level
- **seasonal adjustment**: n/a (no seasonal-adjustment dimension; only the total
  employment-rate, total-sex slice is fetched)

## Hierarchy
The NOGA division codes are contiguous ranges that nest by containment
(`5-96` Total ⊃ `5-43` Sector II ⊃ `10-33` Manufacturing ⊃ divisions). The tree is
declared by hand because one code defeats the range derivation: `77+79-82` is the
administrative and support services without 78 (employment activities), so it is part
of `77-82`, next to `78` (154,149 + 253,451 = 407,600 against 407,599 for `77-82` in
2025Q4, a rounding difference). A derived tree would place it beside `77-82`, and the
children of `45-96` would then count those jobs twice.
- 5-96
  - 5-43
    - 5-9
    - 10-33
      - 10-12
      - 13-15
      - 16-18
      - 19-20
      - 21
      - 22-23
      - 24-25
      - 26
      - 27
      - 28
      - 29-30
      - 31-33
    - 35
    - 36-39
    - 41-43
      - 41-42
      - 43
  - 45-96
    - 45-47
      - 45
      - 46
      - 47
    - 49-53
      - 49
      - 50-51
      - 52
      - 53
    - 55-56
      - 55
      - 56
    - 58-63
      - 58-60
      - 61
      - 62-63
    - 64-66
      - 64
      - 65
      - 66
    - 68
    - 69-75
      - 69
      - 70
      - 71
      - 72
      - 73-75
    - 77-82
      - 78
      - 77+79-82
    - 84
    - 85
    - 86-88
      - 86
      - 87
      - 88
    - 90-93
    - 94-96

## Caveats / simplifications
- Only the total-level, total-sex slice is captured. The full-time/part-time and
  men/women breakdowns of this exact table are dropped here; the sex breakdown
  lives in the sibling dataset `ch_fso_jobs_sex` (flow `DF_BESTA_EMPL2`).
- `5-96` is labelled Total here; the codelist calls `B-S` "Industry, construction and
  services". The codelist's English label for `R` (`90-93`) wrongly adds "other service
  activities" (that is `S`, `94-96`), so `## Labels` pins it.

## Provenance
Script: `R/source_fso_sdmx_besta.R::fso_sdmx_besta` (wired in `R/pipeline.R`).
Datasheet authored 2026-06-01; moved to SDMX 2026-12-09.

## What is special (de)
Zahl der Stellen in der Schweiz nach Branche, vierteljährlich, bis auf zweistellige Abteilungen wie Pharma, Finanzdienstleistungen und Gesundheit.

## What is special (fr)
Nombre d'emplois en Suisse par branche, trimestriel, jusqu'aux divisions à deux chiffres comme la pharma, la finance et la santé.

## What is special (it)
Numero di posti di lavoro in Svizzera per ramo, trimestrale, fino alle divisioni a due cifre come farmaceutica, finanza e sanità.
