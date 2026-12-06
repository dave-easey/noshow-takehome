with

booking_events as (
    select * from {{ ref('int_booking_events_deduplicated') }}
),

appointment_changes as (
    select
        booking_id,
        clinic_id,
        appointment_start,
        occurred_at,
        ingested_at,
        event_id
    from booking_events
    where
        event_type in ('booked', 'rescheduled')
        and appointment_start is not null
),

final as (
    select
        booking_id,
        clinic_id,
        appointment_start
    from appointment_changes
    qualify row_number() over (
        partition by booking_id
        order by occurred_at desc, ingested_at desc, event_id desc
    ) = 1
)

select * from final
