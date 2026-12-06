{{
  config(
    materialized='table',
    alias=wap_alias('fct_pupil_subject_sats_history'),
    partition_by={'field': 'effective_date', 'data_type': 'date', 'granularity': 'day'},
    cluster_by=['pupil_id', 'subject_id']
  )
}}

-- Grain: (pupil_id, subject_id, session_id)
-- Point-in-time SCD2-style ledger of every pupil's SATs score progression per subject.
-- effective_from is the sitting's last answer (event time); sitting_closed_at keeps finished_at,
-- which can land days later.
-- Rebuilt from current source data and conversion tables on every run, so it shows each score
-- as of event time with today's data, not necessarily the value an app displayed at the time.
--
-- Point-in-time lookup pattern as of any timestamp T:
--   WHERE T >= effective_from AND (T < effective_to OR effective_to IS NULL)

with ordered_sittings as (
    select
        session_id,
        pupil_id,
        assessment_id,
        year_group_at_sitting,
        subject_id,
        subject_name,
        is_national_sats_subject,
        benchmark_curve,
        total_questions_denominator,
        marks_awarded,
        sitting_pct_score,
        sitting_sats_score,
        is_high_no_attempt_sitting,
        conversion_exam_year,
        is_provisional_score,
        effective_at,
        sitting_closed_at,
        effective_date,
        row_number() over (
            partition by pupil_id, subject_id
            order by effective_at asc, session_id asc
        ) as sitting_sequence_number,
        sum(marks_awarded) over (
            partition by pupil_id, subject_id
            order by effective_at asc, session_id asc
            rows between unbounded preceding and current row
        ) as cumulative_marks_awarded,
        sum(total_questions_denominator) over (
            partition by pupil_id, subject_id
            order by effective_at asc, session_id asc
            rows between unbounded preceding and current row
        ) as cumulative_questions_denominator,
        lead(effective_at) over (
            partition by pupil_id, subject_id
            order by effective_at asc, session_id asc
        ) as effective_to
    from {{ ref('int_sitting_scores') }}
),

with_cumulative_pct as (
    select
        o.*,
        safe_divide(o.cumulative_marks_awarded, o.cumulative_questions_denominator) as cumulative_pct_score
    from ordered_sittings as o
),

-- The running score uses the conversion table of the latest sitting in the window
scored as (
    {{ add_ks2_scaled_score(
        'with_cumulative_pct',
        share='cumulative_pct_score',
        score_column='cumulative_sats_score',
        below_minimum_column='is_below_sats_minimum_threshold'
    ) }}
),

scored_history as (
    select
        pupil_id,
        subject_id,
        subject_name,
        is_national_sats_subject,
        session_id,
        assessment_id,
        year_group_at_sitting,
        sitting_sequence_number,
        total_questions_denominator as sitting_questions_denominator,
        round(marks_awarded, 4) as sitting_marks_awarded,
        round(sitting_pct_score, 4) as sitting_pct_score,
        sitting_sats_score,
        is_high_no_attempt_sitting,
        round(cumulative_marks_awarded, 4) as cumulative_marks_awarded,
        cumulative_questions_denominator,
        round(cumulative_pct_score, 4) as cumulative_pct_score,
        cumulative_sats_score,
        is_below_sats_minimum_threshold,
        conversion_exam_year,
        is_provisional_score,
        -- DfE terms: 100 = expected standard; 110+ = "high score" on the tests
        case
            when cumulative_sats_score >= 110 then 'High Score'
            when cumulative_sats_score >= 100 then 'Expected Standard'
            else 'Below Expected Standard'
        end as sats_standard,
        effective_at as effective_from,
        effective_to,
        effective_to is null as is_current,
        sitting_closed_at,
        effective_date
    from scored
)

select
    h.*,
    h.cumulative_sats_score - lag(h.cumulative_sats_score) over (
        partition by h.pupil_id, h.subject_id
        order by h.sitting_sequence_number asc
    ) as sats_score_delta_vs_prior
from scored_history as h
