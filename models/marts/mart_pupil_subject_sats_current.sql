{{
  config(
    materialized='table',
    alias=wap_alias('mart_pupil_subject_sats_current'),
    cluster_by=['subject_id', 'pupil_id']
  )
}}

-- Grain: (pupil_id, subject_id)
-- Full scaffold of every active pupil x every scorable academic subject.
-- Flat, strongly typed schema designed for direct migration / UPSERT into Quest's
-- production OLTP application database:
--   PRIMARY KEY (pupil_id, subject_id)
--   INDEX idx_subject_sats (subject_id, current_sats_score)

with active_pupils as (
    select pupil_id
    from {{ ref('stg_pupils') }}
),

scorable_subjects as (
    select distinct
        subject_id,
        subject_name,
        is_national_sats_subject,
        benchmark_curve
    from {{ ref('stg_course_hierarchy') }}
    where is_scorable_academic_subject
),

pupil_subject_spine as (
    select
        p.pupil_id,
        s.subject_id,
        s.subject_name,
        s.is_national_sats_subject,
        s.benchmark_curve
    from active_pupils as p
    cross join scorable_subjects as s
),

first_assessed as (
    select
        pupil_id,
        subject_id,
        min(effective_from) as first_assessed_at
    from {{ ref('fct_pupil_subject_sats_history') }}
    group by pupil_id, subject_id
),

current_state as (
    select *
    from {{ ref('fct_pupil_subject_sats_history') }}
    where is_current
)

select
    sp.pupil_id,
    sp.subject_id,
    sp.subject_name,
    sp.is_national_sats_subject,
    sp.benchmark_curve,
    cs.session_id is not null as has_assessment_data,
    cs.cumulative_sats_score as current_sats_score,
    cs.sitting_sats_score as latest_sitting_sats_score,
    cs.sats_score_delta_vs_prior,
    coalesce(cs.sats_standard, 'No Data') as sats_standard,
    cs.cumulative_pct_score,
    coalesce(cs.sitting_sequence_number, 0) as completed_sittings_count,
    coalesce(cs.cumulative_questions_denominator, 0) as total_questions_assessed,
    cs.year_group_at_sitting as latest_year_group_at_sitting,
    cs.session_id as latest_session_id,
    fa.first_assessed_at,
    cs.effective_from as last_assessed_at,
    cs.is_below_sats_minimum_threshold,
    cs.conversion_exam_year,
    cs.is_provisional_score
from pupil_subject_spine as sp
left join current_state as cs
    on sp.pupil_id = cs.pupil_id
   and sp.subject_id = cs.subject_id
left join first_assessed as fa
    on sp.pupil_id = fa.pupil_id
   and sp.subject_id = fa.subject_id
