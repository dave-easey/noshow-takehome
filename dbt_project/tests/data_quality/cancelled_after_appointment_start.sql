-- Warns about cancellations recorded after the appointment was due to start.
-- They are still counted as cancelled (the literal reading), but they could be
-- disguised no-shows, so the count is worth watching.
{{ config(severity = 'warn') }}

select
    current_appointments.booking_id,
    current_appointments.appointment_start,
    booking_events.occurred_at as cancelled_at
from {{ ref('int_bookings_current_appointment') }} as current_appointments
inner join {{ ref('int_booking_events_deduplicated') }} as booking_events
    on current_appointments.booking_id = booking_events.booking_id
where
    booking_events.event_type = 'cancelled'
    and booking_events.occurred_at > current_appointments.appointment_start
