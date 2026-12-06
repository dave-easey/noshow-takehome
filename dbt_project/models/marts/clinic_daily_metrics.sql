with

bookings as (
    select * from {{ ref('int_bookings') }}
),

daily_counts as (
    select
        clinic_id,
        appointment_date,
        count(*) as total_bookings,
        count(*) filter (where outcome = 'cancelled') as cancelled,
        count(*) filter (where outcome = 'arrived') as attended,
        count(*) filter (where outcome = 'no_show') as no_shows,
        avg(lead_time_days) as avg_lead_time_days
    from bookings
    group by clinic_id, appointment_date
),

final as (
    select
        clinic_id,
        appointment_date,
        cast(total_bookings as integer) as total_bookings,
        cast(cancelled as integer) as cancelled,
        cast(attended as integer) as attended,
        cast(no_shows as integer) as no_shows,
        -- nullif turns 0 / 0 into a blank rather than an error.
        round(no_shows / nullif(attended + no_shows, 0), 4) as no_show_rate,
        round(avg_lead_time_days, 2) as avg_lead_time_days
    from daily_counts
)

select * from final
