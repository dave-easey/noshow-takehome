with

current_appointments as (
    select * from {{ ref('int_bookings_current_appointment') }}
),

clinics as (
    select * from {{ ref('stg_clinics') }}
),

first_booked as (
    select * from {{ ref('int_bookings_first_booked') }}
),

outcomes as (
    select * from {{ ref('int_bookings_outcome') }}
),

joined as (
    select
        current_appointments.booking_id,
        current_appointments.clinic_id,
        current_appointments.appointment_start,
        clinics.timezone,
        first_booked.first_booked_at,
        outcomes.outcome
    from current_appointments
    -- Inner join: bookings at unknown clinics, or clinics without a valid
    -- timezone, can't be given a local date, so are excluded.
    inner join clinics
        on current_appointments.clinic_id = clinics.clinic_id
        and clinics.timezone is not null
    left join first_booked
        on current_appointments.booking_id = first_booked.booking_id
    left join outcomes
        on current_appointments.booking_id = outcomes.booking_id
),

with_lead_time as (
    select
        *,
        date_diff('second', first_booked_at, appointment_start) / 86400.0
            as unclipped_lead_time_days
    from joined
),

final as (
    select
        booking_id,
        clinic_id,
        appointment_start,
        -- AT TIME ZONE gives the wall-clock time in the clinic's timezone,
        -- including daylight saving.
        cast(appointment_start at time zone timezone as date) as appointment_date,
        -- Not greatest(): DuckDB's greatest() ignores nulls, which would turn
        -- a missing lead time into 0.
        case
            when unclipped_lead_time_days < 0 then 0
            else unclipped_lead_time_days
        end as lead_time_days,
        outcome
    from with_lead_time
)

select * from final
