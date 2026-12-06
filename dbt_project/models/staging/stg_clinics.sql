with

source as (
    select * from {{ source('raw', 'clinics') }}
),

final as (
    select
        nullif(trim(clinic_id), '') as clinic_id,
        nullif(trim(clinic_name), '') as clinic_name,
        nullif(trim(city), '') as city,
        nullif(trim(state), '') as state,
        nullif(trim(timezone), '') as timezone
    from source
)

select * from final
