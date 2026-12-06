-- Warns about events the feed delivered more than once. They are removed in
-- int_booking_events_deduplicated; this test just reports how many.
{{ config(severity = 'warn') }}

select
    booking_id,
    event_type,
    occurred_at,
    count(*) as copies
from {{ ref('stg_booking_events') }}
group by booking_id, event_type, occurred_at, appointment_start
having count(*) > 1
