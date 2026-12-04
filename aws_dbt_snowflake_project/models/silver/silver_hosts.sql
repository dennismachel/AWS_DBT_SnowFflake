{# This is an upsert table #}
 {# Transformation using pure sql #}
{{ 
    config(
        materialized = 'incremental',
        unique_key = 'host_id'
    ) 
}}

select 
    host_id AS HOST_ID,
    Replace(host_name,' ','_') as HOST_NAME,
    host_since as HOST_SINCE,
    is_superhost AS IS_SUPERHOST,
    response_rate AS RESPONSE_RATE,
    CASE 
        WHEN RESPONSE_RATE > 95 THEN 'VERY GOOD'
        WHEN RESPONSE_RATE > 80 THEN 'GOOD'
        WHEN RESPONSE_RATE > 60 THEN 'FAIR'
        ELSE 'POOR'
        END AS RESPONSE_RATE_QUALITY,
    CREATED_AT

from 
    {{ref("bronze_hosts")}}