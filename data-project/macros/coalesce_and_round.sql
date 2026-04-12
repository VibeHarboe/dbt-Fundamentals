-- macros/coalesce_and_round.sql
-- Reusable macro: handles NULL values and rounds to N decimal places.
-- Prevents NULL propagation in numeric aggregations across all models.
--
-- Arguments:
--   column_name    (required) — the column or expression to apply to
--   decimal_places (optional) — number of decimal places, default 2
--
-- Usage:
--   {{ coalesce_and_round('total_amount') }}          → ROUND(COALESCE(total_amount, 0), 2)
--   {{ coalesce_and_round('gross_margin', 4) }}        → ROUND(COALESCE(gross_margin, 0), 4)
--   {{ coalesce_and_round('SUM(revenue)', 2) }}        → ROUND(COALESCE(SUM(revenue), 0), 2)

{% macro coalesce_and_round(column_name, decimal_places=2) %}
  ROUND(COALESCE({{ column_name }}, 0), {{ decimal_places }})
{% endmacro %}
