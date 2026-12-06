-- Warns about bookings with no booked event. They are still counted, using a
-- reschedule's appointment time, but have no lead time.
{{ config(severity = 'warn') }}

select distinct booking_id
from {{ ref('int_booking_events_deduplicated') }}
where booking_id not in (
    select booking_id from {{ ref('int_bookings_first_booked') }}
)
