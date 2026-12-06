-- 1:1 question-to-subject curriculum hierarchy enriched with declarative SATs config.
-- A subject missing from seeds/subject_sats_config.csv is not scored until it is added
-- (the relationships test on subject_name warns about it).
select
    h.question_id,
    h.atom_id,
    h.subtopic_id,
    h.topic_id,
    h.subject_id,
    h.subject_name,
    coalesce(sc.is_scorable_academic_subject, false) as is_scorable_academic_subject,
    coalesce(sc.is_national_sats_subject, false) as is_national_sats_subject,
    coalesce(sc.benchmark_curve, 'none') as benchmark_curve
from {{ source('de_raw', 'course_hierarchy') }} as h
left join {{ ref('subject_sats_config') }} as sc
    on h.subject_name = sc.subject_name
where h.question_id is not null
