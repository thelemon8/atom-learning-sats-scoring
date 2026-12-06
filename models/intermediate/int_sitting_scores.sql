{{
  config(
    materialized='table',
    partition_by={'field': 'effective_date', 'data_type': 'date', 'granularity': 'day'},
    cluster_by=['pupil_id', 'subject_id']
  )
}}

-- Grain: (session_id)
-- One row per valid, completed, scorable academic sitting.
-- Excludes deleted pupils/sittings, incomplete sittings, surveys (Wellbeing), non-scorable
-- subjects (Screeners) and orphan sessions (all audited in dq_quarantined_sessions).

with question_rollup as (
    select
        session_id,
        pupil_id,
        subject_id,
        subject_name,
        is_scorable_academic_subject,
        is_national_sats_subject,
        benchmark_curve,
        count(*) as questions_with_responses,
        countif(is_no_attempt) as questions_no_attempt,
        sum(question_mark) as marks_awarded,
        min(answered_at) as first_answered_at,
        max(answered_at) as last_answered_at
    from {{ ref('int_question_scores') }}
    group by
        session_id,
        pupil_id,
        subject_id,
        subject_name,
        is_scorable_academic_subject,
        is_national_sats_subject,
        benchmark_curve
),

valid_sittings as (
    select
        q.session_id,
        q.pupil_id,
        s.assessment_id,
        s.session_type,
        s.style,
        s.year_group_at_sitting,
        q.subject_id,
        q.subject_name,
        q.is_national_sats_subject,
        q.benchmark_curve,
        q.questions_with_responses,
        q.questions_no_attempt,
        -- Use paper's official total_questions denominator (missing responses = 0 marks)
        greatest(coalesce(s.total_questions, 0), q.questions_with_responses) as total_questions_denominator,
        q.marks_awarded,
        s.started_at,
        q.last_answered_at,
        s.finished_at as sitting_closed_at,
        -- Anchor point-in-time on event time (last_answered_at) rather than finished_at,
        -- which can be batch auto-closed up to 16 days later and reorder sittings
        q.last_answered_at as effective_at
    from question_rollup as q
    inner join {{ ref('stg_pupils') }} as p
        on q.pupil_id = p.pupil_id
    inner join {{ ref('stg_assessment_sittings') }} as s
        on q.session_id = s.session_id
       and q.pupil_id = s.pupil_id
    where not s.is_deleted
      and s.is_complete
      and s.style != 'survey'
      and q.is_scorable_academic_subject
),

shares as (
    select
        v.*,
        safe_divide(v.marks_awarded, v.total_questions_denominator) as sitting_pct_score,
        safe_divide(v.questions_no_attempt, v.total_questions_denominator) >= 0.5 as is_high_no_attempt_sitting,
        -- The school year runs September to August; a sitting counts towards the next summer's KS2 tests
        extract(year from v.effective_at) + if(extract(month from v.effective_at) >= 9, 1, 0) as ks2_test_year
    from valid_sittings as v
),

-- Score each sitting on the GOV.UK table for its own KS2 year. Until that table is published,
-- use the latest earlier one and flag the score as provisional: it changes when the table is added.
conversion_years as (
    select
        k.ks2_test_year,
        coalesce(
            max(if(c.exam_year <= k.ks2_test_year, c.exam_year, null)),
            min(c.exam_year)
        ) as conversion_exam_year
    from (select distinct ks2_test_year from shares) as k
    cross join (select distinct exam_year from {{ ref('stg_sats_conversion_curve') }}) as c
    group by k.ks2_test_year
),

with_conversion_year as (
    select
        s.*,
        y.conversion_exam_year,
        y.conversion_exam_year != s.ks2_test_year as is_provisional_score
    from shares as s
    left join conversion_years as y
        on s.ks2_test_year = y.ks2_test_year
),

scored as (
    {{ add_ks2_scaled_score(
        'with_conversion_year',
        share='sitting_pct_score',
        score_column='sitting_sats_score',
        below_minimum_column='sitting_below_sats_min_threshold'
    ) }}
)

select
    session_id,
    pupil_id,
    assessment_id,
    session_type,
    style,
    year_group_at_sitting,
    subject_id,
    subject_name,
    is_national_sats_subject,
    benchmark_curve,
    questions_with_responses,
    questions_no_attempt,
    total_questions_denominator,
    -- Unrounded: fct_pupil_subject_sats_history sums these for the running score
    marks_awarded,
    sitting_pct_score,
    sitting_sats_score,
    sitting_below_sats_min_threshold,
    is_high_no_attempt_sitting,
    ks2_test_year,
    conversion_exam_year,
    is_provisional_score,
    started_at,
    last_answered_at,
    sitting_closed_at,
    effective_at,
    date(effective_at) as effective_date
from scored
