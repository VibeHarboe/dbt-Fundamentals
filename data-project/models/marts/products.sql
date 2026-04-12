-- models/marts/products.sql
-- Data mart: one row per customer with order counts pivoted by status.
-- Uses a Jinja loop to generate one COUNT column per order status
-- — avoids repeating the same CASE WHEN block manually for each status.

{{ config(materialized='table') }}

{# Define the list of order statuses to pivot — add or remove values here #}
{% set order_statuses = ['Shipped', 'Complete', 'Processing', 'Cancelled', 'Returned'] %}

SELECT
  user_id,

  {% for order_status in order_statuses %}
    COUNT(DISTINCT CASE
      WHEN status = '{{ order_status }}'
      THEN order_id
    END) AS num_orders_{{ order_status | lower }}
    {%- if not loop.last %},{% endif %}
  {% endfor %}

FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
