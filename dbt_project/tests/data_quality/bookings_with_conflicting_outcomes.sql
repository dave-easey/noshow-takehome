-- Warns about bookings with more than one kind of outcome (e.g. arrived and
-- cancelled). int_bookings_outcome keeps the latest.
{{ config(severity = 'warn') }}

select
    booking_id,
    string_agg(distinct event_type, ', ') as outcomes
from {{ ref('int_booking_events_deduplicated') }}
where event_type in ('cancelled', 'arrived', 'no_show')
group by booking_id
having count(distinct event_type) > 1
