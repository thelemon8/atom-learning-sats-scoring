-- GOV.UK KS2 raw-to-scaled conversion tables: one row per (exam_year, sats_paper, raw_score).
-- Scores are looked up through the add_ks2_scaled_score macro (macros/ks2_scaled_score.sql).
select
    exam_year,
    published_on,
    sats_paper,
    raw_score,
    max_raw_score,
    -- DfE gives no scaled score for raw marks 0-2: floor at 80 and keep the flag
    coalesce(scaled_score, 80) as scaled_score,
    is_below_minimum_threshold
from {{ ref('ks2_sats_scaled_score_conversion') }}
