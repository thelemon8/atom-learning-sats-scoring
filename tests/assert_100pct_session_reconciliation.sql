-- Two-sided reconciliation test:
-- 100% of distinct sessions across BOTH responses and assessment_sittings must appear
-- in EITHER int_sitting_scores OR dq_quarantined_sessions (never lost or double-counted).

with all_raw_sessions as (
    select session_id from {{ ref('stg_responses') }}
    union distinct
    select session_id from {{ ref('stg_assessment_sittings') }}
),

accounted_sessions as (
    select session_id, 'scored' as bucket from {{ ref('int_sitting_scores') }}
    union all
    select session_id, 'quarantined' as bucket from {{ ref('dq_quarantined_sessions') }}
),

reconciled as (
    select
        coalesce(r.session_id, a.session_id) as session_id,
        count(a.bucket) as bucket_count
    from all_raw_sessions as r
    full outer join accounted_sessions as a
        on r.session_id = a.session_id
    group by 1
)

select *
from reconciled
where bucket_count != 1
