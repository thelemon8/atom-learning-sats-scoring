-- Asserts that every computed SATs score across sitting, history, and current marts
-- lies strictly within the official 80-120 scale.

select 'int_sitting_scores' as model_name, session_id as key_id, sitting_sats_score as bad_score
from {{ ref('int_sitting_scores') }}
where sitting_sats_score < 80 or sitting_sats_score > 120

union all

select 'fct_pupil_subject_sats_history', session_id, cumulative_sats_score
from {{ ref('fct_pupil_subject_sats_history') }}
where cumulative_sats_score < 80 or cumulative_sats_score > 120

union all

select 'mart_pupil_subject_sats_current', concat(pupil_id, ':', subject_id), current_sats_score
from {{ ref('mart_pupil_subject_sats_current') }}
where current_sats_score is not null
  and (current_sats_score < 80 or current_sats_score > 120)
