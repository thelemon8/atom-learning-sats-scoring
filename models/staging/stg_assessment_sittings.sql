-- Cleaned assessment sitting metadata.
select
    session_id,
    pupil_id,
    assessment_id,
    lower(trim(session_type)) as session_type,
    lower(trim(style)) as style,
    year_group_at_sitting,
    total_questions,
    coalesce(is_complete, false) as is_complete,
    coalesce(is_deleted, false) as is_deleted,
    started_at,
    finished_at
from {{ source('de_raw', 'assessment_sittings') }}
where session_id is not null
