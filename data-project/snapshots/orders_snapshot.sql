-- snapshots/orders_snapshot.sql
-- Tracks historical changes in order status over time (SCD2 pattern).
-- Every version of a row is preserved with valid_from / valid_to timestamps.
--
-- Strategy: timestamp — detects changes by comparing the created_at field.
-- unique_key: order_id — one snapshot chain per order.
--
-- dbt-generated columns added automatically:
--   dbt_scd_id      — unique ID per snapshot record
--   dbt_updated_at  — when dbt processed this row
--   dbt_valid_from  — when this version became active
--   dbt_valid_to    — when this version was superseded (NULL = current)

{% snapshot orders_snapshot %}
{{
  config(
    target_schema = 'snapshots',
    unique_key    = 'order_id',
    strategy      = 'timestamp',
    updated_at    = 'created_at'
  )
}}

SELECT *
FROM {{ source('looker_ecommerce', 'orders') }}

{% endsnapshot %}
