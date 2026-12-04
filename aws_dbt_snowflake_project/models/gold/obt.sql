{% set configs = [
    {
        "table":"AIRBNB.SILVER.SILVER_BOOKINGS",
        "COLUMNS":"SILVER_bookings.*",
        "ALIAS": "SILVER_bookings"
    },
    {
        "table":"AIRBNB.SILVER.SILVER_LISTINGS",
        "COLUMNS":"SILVER_LISTINGS.HOST_ID, SILVER_LISTINGS.PROPERTY_TYPE, SILVER_LISTINGS.ROOM_TYPE, SILVER_LISTINGS.CITY, SILVER_LISTINGS.COUNTRY, SILVER_LISTINGS.accommodates, SILVER_LISTINGS.BEDROOMS, SILVER_LISTINGS.BATHROOMS, SILVER_LISTINGS.PRICE_PER_NIGHT, SILVER_LISTINGS.PRICE_PER_NIGHT_TAG, SILVER_LISTINGS.LISTING_CREATED_AT",
        "ALIAS": "SILVER_LISTINGS",
        "join_condition":"SILVER_bookings.LISTING_ID = SILVER_LISTINGS.LISTING_ID"

    },
    {
        "table":"AIRBNB.SILVER.SILVER_HOSTS",
        "COLUMNS":"SILVER_HOSTS.HOST_NAME, SILVER_HOSTS.HOST_SINCE, SILVER_HOSTS.IS_SUPERHOST, SILVER_HOSTS.RESPONSE_RATE, SILVER_HOSTS.RESPONSE_RATE_QUALITY, SILVER_HOSTS.CREATED_AT AS HOST_CREATED_AT",
        "ALIAS": "SILVER_HOSTS",
        "join_condition":"SILVER_LISTINGS.HOST_ID = SILVER_HOSTS.HOST_ID "

    }
]%}


select
    {% for config in configs %}
    {# below line just that after last column we should not have comma thats it no worries #}
        {{ config['COLUMNS'] }}{% if not loop.last%},{% endif %}
    {% endfor %}
from
    {% for config in configs %}
        {% if loop.first %}
            {{ config['table'] }} as {{ config['ALIAS'] }}
        {% else %}
            left join {{ config['table'] }} as {{ config['ALIAS'] }}
                on {{ config['join_condition'] }}
        {% endif %}
    {% endfor %}