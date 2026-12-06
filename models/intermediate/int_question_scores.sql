{{
  config(
    materialized='incremental',
    unique_key=['session_id', 'question_id'],
    incremental_strategy='merge',
    partition_by={'field': 'answered_date', 'data_type': 'date', 'granularity': 'day'},
    cluster_by=['pupil_id', 'subject_id', 'session_id']
  )
}}

-- Grain: (session_id, question_id)
-- Incremental question-level rollup built to scale to 100M+ response rows.
-- Handles multi-part / multi-select questions (multiple response_id rows sharing the same
-- session_id, question_id, and answered_at) via equal-weight partial credit AVG(is_correct).

with responses as (
    select *
    from {{ ref('stg_responses') }}
    {% if is_incremental() %}
    -- 3-day lookback window absorbs late-arriving responses while remaining idempotent
    where answered_date >= (
        select date_sub(max(answered_date), interval 3 day)
        from {{ this }}
    )
    {% endif %}
),

hierarchy as (
    select
        question_id,
        subject_id,
        subject_name,
        is_scorable_academic_subject,
        is_national_sats_subject,
        benchmark_curve
    from {{ ref('stg_course_hierarchy') }}
)

select
    r.session_id,
    r.question_id,
    any_value(r.pupil_id) as pupil_id,
    any_value(h.subject_id) as subject_id,
    any_value(h.subject_name) as subject_name,
    any_value(h.is_scorable_academic_subject) as is_scorable_academic_subject,
    any_value(h.is_national_sats_subject) as is_national_sats_subject,
    any_value(h.benchmark_curve) as benchmark_curve,
    count(*) as response_part_count,
    avg(if(r.is_correct, 1.0, 0.0)) as question_mark,
    logical_and(r.is_no_attempt) as is_no_attempt,
    max(r.seconds_taken) as seconds_taken,
    min(r.question_number) as question_number,
    max(r.answered_at) as answered_at,
    date(max(r.answered_at)) as answered_date
from responses as r
inner join hierarchy as h
    on r.question_id = h.question_id
group by
    r.session_id,
    r.question_id
