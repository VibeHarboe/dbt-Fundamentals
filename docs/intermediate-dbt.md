# Intermediate dbt

**Course:** Intermediate dbt — DataCamp  
**Track:** dbt Fundamentals Skill Track  
**Part:** 2 of 3

---

## Overview

This document covers the intermediate-level concepts from the second course in the dbt Fundamentals track. It builds directly on the foundation from Introduction to dbt and goes deeper into Jinja templating, advanced macros, incremental models, snapshots, data marts, and production-grade testing patterns.

> The shift from introduction to intermediate is a shift from *building models* to *engineering pipelines* — writing reusable, dynamic, production-ready SQL with confidence.

---

## 1 · Advanced Jinja Templating

dbt uses three languages simultaneously: **SQL** for transformations, **YAML** for documentation and tests, and **Jinja** for dynamic logic. Intermediate dbt is where Jinja becomes central.

### Jinja syntax types

| Syntax | Type | Purpose |
|---|---|---|
| `{{ ... }}` | Expression | Output a value — `ref()`, `source()`, `config()`, macro calls |
| `{% ... %}` | Statement | Control flow — loops, conditionals, set statements |
| `{# ... #}` | Comment | Documentation — not rendered in compiled SQL |

### Set statements — assign variables

```sql
-- Assign a variable at the top of a model and reuse it

{% set country = 'Australia' %}

SELECT *
FROM {{ ref('stg_looker__orders') }}
WHERE country = '{{ country }}'
```

Use case: parameterise a model for a specific market, date range, or filter condition — without hardcoding values in multiple places.

### Loops — generate repeated SQL dynamically

```sql
-- Generate one COUNT column per order status — without writing each line manually

{% set order_statuses = ['Shipped', 'Complete', 'Processing', 'Cancelled'] %}

SELECT
  user_id,
  {% for order_status in order_statuses %}
    COUNT(DISTINCT CASE WHEN status = '{{ order_status }}'
      THEN order_id END) AS num_orders_{{ order_status }}
    {%- if not loop.last %},{% endif %}
  {% endfor %}
FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
```

> `loop.last` is a Jinja built-in that returns `True` on the final iteration — use it to avoid trailing commas.

### Conditionals — if/else logic

```sql
-- Apply different logic depending on a condition

{% if target.name == 'prod' %}
  SELECT * FROM {{ ref('stg_looker__orders') }} WHERE created_at >= '2024-01-01'
{% else %}
  SELECT * FROM {{ ref('stg_looker__orders') }} LIMIT 1000
{% endif %}
```

Use case: run a lightweight query in dev, full query in prod — same model file, no duplication.

### Whitespace management

Jinja adds whitespace around statements by default. Use `-` to strip it:

```sql
{%- set sources = ['Adwords', 'Email', 'Organic'] -%}

SELECT *
FROM {{ ref('stg_looker__orders') }}
WHERE source IN (
  {%- for s in sources %}
    '{{ s }}'{% if not loop.last %},{% endif %}
  {%- endfor %}
)
```

| Syntax | Effect |
|---|---|
| `{%- ... %}` | Strip whitespace *before* the tag |
| `{% ... -%}` | Strip whitespace *after* the tag |
| `{%- ... -%}` | Strip whitespace on *both* sides |

---

## 2 · Macros — Reusable SQL Functions

Macros live in `macros/` and work like functions — they accept arguments and return SQL. They are the dbt equivalent of DRY (Don't Repeat Yourself) in software engineering.

### Define a macro

```sql
-- macros/coalesce_and_round.sql
-- Handles nulls and rounds a numeric column to N decimal places

{% macro coalesce_and_round(column_name, decimal_places=2) %}
  ROUND(COALESCE({{ column_name }}, 0), {{ decimal_places }})
{% endmacro %}
```

### Use a macro in a model

```sql
-- models/marts/customers.sql

SELECT
  user_id,
  {{ coalesce_and_round('total_sales', 2) }}        AS total_sales,
  {{ coalesce_and_round('cost_of_goods_sold', 2) }} AS cost_of_goods_sold,
  {{ coalesce_and_round('gross_margin') }}           AS gross_margin  -- uses default (2)
FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
```

### Run a macro directly from CLI

```bash
dbt run-operation coalesce_and_round --args '{"column_name": "sales_amount", "decimal_places": 3}'
```

### Generic test macro

Generic tests are macros that accept a model and column as arguments — making them reusable across any model.

```sql
-- macros/check_positive.sql
-- Fails if any row has a negative value in the specified column

{% test check_positive(model, column_name) %}
SELECT *
FROM {{ model }}
WHERE {{ column_name }} < 0
{% endtest %}
```

Apply in YAML:

```yaml
- name: total_amount
  tests:
    - check_positive
```

> Unlike singular tests (one SQL file, one model), generic tests are defined once and applied anywhere via YAML.

---

## 3 · Incremental Models

Incremental models only process **new or changed rows** on each run — making them far more efficient than rebuilding entire tables every time.

### When to use incremental

- Large fact tables (orders, events, logs) that grow continuously
- Tables where a full rebuild is too slow or expensive
- Append-only data patterns

### Basic incremental model

```sql
-- models/marts/orders_incremental.sql

{{ config(materialized='incremental') }}

SELECT
  order_id,
  user_id,
  status,
  created_at
FROM {{ source('looker_ecommerce', 'orders') }}

{% if is_incremental() %}
  -- Only process rows newer than the latest row already in the table
  WHERE created_at > (SELECT MAX(created_at) FROM {{ this }})
{% endif %}
```

- `{{ this }}` — refers to the model's own table in the warehouse (the existing data)
- `is_incremental()` — returns `True` when the table already exists and is being updated (not on first run)

### Full refresh (rebuild from scratch)

```bash
dbt run --select orders_incremental --full-refresh
```

Use `--full-refresh` when schema changes require a full rebuild, or when you need to reprocess historical data.

### Incremental strategies

| Strategy | Behaviour | When to use |
|---|---|---|
| `append` | Only adds new rows — never updates | Append-only logs, events |
| `merge` | Upserts — inserts new, updates changed | Orders, mutable fact tables |
| `delete+insert` | Deletes matching rows, then reinserts | Correcting historical data |

```sql
{{ config(
    materialized = 'incremental',
    unique_key   = 'order_id',
    incremental_strategy = 'merge'
) }}
```

---

## 4 · Snapshots (SCD2)

Snapshots track **historical changes** in mutable source tables — implementing Slowly Changing Dimension Type 2 (SCD2). Every version of a row is preserved with valid-from and valid-to timestamps.

### When to use snapshots

- Source data that changes over time (order status, customer tier, product price)
- Audit trails — you need to know what the data *was*, not just what it *is*
- Dimension tables that are updated by upstream systems

### Create a snapshot

```bash
mkdir snapshots    # Create folder if it doesn't exist
touch snapshots/orders_snapshot.sql
```

```sql
-- snapshots/orders_snapshot.sql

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
```

### Register in `dbt_project.yml`

```yaml
snapshots:
  looker_ecommerce:
    +target_schema: snapshots
```

### Run snapshots

```bash
dbt snapshot                              # Run all snapshots
dbt snapshot -s orders_snapshot           # Run a specific snapshot
dbt build                                 # Run snapshots alongside models and tests
```

### Reference a snapshot in a model

```sql
-- Use a snapshot downstream just like any other model

SELECT *
FROM {{ ref('orders_snapshot') }}
WHERE dbt_valid_to IS NULL    -- Only current (latest) rows
```

### dbt-generated snapshot columns

| Column | Description |
|---|---|
| `dbt_scd_id` | Unique ID for each snapshot record |
| `dbt_updated_at` | When dbt processed this row |
| `dbt_valid_from` | When this version of the row became active |
| `dbt_valid_to` | When this version was superseded (`NULL` = current) |

### Snapshot strategies

| Strategy | How it detects changes | When to use |
|---|---|---|
| `timestamp` | Compares `updated_at` column | When source has a reliable updated timestamp |
| `check` | Compares specific columns for any change | When there is no timestamp column |

```sql
-- Check strategy: detect changes in specific columns
{{ config(
    strategy   = 'check',
    unique_key  = 'order_id',
    check_cols  = ['status', 'total_amount']
) }}
```

---

## 5 · Advanced Testing

### Singular tests — custom SQL in `tests/`

A singular test is a plain SQL file that returns rows when something is wrong. Zero rows = test passes.

```sql
-- tests/test_order_total_vs_items.sql
-- Fails if any order has items but a zero total amount

SELECT *
FROM {{ ref('stg_looker__orders') }}
WHERE num_of_items > 0
  AND total_amount = 0
```

```bash
dbt test --select stg_looker__orders    # Run tests for a specific model
dbt test --select source:looker_ecommerce  # Run tests for a source
```

### Source freshness tests

Define SLA thresholds in YAML — dbt alerts you when source data is stale.

```yaml
sources:
  - name: looker_ecommerce
    tables:
      - name: orders
        freshness:
          warn_after:  {count: 12, period: hour}
          error_after: {count: 24, period: hour}
        loaded_at_field: created_at
```

```bash
dbt source freshness    # Check whether source data meets freshness SLAs
```

### `relationships` test — referential integrity

```yaml
- name: stg_looker__orders
  columns:
    - name: user_id
      tests:
        - relationships:
            to: ref('stg_looker__customers')
            field: user_id
```

Fails if any `user_id` in orders does not exist in the customers table.

---

## 6 · Data Marts

Data marts are the final layer of the pipeline — aggregated, analytics-ready tables built on top of staging models. They answer specific business questions.

### Naming convention

| Layer | Prefix | Example |
|---|---|---|
| Staging | `stg_` | `stg_looker__orders.sql` |
| Intermediate | `int_` | `int_orders__totals.sql` |
| Mart (fact) | `fct_` | `fct_orders.sql` |
| Mart (dimension) | `dim_` | `dim_customers.sql` |

### Example: customer-level data mart

```sql
-- models/marts/customers.sql
-- One row per customer — aggregated order activity

SELECT
  user_id,
  MAX(gender)                                       AS gender,
  COUNT(DISTINCT order_id)                          AS total_orders,
  SUM(num_of_items)                                 AS total_items,
  {{ coalesce_and_round('SUM(total_amount)', 2) }}  AS total_spend,
  MIN(created_at)                                   AS first_order_date,
  MAX(created_at)                                   AS last_order_date
FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
```

### Example: using `ref()` in a JOIN

```sql
-- models/marts/orders_enriched.sql
-- Joins order data with customer dimension

SELECT
  o.order_id,
  o.total_amount,
  o.status,
  c.gender,
  c.total_orders AS customer_lifetime_orders
FROM {{ ref('stg_looker__orders') }} o
LEFT JOIN {{ ref('customers') }} c
  ON o.user_id = c.user_id
```

---

## 7 · `dbt compile` — Debugging Jinja

`dbt compile` translates all Jinja in your models into raw SQL without executing anything. It's essential for debugging dynamic models.

```bash
dbt compile                          # Compile all models
dbt compile -s customers             # Compile a specific model
```

Output is written to `target/compiled/<project>/models/`. Open the compiled file to verify that loops, macros, and conditionals resolved correctly.

---

## 8 · Production Workflow

### `dbt build` — the recommended production command

```bash
dbt build    # Runs seeds → snapshots → models → tests in correct dependency order
```

Stops immediately on any failure. Safer than running `dbt run` and `dbt test` separately.

### Useful flags

```bash
dbt build --select stg_looker__orders     # Build one model + its tests
dbt build --select staging.*              # Build all models in a folder
dbt build --exclude stg_looker__products  # Build everything except one model
dbt build --full-refresh                  # Force full rebuild of incremental models
dbt build --vars '{"start_date": "2024-01-01"}'  # Pass variables at runtime
```

### Environment-aware models using `target`

```sql
-- Run full data in prod, limited data in dev

{% if target.name == 'prod' %}
  SELECT * FROM {{ source('looker_ecommerce', 'orders') }}
{% else %}
  SELECT * FROM {{ source('looker_ecommerce', 'orders') }} LIMIT 500
{% endif %}
```

---

## 9 · Terminal & File Management

These CLI commands are used regularly alongside dbt for file and folder management:

| Command | Purpose | Example |
|---|---|---|
| `mkdir` | Create a new folder | `mkdir snapshots` |
| `touch` | Create an empty file | `touch snapshots/orders_snapshot.sql` |
| `mv` | Move or rename a file | `mv old_model.sql models/new_name.sql` |
| `cp` | Copy a file | `cp models/model.sql backup/model.sql` |
| `rm` | Delete a file (use with care) | `rm models/temp_model.sql` |
| `ls` | List folder contents | `ls models/staging/` |
| `cd` | Change directory | `cd my_dbt_project` |
| `pwd` | Show current directory | `pwd` |

---

## Key Takeaways

- **Jinja unlocks DRY SQL** — loops, conditionals, and macros eliminate repetition and make models maintainable
- **Incremental models are essential for scale** — only process what has changed, not the entire table
- **Snapshots make history queryable** — every version of a row is preserved and traceable
- **Data marts are the business layer** — they answer specific questions and are what analysts and BI tools consume
- **`dbt build` is the production standard** — it runs everything in the correct order and fails fast

---

*→ Back to [README](../README.md)*  
*→ Previous: [Introduction to dbt](introduction-to-dbt.md)*  
*→ Next: [E-Commerce Case Study](ecommerce-case-study.md)*
