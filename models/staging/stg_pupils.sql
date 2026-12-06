-- Active (non-deleted) pupils.
select
    pupil_id,
    coalesce(is_deleted, false) as is_deleted
from {{ source('de_raw', 'pupils') }}
where pupil_id is not null
  and not coalesce(is_deleted, false)
