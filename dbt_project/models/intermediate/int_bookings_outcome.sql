with

booking_events as (
    select * from {{ ref('int_booking_events_deduplicated') }}
),

outcome_events as (
    select
        booking_id,
        event_type as outcome,
        occurred_at,
        ingested_at,
        event_id
    from booking_events
    where event_type in ('cancelled', 'arrived', 'no_show')
),

final as (
    select
        booking_id,
        outcome
    from outcome_events
    qualify row_number() over (
        partition by booking_id
        order by occurred_at desc, ingested_at desc, event_id desc
    ) = 1
)

select * from final
