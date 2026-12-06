with

booking_events as (
    select * from {{ ref('stg_booking_events') }}
),

final as (
    select
        event_id,
        booking_id,
        clinic_id,
        event_type,
        occurred_at,
        ingested_at,
        appointment_start
    from booking_events
    -- A resend repeats everything except event_id and ingested_at.
    qualify row_number() over (
        partition by booking_id, event_type, occurred_at, appointment_start
        order by ingested_at, event_id
    ) = 1
)

select * from final
