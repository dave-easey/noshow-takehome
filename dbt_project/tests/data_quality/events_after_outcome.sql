-- Warns about events that happened after the booking's outcome (e.g. a
-- reschedule after a cancellation), which the lifecycle says shouldn't happen.
{{ config(severity = 'warn') }}

with

booking_events as (
    select * from {{ ref('int_booking_events_deduplicated') }}
),

first_outcomes as (
    select
        booking_id,
        min(occurred_at) as first_outcome_at
    from booking_events
    where event_type in ('cancelled', 'arrived', 'no_show')
    group by booking_id
)

select
    booking_events.booking_id,
    booking_events.event_type,
    booking_events.occurred_at
from booking_events
inner join first_outcomes
    on booking_events.booking_id = first_outcomes.booking_id
where booking_events.occurred_at > first_outcomes.first_outcome_at
