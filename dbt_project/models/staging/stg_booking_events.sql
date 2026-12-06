with

source as (
    select * from {{ source('raw', 'booking_events') }}
),

-- Sources arrive as text. Trim everything and treat blank values as missing.
trimmed as (
    select
        nullif(trim(event_id), '') as event_id,
        nullif(trim(booking_id), '') as booking_id,
        nullif(trim(clinic_id), '') as clinic_id,
        nullif(trim(patient_id), '') as patient_id,
        nullif(trim(event_type), '') as event_type,
        nullif(trim(occurred_at), '') as occurred_at,
        nullif(trim(ingested_at), '') as ingested_at,
        nullif(trim(appointment_start), '') as appointment_start
    from source
),

final as (
    select
        event_id,
        booking_id,
        clinic_id,
        patient_id,
        lower(event_type) as event_type,
        cast(occurred_at as timestamptz) as occurred_at,
        cast(ingested_at as timestamptz) as ingested_at,
        cast(appointment_start as timestamptz) as appointment_start
    from trimmed
)

select * from final
