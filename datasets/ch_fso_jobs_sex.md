# Jobs by region, sector and sex

- **id**: ch_fso_jobs_sex
- **title**: Jobs by region, sector and sex | de: Beschäftigte nach Region, Sektor und Geschlecht | fr: Emplois par région, secteur et sexe | it: Impieghi per regione, settore e sesso
- **concept**: Labour / Employment / jobs
- **canonical**: no (alternate / breakdown of `ch_fso_besta`)
- **source**: fso
- **license**: fso (free reuse, attribution required)
- **frequency**: quarterly
- **coverage**: 1991-07 .. 2026-07
- **series**: 336
- **updated**: 2026-11-26 (release timestamp of the flow's live "Actual" content constraint)

## What is special
Swiss jobs split by region, sector, full-time or part-time, and sex, the breakdowns the headline employment series reports only as a total. Sector detail stops at industry versus services; for economic divisions use `ch_fso_besta`.

## Access
- **type**: fso-sdmx — FSO SDMX (disseminate.stats.swiss, agency CH1.BESTA), sliced to six occupation-rate levels
- **flow**: `CH1.BESTA/DF_BESTA_EMPL2/1.0.0`
- **call**: `fso_sdmx_jobs_sex("ch_fso_jobs_sex")` (`R/source_fso_sdmx_besta.R`)
- Until the 2026-08-27 release this came from PX-Web table `px-x-0602000000_102`. With
  the 2026-11-26 release FSO retired it: PX-Web answers 400 and the DAM asset only
  carries a "related-replaced" link to this flow (issue #60).

## Parsing recipe
- One pre-sliced SDMX key `..0+1+6+7+8+10..Q` (DSD order
  `REGION.SECTOR.OCCUPATION_RATE.SEX.FREQ`): all regions, sectors and sexes, and the
  six occupation-rate levels the PX table had. The flow's FTE index (`9`) and the
  part-time split (`2` 50-89%, `3` 15-49%, `4` <15%) were not in it and are not fetched.
- Codes are mapped back to the PX ones, so series ids are unchanged: `REGION`
  `CH0`/`CH01`..`CH07` → `Grossregion` `0`/`1`..`7`; `SECTOR` `B-S`/`B-F`/`G-S` →
  `Wirtschaftssektor` `TOT`/`2`/`3`; `OCCUPATION_RATE` `0`/`1`/`6`/`7`/`8`/`10` →
  `Beschäftigungsgrad` `TOT`/`1`/`2`/`3`/`4`/`4.1`; `SEX` `_T`/`1`/`2` → `Geschlecht`
  `TOT`/`1`/`2`.
- `TIME_PERIOD` (`YYYY-Qn`) → first-of-quarter ISO; empty cells dropped.
- Level labels from the flow's codelists (en/de/fr/it). The region codelist
  (`CL_NUTS2024`) is not translated ("Région lémanique" in every language), so the
  eight region labels are set in `## Labels`.
- Against the last PX-Web vintage: headcounts identical (bar the 2026-Q2 revision);
  FTE (`4`) now whole numbers (PX-Web had one decimal, |diff| <= 0.5); the two
  seasonally adjusted levels (`3`, `4.1`) re-estimated over their whole history, as
  every release does. Six national series now start in 1991-Q3 instead of 1995-Q3.

## Dimensions
- `Grossregion` (Major region): `0` Switzerland; `1` Lake Geneva, `2` Espace
  Mittelland, `3` North-Western Switzerland, `4` Zurich Region, `5` Eastern
  Switzerland, `6` Central Switzerland, `7` Ticino.
- `Wirtschaftssektor` (Economic sector): `TOT` industry, construction and services
  (sectors 2-3), `2` secondary sector, `3` services.
- `Beschäftigungsgrad` (Employment rate): `TOT` total, `1` full time, `2` part
  time, `3` total seasonally adjusted, `4` full-time equivalents, `4.1` FTE
  seasonally adjusted.
- `Geschlecht` (Sex): `TOT` total, `1` male, `2` female.

## Labels
- **units**: Number of jobs, or full-time equivalents | de: Anzahl Beschäftigte oder Vollzeitäquivalente | fr: Nombre d'emplois ou équivalents plein temps | it: Numero di impieghi o equivalenti a tempo pieno
- dim: Grossregion
  - **label**: Major region | de: Grossregion | fr: Grande région | it: Grande regione
  - 0: Switzerland | de: Schweiz | fr: Suisse | it: Svizzera
  - 1: Lake Geneva region | de: Genferseeregion | fr: Région lémanique | it: Regione del Lemano
  - 2: Espace Mittelland | de: Espace Mittelland | fr: Espace Mittelland | it: Espace Mittelland
  - 3: North-Western Switzerland | de: Nordwestschweiz | fr: Suisse du Nord-Ouest | it: Svizzera nordoccidentale
  - 4: Zurich Region | de: Zürich | fr: Zurich | it: Zurigo
  - 5: Eastern Switzerland | de: Ostschweiz | fr: Suisse orientale | it: Svizzera orientale
  - 6: Central Switzerland | de: Zentralschweiz | fr: Suisse centrale | it: Svizzera centrale
  - 7: Ticino | de: Tessin | fr: Tessin | it: Ticino

## Display
- **split**: Geschlecht
- **single-select**: Beschäftigungsgrad
- **default**: Geschlecht=TOT, Grossregion=0, Wirtschaftssektor=TOT, Beschäftigungsgrad=TOT
- **transform**: level
- **seasonal adjustment**: lives inside `Beschäftigungsgrad` (levels `3` total SA and
  `4.1` FTE SA); the opening view uses the non-adjusted total (`TOT`), the SA levels
  are available as toggles

## Hierarchy
`0 Switzerland` is the national total over the seven major regions, but FSO lists it as their sibling; nest the regions under Switzerland.
- dim: Grossregion
- derive: under-root 0

## Caveats / simplifications
- Mixed measures share one `value` column: headcount levels and full-time-
  equivalent levels coexist under `Beschäftigungsgrad`, and two levels are
  seasonally adjusted. Read the unit/adjustment from the dimension, not the
  magnitude.
- Sector detail is coarse (total / Sector 2 / Sector 3) compared with BESTA's
  NOGA divisions; use BESTA for fine industry cuts.

## Provenance
Script: `R/source_fso_sdmx_besta.R::fso_sdmx_jobs_sex` (wired in `R/pipeline.R`).
Datasheet authored 2026-06-01; moved to SDMX 2026-12-09.

## What is special (de)
Schweizer Stellen nach Region, Sektor, Voll- oder Teilzeit und Geschlecht: die Gliederungen, welche die Hauptreihe nur als Total ausweist. Die Sektorgliederung endet bei Industrie und Dienstleistungen; für Wirtschaftsabteilungen siehe `ch_fso_besta`.

## What is special (fr)
Emplois suisses par région, secteur, temps plein ou partiel et sexe : les ventilations que la série principale ne publie qu'en total. Le détail sectoriel s'arrête à l'industrie et aux services ; pour les divisions économiques, voir `ch_fso_besta`.

## What is special (it)
Posti di lavoro svizzeri per regione, settore, tempo pieno o parziale e sesso: le ripartizioni che la serie principale riporta solo come totale. Il dettaglio settoriale si ferma a industria e servizi; per le divisioni economiche si veda `ch_fso_besta`.
