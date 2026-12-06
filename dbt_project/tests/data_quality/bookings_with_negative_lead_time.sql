-- Warns about bookings whose appointment is before they were made. Their lead
-- time is clipped to 0 in int_bookings.
{{ config(severity = 'warn') }}

select
    current_appointments.booking_id,
    first_booked.first_booked_at,
    current_appointments.appointment_start
from {{ ref('int_bookings_current_appointment') }} as current_appointments
inner join {{ ref('int_bookings_first_booked') }} as first_booked
    on current_appointments.booking_id = first_booked.booking_id
where current_appointments.appointment_start < first_booked.first_booked_at
