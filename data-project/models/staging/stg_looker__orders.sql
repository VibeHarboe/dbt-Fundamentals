-- models/staging/stg_looker__orders.sql
-- Staging model for raw orders data.
-- Source: looker_ecommerce.orders (dynamic source — 125k+ rows)
-- Cleans and standardises field names and data types for downstream use.
-- One row per order.

SELECT
  id                    AS order_id,
  user_id,
  status,
  created_at::timestamp AS created_at,
  num_of_items,
  gender
FROM {{ source('looker_ecommerce', 'orders') }}
