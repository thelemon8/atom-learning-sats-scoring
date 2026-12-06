# Atom Learning: Quest SATs Scoring
 
dbt + BigQuery pipeline turning raw Quest data (`atom-analytics-candidates.de_raw`) into 80-120 SATs-scale scores for every active pupil and academic subject. Materialised and verified in `atom-analytics-candidates.abdiaziz_farah` (all 50 dbt tests passing; 62/62 build steps).
 
```bash
./scripts/run_wap.sh        # Write-Audit-Publish (shadow build -> audit -> BigQuery CLONE)
dbt build --profiles-dir .  # Direct idempotent build
```
 
## Architecture
 
```mermaid
flowchart LR
    A["de_raw (4 tables) + GOV.UK Seeds"]
    B["Staging Views (Clean & GOV.UK Lookup)"]
    C["int_question_scores (Incremental MERGE)"]
    D["int_sitting_scores (1,735 valid)"]
    Q["dq_quarantined_sessions (830 audited)"]
    E["fct_pupil_subject_sats_history (Point-in-Time)"]
    F["mart_pupil_subject_sats_current (App DB Ready)"]
 
    A --> B --> C
    C --> D --> E --> F
    C -.-> Q
```
 
- `seeds/`: Official 2024-2025 GOV.UK KS2 conversion tables (466 rows) and `subject_sats_config.csv`.
- `models/staging/`: Clean views plus the raw-to-scaled conversion lookup (`stg_sats_conversion_curve`, queried via `macros/ks2_scaled_score.sql`).
- `models/intermediate/`: Incremental `int_question_scores`, scored `int_sitting_scores`, and `dq_quarantined_sessions`.
- `models/marts/`: Point-in-time SCD2 ledger (`fct_pupil_subject_sats_history`) and flat app-DB table (`mart_pupil_subject_sats_current`).
- Also included: `macros/wap.sql`, `macros/ks2_scaled_score.sql`, `scripts/run_wap.sh`, `tests/`, `analyses/point_in_time_example.sql`, `docs/ai_chat_log/antigravity_chat_log.md`.
 
## SATs Scoring & Data Decisions
 
Scores map each sitting's share of marks onto the official 2024-2025 DfE KS2 conversion tables (`macros/ks2_scaled_score.sql`, matched to the sitting's school-year `ks2_test_year` with `is_provisional_score` flagged when the summer table is not yet published). Maths uses the 110-mark Mathematics curve (100 at 58/110 = 52.7% in 2025), English averages Reading (50) and GPS (70), and other academic subjects use the 3-paper composite (`is_national_sats_subject = FALSE`). Equivalent raw scores under 3 floor at 80 (`is_below_sats_minimum_threshold = TRUE`).
 
Topic clusters show 3 English paper types and a Maths Arithmetic vs Reasoning split, but `course_hierarchy` exposes only UUIDs, so I avoid routing papers on guessed UUIDs. The Reading and GPS curves differ by at most 1 point, and the seed keeps them separate so routing is a small change once paper metadata exists.
 
### Assumption: scoring Years 1 to 5 on the KS2 scale
 
The brief asks for a score for every pupil, but the GOV.UK tables are calibrated only for Year 6 pupils sitting that year's KS2 papers. To give every pupil a score, I map the percentage a pupil scores on their own year group's Atom paper through the KS2 curve.
 
Treat this as a **KS2-equivalent score, relative to the pupil's age**. It is not a SATs result or a SATs prediction: a Year 3 pupil scoring 104 did well on a Year 3 paper, not necessarily on track for 104 in Year 6. Read each score together with the pupil's year group.
 
- **Why:** Atom's papers are set for each year group, so the percentage already allows for age, and teachers get one familiar scale instead of empty results for Years 1 to 5.
- **Limits:** the curve reflects the difficulty of one Year 6 paper, so applying it elsewhere assumes Atom's papers are equally hard for their age group, which this data cannot test. Years 1 to 5 here average 52-59% (100-102), which is consistent with the approach but doesn't prove it: 100 is the expected-standard threshold, not the national average, and 164 pupils are not a national sample.
- **With more data:** calibrate each year group against Atom's full population (a pupil's position among Atom pupils of the same age, mapped to 80-120), then test it by checking how well Year 5 scores predict the same pupils' actual KS2 results a year later.
 
### Key data quality calls
 
- **Multi-part (choice?) questions:** 2,082 `(session_id, question_id)` pairs have 2-5 rows with identical timestamps and mixed true/false. Scored via partial credit `AVG(IF(is_correct, 1.0, 0.0))` so every question carries equal weight.
- **Non-academic subjects:** Excluded Wellbeing (`style = 'survey'`, 125 sittings) and Screeners (568 timed drills: 14% under 3s per question, Year 1 pupils tagged Year 3).
- **Delayed `finished_at`:** 36 sittings were bulk-closed up to 16 days after `last_answered_at`, reordering 10 sittings. Point-in-time intervals anchor on `last_answered_at` while keeping `sitting_closed_at = finished_at`.
- **Sync gaps & missing rows:** 56 orphan sessions in `responses` lack sitting metadata; 68 completed sittings (39 Sept 2026, 14 mocks, 15 Year 11/14/15 QA entrance exams) have 0 responses. All 830 excluded sessions sit in `dq_quarantined_sessions` with a reason (1,735 + 830 = 2,565, 100% reconciled). Missing question rows (49 English sittings) and `is_no_attempt` score 0 via `GREATEST(total_questions, questions_with_responses)`.
- **Coverage:** 78/242 pupils and Science have no responses; `mart_pupil_subject_sats_current` scaffolds all 242 x 5 = 1,210 rows (NULL score, `No Data`) and exposes the cumulative score alongside `latest_sitting_sats_score`.
 
## Scale, Point-in-Time & Serving
 
- **100M+ rows:** `int_question_scores` uses incremental MERGE, daily partitioning (`answered_date`), clustering (`pupil_id, subject_id, session_id`) and a 3-day lookback for late-arriving responses. Downstream models run at sitting grain (~30x smaller).
- **Idempotency & WAP:** Verified across back-to-back runs. `./scripts/run_wap.sh` builds and tests `*__wap_stage` shadow marts, then promotes them with zero-copy BigQuery `CLONE` only if every test passes. Each table swap is atomic; the two marts are swapped one after the other.
- **Point-in-time & App DB:** `fct_pupil_subject_sats_history` supports as-of queries via `[effective_from, effective_to)`. `mart_pupil_subject_sats_current` is flat, typed, and keyed on `(pupil_id, subject_id)` for direct OLTP UPSERT. New exam years or subjects only need seed CSV edits.
 
## Verified Output (`mart_pupil_subject_sats_current`)
 
| Subject | National SATs | Scored / Total | Avg | Min-Max | High Score | Expected | Below Expected |
|---|---|---:|---:|---|---:|---:|---:|
| English | Yes | 153 / 242 | 103.0 | 87-120 | 16 | 97 | 40 |
| Maths | Yes | 151 / 242 | 101.4 | 80-116 | 11 | 89 | 51 |
| Verbal Reasoning | No | 8 / 242 | 98.4 | 89-111 | 1 | 2 | 5 |
| Non-Verbal Reasoning | No | 3 / 242 | 104.0 | 101-106 | 0 | 3 | 0 |
| Science | No | 0 / 242 | N/A | N/A | 0 | 0 | 0 |
 
## Predicting GCSE Results from Primary-School Work
 
**The idea:** a pupil's results at the end of primary school are the best single guide to their GCSEs. The DfE already uses KS2 results as the starting point for measuring secondary progress. Using some sort of supervised model to forecast GCSE results would be the approach i take.
 
**What data:**
- Real GCSE results for past pupils, linked to their primary records, to learn from
- How each pupil's scores change over Years 3 to 6, not just one final score
- Which topics they are strong or weak in
- How they work: time per question, skipped questions, how consistent they are. And compare to labelled training data. 
 
**Assumptions:**
- The further ahead we predict, the less certain we are. A Year 3 prediction should come with a wider range than a Year 6 one.
- Exams and grade boundaries change over time, so the model needs updating each year
- Atom schools aren't a random sample, so results may not apply to every school
 
**Why this approach:** until Atom has its own pupils reaching GCSE age, start from the DfE's published tables of how KS2 results turn into GCSE grades, then improve them as real outcomes come in. Show teachers a likely range of grades with a confidence interval and the topics to work on, not a single fixed grade 