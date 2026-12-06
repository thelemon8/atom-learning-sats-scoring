-- Example BigQuery query: reconstruct every pupil's SATs score as of any point in time.
-- Change `as_of_timestamp` to any historical timestamp to reproduce scores exactly as they stood.

declare as_of_timestamp timestamp default timestamp('2026-03-01 00:00:00 UTC');

select
    pupil_id,
    subject_name,
    is_national_sats_subject,
    sitting_sequence_number as completed_sittings_as_of_date,
    cumulative_pct_score,
    cumulative_sats_score as sats_score_as_of_date,
    sats_standard,
    effective_from as last_answered_at,
    sitting_closed_at
from `atom-analytics-candidates.abdiaziz_farah.fct_pupil_subject_sats_history`
where as_of_timestamp >= effective_from
  and (as_of_timestamp < effective_to or effective_to is null)
order by pupil_id, subject_name;
