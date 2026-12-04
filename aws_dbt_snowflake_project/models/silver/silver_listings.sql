 {# This is an upsert table #}
 {# transformation using macros #}
{{ 
    config(
        materialized = 'incremental',
        unique_key = 'listing_id',
        on_schema_change = 'append_new_columns'
    ) 
}}

select 
    listing_id,
    host_id,
    property_type,
    room_type,
    city,
    country,
    accommodates,
    bedrooms,
    bathrooms,
    price_per_night,
    {{ tag('cast (price_per_night as INT)') }} AS price_per_night_tag,
    created_at AS LISTING_CREATED_AT

from {{ref("bronze_listings")}}