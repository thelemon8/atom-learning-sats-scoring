-- Grain: (session_id)
-- Two-sided data-quality quarantine / audit table capturing EVERY session from either
-- responses or assessment_sittings that is excluded from SATs scoring, with explicit
-- reason codes so nothing is silently dropped.

with response_sessions as (
    select
        session_id,
        pupil_id,
        subject_name,
        is_scorable_academic_subject,
        count(*) as distinct_questions,
        sum(response_part_count) as raw_responses,
        min(answered_at) as first_answered_at,
        max(answered_at) as last_answered_at
    from {{ ref('int_question_scores') }}
    group by
        session_id,
        pupil_id,
        subject_name,
        is_scorable_academic_subject
),

classified as (
    select
        coalesce(q.session_id, s.session_id) as session_id,
        coalesce(q.pupil_id, s.pupil_id) as pupil_id,
        q.subject_name,
        s.session_type,
        s.style,
        s.year_group_at_sitting,
        s.is_complete,
        s.is_deleted as sitting_is_deleted,
        p.pupil_id is null as pupil_missing_or_deleted,
        coalesce(q.distinct_questions, 0) as distinct_questions,
        coalesce(q.raw_responses, 0) as raw_responses,
        s.started_at,
        s.finished_at,
        q.first_answered_at,
        q.last_answered_at,
        case
            when p.pupil_id is null then 'pupil_missing_or_deleted'
            when s.session_id is null then 'missing_sitting_metadata'
            when s.is_deleted then 'deleted_sitting'
            when not s.is_complete then 'incomplete_sitting'
            when q.session_id is null then 'completed_sitting_missing_responses'
            when s.style = 'survey' or q.subject_name = 'Wellbeing' then 'non_academic_survey'
            -- Screeners, plus any subject not yet in seeds/subject_sats_config.csv
            when not q.is_scorable_academic_subject then 'non_scorable_subject'
            else null
        end as quarantine_reason
    from response_sessions as q
    full outer join {{ ref('stg_assessment_sittings') }} as s
        on q.session_id = s.session_id
    left join {{ ref('stg_pupils') }} as p
        on coalesce(q.pupil_id, s.pupil_id) = p.pupil_id
)

select *
from classified
where quarantine_reason is not null
