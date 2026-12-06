-- Asserts point-in-time interval and primary-key integrity:
-- 1. effective_to is never earlier than or equal to effective_from (strictly non-overlapping)
-- 2. Every (pupil_id, subject_id) in fct_pupil_subject_sats_history has exactly one is_current = true row
-- 3. Strict composite PK uniqueness on mart_pupil_subject_sats_current (pupil_id, subject_id)

with bad_intervals as (
    select 'bad_interval' as check_name, session_id as key_id
    from {{ ref('fct_pupil_subject_sats_history') }}
    where effective_to is not null
      and effective_to <= effective_from
),

bad_current_counts as (
    select 'bad_current_flag_count' as check_name, concat(pupil_id, ':', subject_id) as key_id
    from {{ ref('fct_pupil_subject_sats_history') }}
    group by 1, 2
    having countif(is_current) != 1
),

dup_mart_pk as (
    select 'dup_mart_pk' as check_name, concat(pupil_id, ':', subject_id) as key_id
    from {{ ref('mart_pupil_subject_sats_current') }}
    group by 1, 2
    having count(*) > 1
)

select * from bad_intervals
union all
select * from bad_current_counts
union all
select * from dup_mart_pk
