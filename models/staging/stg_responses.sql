-- Cleaned response events with answered_date extracted for BigQuery partitioning.
select
    response_id,
    pupil_id,
    session_id,
    lower(trim(session_type)) as response_session_type,
    question_id,
    coalesce(is_correct, false) as is_correct,
    coalesce(is_no_attempt, false) as is_no_attempt,
    seconds_taken,
    question_number,
    answered_at,
    date(answered_at) as answered_date
from {{ source('de_raw', 'responses') }}
where response_id is not null
  and session_id is not null
  and pupil_id is not null
  and question_id is not null
