{% set configs = [
    {
        "table":"AIRBNB.GOLD.OBT",
        "COLUMNS":"GOLD_OBT.BOOKING_ID, GOLD_OBT.LISTING_ID, GOLD_OBT.HOST_ID, GOLD_OBT.ACCOMMODATES, GOLD_OBT.BEDROOMS, GOLD_OBT.BATHROOMS, GOLD_OBT.PRICE_PER_NIGHT, GOLD_OBT.RESPONSE_RATE",
        "ALIAS": "GOLD_OBT"
    },
    {
        "table":"AIRBNB.GOLD.DIM_LISTINGS",
        "COLUMNS":"",
        "ALIAS": "DIM_LISTINGS",
        "join_condition":"GOLD_OBT.LISTING_ID = DIM_LISTINGS.LISTING_ID"
    },
    {
        "table":"AIRBNB.GOLD.DIM_HOSTS",
        "COLUMNS":"",
        "ALIAS": "DIM_HOSTS",
        "join_condition":"GOLD_OBT.HOST_ID = DIM_HOSTS.HOST_ID"
    },
    {
        "table":"AIRBNB.GOLD.DIM_BOOKINGS",
        "COLUMNS":"",
        "ALIAS": "DIM_BOOKINGS",
        "join_condition":"GOLD_OBT.BOOKING_ID = DIM_BOOKINGS.BOOKING_ID"
    }
] %}

select
    {{ configs[0]['COLUMNS'] }}
from
    {% for tbl in configs %}
        {% if loop.first %}
            {{ tbl['table'] }} as {{ tbl['ALIAS'] }}
        {% else %}
            left join {{ tbl['table'] }} as {{ tbl['ALIAS'] }}
                on {{ tbl['join_condition'] }}
        {% endif %}
    {% endfor %}