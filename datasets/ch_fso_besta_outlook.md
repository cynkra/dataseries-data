# Employment outlook index by economic division

- **id**: ch_fso_besta_outlook
- **title**: Employment outlook | de: Beschäftigungsaussichten | fr: Perspectives d'emploi | it: Prospettive occupazionali
- **concept**: Labour / Employment outlook
- **canonical**: yes
- **source**: fso
- **license**: fso (free reuse, attribution required)
- **frequency**: quarterly
- **coverage**: 2004-Q1 .. 2026-Q3
- **series**: 20

## What is special
Swiss firms' hiring intentions for the next three months, by industry. Above 1.0 means net hiring planned, below 1.0 net cuts.

## Access
- **type**: fso-sdmx — FSO SDMX (disseminate.stats.swiss), sliced to one index variant
- **flow**: `CH1.BESTA/DF_BESTA_PREV1/1.0.0` (agency `CH1.BESTA`, dataflow `DF_BESTA_PREV1`, version 1.0.0)
- **call**: `fso_sdmx_besta_outlook("ch_fso_besta_outlook")`
- Until the 2026-08-27 release this came from PX-Web table `px-x-0602000000_105`. FSO
  retired it in favour of the SDMX flow: PX-Web answers 400 and the DAM asset only
  carries a "related-replaced" link to stats.swiss (issue #62).

## Parsing recipe
- One pre-sliced SDMX key `.5.1.Q` (DSD order `NOGA.PREVISIONS.WEIGHT.FREQ`) pins
  the **composite index** (`PREVISIONS` = `5`) weighted by **jobs** (`WEIGHT` = `1`)
  across all 20 NOGA divisions, leaving `NOGA`. The flow starts in 1991-Q3 but is
  empty until 2004-Q1; empty cells are dropped.
- `NOGA` codes are mapped back to the PX-Web range codes the dataset has always
  published (`B-S` → `5-96`, `B-F` → `5-43`, `C` → `10-33`, `24_25` → `24-25`,
  `G-S` → `45-96`, `62_63` → `62-63`, …; table in
  `R/source_fso_sdmx.R::.BESTA_OUTLOOK_NOGA`), stored as `Wirtschaftsabteilung`.
  An unmapped or missing code stops the fetch.
- `TIME_PERIOD` (`YYYY-Qn`) → first-of-quarter ISO.
- Level labels from codelist `CL_NOGA_KE` (en/de/fr/it): code prefix dropped,
  capitals recased via `tidy_level_labels()`. `## Labels` pins three: the total
  ("Total"; the codelist calls `B-S` "Industry, construction and services"), and
  `68-75` / `90-96`, whose combined codes `L_M` / `R_S` have no Eurostat casing
  reference, so their German would stay in capitals.

## Dimensions
- `Wirtschaftsabteilung` (Economic division): 20 NOGA aggregates. `5-96` = Total (the
  default), `5-43` Sector II, `45-96` Sector III, plus the divisional breakdown
  (manufacturing, construction, trade, finance, health, …). Same coding as `ch_fso_besta`.

## Labels
- **units**: Index | de: Index | fr: Indice | it: Indice
- dim: Wirtschaftsabteilung
  - **label**: Economic division | de: Wirtschaftsabteilung | fr: Division économique | it: Divisione economica
  - 5-96: Total | de: Total | fr: Total | it: Totale
  - 68-75: Real estate and scientific service activities | de: Grundstücks- und Wohnungswesen, freiberufliche, wissenschaftliche, technische Dienstleistungen | fr: Activités immobilières et activités spécialisées | it: Attività immobiliari, professionali, scientifiche e tecniche
  - 90-96: Arts, entertainment and recreation; other service activities | de: Kunst, Unterhaltung und Erholung, sonstige Dienstleistungen | fr: Arts, spectacles, autres activités de services | it: Attività artistiche, di divertimento e altre attività di servizi

## Display
- **split**: Wirtschaftsabteilung
- **single-select**:
- **default**: Wirtschaftsabteilung=5-96
- **transform**: level
- **seasonal adjustment**: n/a (it is already a diffusion-style ratio)

## Hierarchy
NOGA division ranges nest by containment (`5-96` ⊃ `5-43`/`45-96` ⊃ groups); derived.
- derive: noga-range

## Caveats / simplifications
- It is an **index** (ratio around 1.0, observed 0.67–1.22), not a level/count — do
  not apply a YoY transform. Flag the 1.0 neutral line.
- Not seasonally adjusted. The "by businesses" weighting variant and the component
  shares (maintain/increase/decrease) are not shipped; the jobs-weighted composite
  matches the BESTA headline convention.

## Provenance
Script: `R/source_fso_sdmx.R::fso_sdmx_besta_outlook` (wired in `R/pipeline.R`).
Datasheet authored 2026-06-02; verified live 2026-06-02 (1780 rows, 20 divisions, Total Q1 2026 ≈ 1.03).
Moved to SDMX 2026-12-09: 1820 rows (2004-Q1..2026-Q3). Against the last PX-Web vintage
(1800 cells to 2026-Q2) a few dozen historical cells are 0.01 higher, scattered across
2004-2019: a rounding difference between the two channels, not a revision.

## What is special (de)
Einstellungsabsichten Schweizer Firmen für die nächsten drei Monate, nach Branche. Über 1.0 bedeutet geplanter Stellenaufbau, unter 1.0 Abbau.

## What is special (fr)
Intentions d'embauche des entreprises suisses pour les trois prochains mois, par branche. Au-dessus de 1.0 : embauches nettes ; en dessous : réductions.

## What is special (it)
Intenzioni di assunzione delle imprese svizzere per i prossimi tre mesi, per ramo. Sopra 1.0 assunzioni nette, sotto 1.0 riduzioni.
