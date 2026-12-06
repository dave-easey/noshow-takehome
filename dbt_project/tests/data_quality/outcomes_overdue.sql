-- Warns about bookings with no outcome whose appointment is well in the past.
-- Those outcomes were most likely lost by the feed. Bookings whose appointment
-- hasn't happened yet (or only just has) are expected to have no outcome, so
-- aren't flagged.
--
-- "Now" is the extract time (the latest ingested_at), not the machine's clock,
-- so the result is the same whenever the build runs. In the sample, outcomes
-- are recorded within 3 hours of the appointment, so 24 hours is a generous
-- grace period. Override it with --vars '{outcome_grace_hours: N}'.
{{ config(severity = 'warn') }}

with

extract as (
    select max(ingested_at) as extracted_at
    from {{ ref('int_booking_events_deduplicated') }}
)

select
    bookings.booking_id,
    bookings.clinic_id,
    bookings.appointment_start,
    extract.extracted_at
from {{ ref('int_bookings') }} as bookings
cross join extract
where
    bookings.outcome is null
    and bookings.appointment_start
        < extract.extracted_at - to_hours({{ var('outcome_grace_hours', 24) }})
