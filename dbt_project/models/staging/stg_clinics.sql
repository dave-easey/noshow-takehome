with

source as (
    select * from {{ source('raw', 'clinics') }}
),

trimmed as (
    select
        nullif(trim(clinic_id), '') as clinic_id,
        nullif(trim(clinic_name), '') as clinic_name,
        nullif(trim(city), '') as city,
        nullif(trim(state), '') as state,
        nullif(trim(timezone), '') as timezone
    from source
),

valid_timezones as (
    select name from pg_timezone_names()
),

-- An invalid timezone would fail the build at AT TIME ZONE, so null it out.
with_valid_timezone as (
    select
        trimmed.clinic_id,
        trimmed.clinic_name,
        trimmed.city,
        trimmed.state,
        valid_timezones.name as timezone
    from trimmed
    left join valid_timezones
        on trimmed.timezone = valid_timezones.name
),

final as (
    select * from with_valid_timezone
    -- If a clinic is listed twice, keep one row, preferring a usable timezone.
    qualify row_number() over (
        partition by clinic_id
        order by timezone is null, clinic_name, timezone
    ) = 1
)

select * from final
