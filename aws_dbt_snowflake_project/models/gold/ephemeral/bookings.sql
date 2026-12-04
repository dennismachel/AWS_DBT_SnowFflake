{{ config(materialized='ephemeral', schema='ephemeral') }}

with bookings as (
    SELECT
    booking_id,
    booking_date,
    booking_status,
    CREATED_AT
    FROM {{ ref('obt') }}
)
SELECT * FROM bookings