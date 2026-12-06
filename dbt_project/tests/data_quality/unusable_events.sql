-- Warns about raw events dropped in stg_booking_events because they have no
-- booking_id or no parseable occurred_at.
{{ config(severity = 'warn') }}

select *
from {{ source('raw', 'booking_events') }}
where
    nullif(trim(booking_id), '') is null
    or try_cast(nullif(trim(occurred_at), '') as timestamptz) is null
