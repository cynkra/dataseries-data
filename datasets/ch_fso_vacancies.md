# Job vacancies by economic division

- **id**: ch_fso_vacancies
- **title**: Job vacancies | de: Offene Stellen | fr: Postes vacants | it: Posti vacanti
- **concept**: Labour / Job vacancies
- **canonical**: yes
- **source**: fso
- **license**: fso (free reuse, attribution required)
- **frequency**: quarterly
- **coverage**: 1992-04 .. 2026-07
- **series**: 60
- **updated**: 2026-11-26 (release timestamp of the flow's live "Actual" content constraint)

## What is special
Job vacancies posted by Swiss firms, by industry, as a count, an index and a rate. A leading signal: postings move before employment does.

## Access
- **type**: fso-sdmx — FSO SDMX (disseminate.stats.swiss, agency CH1.BESTA), sliced to three indicators
- **flow**: `CH1.BESTA/DF_BESTA_VAC1/1.0.0`
- **call**: `fso_sdmx_vacancies("ch_fso_vacancies")` (`R/source_fso_sdmx_besta.R`)
- Until the 2026-08-27 release this came from PX-Web table `px-x-0602000000_103`. With
  the 2026-11-26 release FSO retired it: PX-Web answers 400 and the DAM asset only
  carries a "related-replaced" link to this flow (issue #61).

## Parsing recipe
- One pre-sliced SDMX key `.VAC_NBR+VAC_NBR_INDEX+VAC_RATE.Q` (DSD order
  `NOGA.INDICATOR_VAC.FREQ`): the count, the index and the rate for all 20 NOGA
  aggregates. The flow's seasonally adjusted variants (`*_SEASADJ*`) were not in the
  PX table and are not fetched.
- `INDICATOR_VAC` is mapped back to the PX `Offene Stellen` codes (`VAC_NBR` → `1`,
  `VAC_NBR_INDEX` → `2`, `VAC_RATE` → `3`) and `NOGA` to the PX range codes
  (`B-S` → `5-96`, `L_M` → `68-75`, `Nx78` → `77+79-82`, `R_S` → `90-96`, …; table in
  `R/source_fso_sdmx_besta.R::.BESTA_NOGA`), so series ids are unchanged.
- `TIME_PERIOD` (`YYYY-Qn`) → first-of-quarter ISO; empty cells are dropped (the count
  and the rate start in 2003-Q2, the index in 1992-Q2).
- Level labels from codelists `CL_BESTA_RESULT_DIFF` and `CL_NOGA_KE` (en/de/fr/it),
  code prefix dropped and section capitals recased by `tidy_level_labels()`.
- The index and the rate come with two decimals; PX-Web showed one. Against the last
  PX-Web vintage the counts are identical (bar the 2026-Q2 revision) and the index and
  rate agree to within that rounding (|diff| <= 0.05).

## Dimensions
- `Offene Stellen` (Job vacancies, the unit/measure): `1` = count of vacancies,
  `2` = index (2021 = 100), `3` = rate (in %). All three are kept, so values
  mix counts, index points and percentages.
- `Wirtschaftsabteilung` (Economic division): 20 NOGA codes. `5-96` total;
  `5-43` Sector II, `45-96` Sector III; division/aggregate codes such as
  `10-33` Manufacturing, `41-43` Construction, `55-56` Hotels and gastronomy,
  `64-66` Finance, `68-75` Real estate and scientific services, `86-88` Health.

## Labels
- dim: `Offene Stellen`
  - **label**: Job vacancies | de: Offene Stellen | fr: Places vacantes | it: Posti liberi
  - **units** 1: Number of vacancies | de: Anzahl offene Stellen | fr: Nombre de places vacantes | it: Numero di posti vacanti
  - **units** 2: Index | de: Index | fr: Indice | it: Indice
  - **units** 3: Percent | de: Prozent | fr: Pour cent | it: Percento
  - 2: Index (2021 = 100) | de: Index (2021 = 100) | fr: Indice (2021 = 100) | it: Indice (2021 = 100)
- dim: Wirtschaftsabteilung
  - 5-96: Total | de: Total | fr: Total | it: Totale
  - 68-75: Real estate and scientific service activities | de: Grundstücks- und Wohnungswesen, freiberufliche, wissenschaftliche, technische Dienstleistungen | fr: Activités immobilières et activités spécialisées | it: Attività immobiliari, professionali, scientifiche e tecniche
  - 90-96: Arts, entertainment and recreation; other service activities | de: Kunst, Unterhaltung und Erholung, sonstige Dienstleistungen | fr: Arts, spectacles, autres activités de services | it: Attività artistiche, di divertimento e altre attività di servizi

## Display
- **split**: Wirtschaftsabteilung
- **single-select**: Offene Stellen
- **default**: Wirtschaftsabteilung=5-96, Offene Stellen=1
- **transform**: level
- **seasonal adjustment**: n/a

`Wirtschaftsabteilung` (the 20 NOGA economic divisions) is the breakdown a user compares
as lines, so it is the split; `Offene Stellen` is a unit/measure dimension (count / index
/ rate), so it is single-select rather than split. The headline default opens on the
economy-wide total division (`5-96`) and the primary measure, the count of vacancies
(`Offene Stellen=1`), not the 2021-rebased index the most-observations guess picked.
Transform stays at `level`.

## Hierarchy
NOGA division ranges nest by containment (`5-96` ⊃ `5-43`/`45-96` ⊃ groups); derived.
- derive: noga-range

## Caveats / simplifications
- The `Offene Stellen` dimension mixes three units of the same concept (count,
  index, rate), so a chart spanning all three has a meaningless scale. Select one.
- The three `Offene Stellen` measures share one `value` column; consumers must
  read the unit from that dimension, not the value magnitude.
- Coverage start differs by slice: the count/rate begin earlier than the index
  series; the dataset start (1992-04) is the earliest across all slices.
- `## Labels` pins three NOGA labels: the total (the codelist calls `B-S` "Industry,
  construction and services") and `68-75` / `90-96`, whose combined codes `L_M` / `R_S`
  have no Eurostat casing reference, so their German would stay in capitals. It also
  keeps the dimension's own label: the flow calls it "Indicator".

## Provenance
Script: `R/source_fso_sdmx_besta.R::fso_sdmx_vacancies` (wired in `R/pipeline.R`).
Datasheet authored 2026-06-01; moved to SDMX 2026-12-09.

## What is special (de)
Von Schweizer Firmen ausgeschriebene offene Stellen, nach Branche, als Anzahl, Index und Quote. Ein Frühindikator: Ausschreibungen bewegen sich vor der Beschäftigung.

## What is special (fr)
Postes vacants publiés par les entreprises suisses, par branche, en nombre, en indice et en taux. Un indicateur avancé : les annonces bougent avant l'emploi.

## What is special (it)
Posti vacanti pubblicati dalle imprese svizzere, per ramo, come numero, indice e tasso. Un indicatore anticipatore: gli annunci si muovono prima dell'occupazione.
