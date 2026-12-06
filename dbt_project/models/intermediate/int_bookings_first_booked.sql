with

booking_events as (
    select * from {{ ref('int_booking_events_deduplicated') }}
),

event_times as (
    select
        booking_id,
        min(occurred_at) filter (where event_type = 'booked') as booked_at,
        min(occurred_at) as earliest_event_at
    from booking_events
    group by booking_id
),

final as (
    select
        booking_id,
        -- Without a booked event, the booking existed by its earliest event.
        coalesce(booked_at, earliest_event_at) as first_booked_at,
        booked_at is null as is_estimated
    from event_times
)

select * from final
