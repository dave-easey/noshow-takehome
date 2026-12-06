-- Warns about bookings whose events name more than one clinic.
-- int_bookings_current_appointment uses the clinic on the latest appointment change.
{{ config(severity = 'warn') }}

select
    booking_id,
    string_agg(distinct clinic_id, ', ') as clinic_ids
from {{ ref('int_booking_events_deduplicated') }}
group by booking_id
having count(distinct clinic_id) > 1
