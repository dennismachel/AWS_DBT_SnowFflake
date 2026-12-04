{{ config(materialized='ephemeral', schema='ephemeral') }}

with hosts as (
    SELECT
    host_id,
    host_name,
    host_since,
    is_superhost,
    response_rate_quality,
    HOST_CREATED_AT
    FROM {{ ref('obt') }}
)
SELECT * FROM hosts