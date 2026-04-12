-- tests/test_order_total_vs_items.sql
-- Singular test: fails if any order has items but a zero or null total amount.
-- This would indicate a data quality issue in the upstream orders pipeline.
--
-- Returns rows when the test FAILS — zero rows returned = test passes.
-- Run with: dbt test --select stg_looker__orders

SELECT *
FROM {{ ref('stg_looker__orders') }}
WHERE num_of_items > 0
  AND (total_amount IS NULL OR total_amount = 0)
