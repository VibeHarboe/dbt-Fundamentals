-- models/marts/customers.sql
-- Data mart: one row per customer with aggregated lifetime order metrics.
-- Materialized as a table for fast BI queries.
-- Uses the coalesce_and_round macro for safe numeric handling.

{{ config(materialized='table') }}

SELECT
  user_id,

  -- Demographic
  MAX(gender)                                       AS gender,

  -- Order volume
  COUNT(DISTINCT order_id)                          AS total_orders,
  SUM(num_of_items)                                 AS total_items,

  -- Spend — null-safe, rounded to 2 decimal places via macro
  {{ coalesce_and_round('SUM(total_amount)', 2) }}  AS total_spend,

  -- Order timeline
  MIN(created_at)                                   AS first_order_date,
  MAX(created_at)                                   AS last_order_date

FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
