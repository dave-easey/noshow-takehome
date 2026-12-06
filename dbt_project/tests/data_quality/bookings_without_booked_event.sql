-- Warns about bookings with no booked event. They are still counted, and their
-- lead time is measured from their earliest event instead (a lower bound).
{{ config(severity = 'warn') }}

select booking_id
from {{ ref('int_bookings_first_booked') }}
where is_estimated
