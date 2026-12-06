with

booking_events as (
    select * from {{ ref('int_booking_events_deduplicated') }}
),

final as (
    select
        booking_id,
        min(occurred_at) as first_booked_at
    from booking_events
    where event_type = 'booked'
    group by booking_id
)

select * from final
