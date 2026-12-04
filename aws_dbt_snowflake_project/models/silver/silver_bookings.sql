{{ config(materialized='incremental', unique_key='BOOKING_ID') }}

SELECT
    BOOKING_ID,
    LISTING_ID,
    BOOKING_DATE,
    CREATED_AT,
    BOOKING_STATUS,
    {{ multiply('NIGHTS_BOOKED', 'BOOKING_AMOUNT', 2) }} + CLEANING_FEE + SERVICE_FEE AS TOTAL_AMOUNT
FROM
    {{ ref('bronze_bookings') }}

