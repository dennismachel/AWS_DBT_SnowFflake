{{ config(materialized='ephemeral', schema='ephemeral') }}

with listings as (
    SELECT
    listing_id,
    property_type,
    city,
    country,
    price_per_night_tag,
    LISTING_CREATED_AT
    FROM {{ ref('obt') }}
)
SELECT * FROM listings