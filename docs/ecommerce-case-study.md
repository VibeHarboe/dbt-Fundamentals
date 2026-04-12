# Case Study: Building E-Commerce Data Models with dbt

**Course:** Case Study – Building E-Commerce Data Models with dbt — DataCamp  
**Track:** dbt Fundamentals Skill Track  
**Part:** 3 of 3

---

## Overview

This document walks through the full end-to-end e-commerce case study from the third course in the dbt Fundamentals track. It applies everything from the two preceding courses — project setup, models, seeds, sources, tests, documentation, snapshots, Jinja, and macros — in a single, realistic analytics engineering scenario.

> The case study ties together all dbt concepts into one cohesive project: `looker_ecommerce`. The goal is to build a production-grade analytics pipeline that transforms raw e-commerce data into clean, tested, documented, analytics-ready models.

---

## Project: `looker_ecommerce`

### Initialise the project

```bash
dbt init looker_ecommerce    # Create project scaffolding
cd looker_ecommerce          # Navigate into the project
dbt debug                    # Verify connections and setup
```

### Data sources

The case study uses two datasets:

| Dataset | Type | Description |
|---|---|---|
| `distribution_centers.csv` | **Seed** (static) | Reference table for warehouse locations — loaded via `dbt seed` |
| `orders` | **Source** (dynamic) | Live order transactions — 125,000+ rows, referenced via `{{ source() }}` |

The distinction is intentional: `distribution_centers` is a small, stable reference table managed in version control as a CSV. `orders` is a large, continuously updated source owned by an upstream system.

---

## Project Structure

```
looker_ecommerce/
├── dbt_project.yml
├── models/
│   ├── staging/
│   │   ├── stg_looker__distribution_centers.sql
│   │   ├── stg_looker__orders.sql
│   │   └── _looker__models.yml
│   └── marts/
│       ├── customers.sql
│       └── products.sql
├── seeds/
│   └── looker__distribution_centers.csv
├── snapshots/
│   └── orders_snapshot.sql
├── macros/
│   └── coalesce_and_round.sql
├── tests/
│   └── test_order_total_vs_items.sql
└── _looker__sources.yml
```

### Naming conventions

Filnavne følger konventionen `<source>__<model>.sql` for SQL-modeller og `_looker__sources.yml` / `_looker__models.yml` for YAML-dokumentationsfiler.

| File type | Convention | Example |
|---|---|---|
| Staging model | `stg_<source>__<table>.sql` | `stg_looker__orders.sql` |
| Seed file | `<source>__<table>.csv` | `looker__distribution_centers.csv` |
| Source YAML | `_<source>__sources.yml` | `_looker__sources.yml` |
| Model YAML | `_<source>__models.yml` | `_looker__models.yml` |

---

## Step 1 · Project Configuration

```yaml
# dbt_project.yml

name: 'looker_ecommerce'
version: '1.0'
config-version: 2

profile: 'default'

model-paths:    ["models"]
seed-paths:     ["seeds"]
snapshot-paths: ["snapshots"]
macro-paths:    ["macros"]
test-paths:     ["tests"]

target-path:    "target"
clean-targets:
  - "target"
  - "dbt_modules"

models:
  looker_ecommerce:
    staging:
      +materialized: view
    marts:
      +materialized: table

snapshots:
  looker_ecommerce:
    +target_schema: snapshots
```

---

## Step 2 · Seed Data

Load the static distribution centers reference table:

```bash
dbt seed    # Loads looker__distribution_centers.csv into the warehouse
```

```csv
# seeds/looker__distribution_centers.csv

id,name,latitude,longitude
1,North Warehouse,40.7128,-74.0060
2,Central Depot,34.0522,-118.2437
3,South Hub,41.8781,-87.6298
4,West Coast Hub,37.7749,-122.4194
5,East Fulfillment,42.3601,-71.0589
```

---

## Step 3 · Source Definition

```yaml
# _looker__sources.yml
# Declares external tables that dbt does not own

version: 2
sources:
  - name: looker_ecommerce
    tables:
      - name: orders
        description: "Raw orders table — primary transaction fact table"
        freshness:
          warn_after:  {count: 12, period: hour}
          error_after: {count: 24, period: hour}
        loaded_at_field: created_at
```

Check source freshness:

```bash
dbt source freshness    # Alerts if source data is stale beyond defined SLA
```

---

## Step 4 · Staging Models

Staging models clean and standardise raw data — one model per source table, minimal transformation.

### `stg_looker__distribution_centers.sql`

```sql
-- models/staging/stg_looker__distribution_centers.sql
-- Selects from the seeded distribution centers reference table

SELECT
  id          AS distribution_center_id,
  name        AS distribution_center_name,
  latitude,
  longitude
FROM {{ ref('looker__distribution_centers') }}
```

### `stg_looker__orders.sql`

```sql
-- models/staging/stg_looker__orders.sql
-- Cleans and standardises raw orders from the source

SELECT
  id                    AS order_id,
  user_id,
  status,
  created_at::timestamp AS created_at,
  num_of_items,
  gender
FROM {{ source('looker_ecommerce', 'orders') }}
```

Run staging models:

```bash
dbt run --select staging.*    # Build all staging models
```

---

## Step 5 · Model Documentation & Tests

```yaml
# models/staging/_looker__models.yml

version: 2
models:
  - name: stg_looker__distribution_centers
    description: "Staging model for distribution center reference data"
    columns:
      - name: distribution_center_id
        description: "Unique identifier for each distribution center"
        tests:
          - unique
          - not_null
      - name: distribution_center_name
        description: "Name of the distribution center"
        tests:
          - not_null

  - name: stg_looker__orders
    description: "Staging model for raw orders — one row per order"
    columns:
      - name: order_id
        description: "Unique order identifier"
        tests:
          - unique
          - not_null
      - name: user_id
        description: "ID of the customer placing the order"
        tests:
          - not_null
      - name: status
        description: "Current order status"
        tests:
          - accepted_values:
              values: ['processing', 'shipped', 'complete', 'cancelled', 'returned']

  - name: customers
    description: "Data mart — one row per customer with aggregated order metrics"
    columns:
      - name: user_id
        description: "Unique customer identifier"
        tests:
          - unique
          - not_null
      - name: total_orders
        description: "Total number of orders placed by the customer"
      - name: total_items
        description: "Total number of items ordered across all orders"
      - name: total_spend
        description: "Total spend across all orders — nulls coalesced to 0, rounded to 2dp"
```

Run tests:

```bash
dbt test                              # Run all tests
dbt test --select stg_looker__orders  # Run tests for a specific model
```

---

## Step 6 · Data Marts

Data marts are the final analytics layer — aggregated, business-ready tables built on top of staging models.

### `customers.sql` — customer-level aggregation

```sql
-- models/marts/customers.sql
-- One row per customer with lifetime order metrics
-- Uses the coalesce_and_round macro for safe numeric handling

{{ config(materialized='table') }}

SELECT
  user_id,
  MAX(gender)                                          AS gender,
  COUNT(DISTINCT order_id)                             AS total_orders,
  SUM(num_of_items)                                    AS total_items,
  {{ coalesce_and_round('SUM(total_amount)', 2) }}     AS total_spend,
  MIN(created_at)                                      AS first_order_date,
  MAX(created_at)                                      AS last_order_date
FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
```

### `products.sql` — product-level aggregation using Jinja loop

```sql
-- models/marts/products.sql
-- Pivot order counts by status using a Jinja loop — no manual repetition

{{ config(materialized='table') }}

{% set order_statuses = ['Shipped', 'Complete', 'Processing', 'Cancelled', 'Returned'] %}

SELECT
  user_id,
  {% for status in order_statuses %}
    COUNT(DISTINCT CASE WHEN status = '{{ status }}'
      THEN order_id END) AS num_orders_{{ status | lower }}
    {%- if not loop.last %},{% endif %}
  {% endfor %}
FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
```

---

## Step 7 · Macro

```sql
-- macros/coalesce_and_round.sql
-- Reusable macro: handles nulls and rounds a numeric column
-- Default: 2 decimal places

{% macro coalesce_and_round(column_name, decimal_places=2) %}
  ROUND(COALESCE({{ column_name }}, 0), {{ decimal_places }})
{% endmacro %}
```

Usage in any model:
```sql
{{ coalesce_and_round('total_amount', 2) }}       -- → ROUND(COALESCE(total_amount, 0), 2)
{{ coalesce_and_round('gross_margin') }}           -- → ROUND(COALESCE(gross_margin, 0), 2)
```

---

## Step 8 · Snapshot (SCD2)

```sql
-- snapshots/orders_snapshot.sql
-- Tracks historical changes in order status over time (SCD2)
-- Every version of a row is preserved with valid_from / valid_to timestamps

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

```bash
dbt snapshot                          # Run all snapshots
dbt snapshot -s orders_snapshot       # Run one specific snapshot
```

Reference the snapshot in a downstream model:

```sql
-- Only current (latest) rows — dbt_valid_to IS NULL means no newer version exists

SELECT *
FROM {{ ref('orders_snapshot') }}
WHERE dbt_valid_to IS NULL
```

---

## Step 9 · Custom Singular Test

```sql
-- tests/test_order_total_vs_items.sql
-- Fails if any order has items but a zero or null total amount
-- Returns rows when the test fails — zero rows = pass

SELECT *
FROM {{ ref('stg_looker__orders') }}
WHERE num_of_items > 0
  AND (total_amount IS NULL OR total_amount = 0)
```

---

## Step 10 · Full Pipeline Execution

Run the complete pipeline in the correct dependency order:

```bash
# Option 1 — step by step
dbt seed        # Load distribution_centers.csv
dbt run         # Build all staging and mart models
dbt test        # Run all data quality tests
dbt snapshot    # Capture historical order changes

# Option 2 — all at once (recommended for production)
dbt build       # Runs seed → snapshot → run → test in correct order
```

Generate and view documentation:

```bash
dbt docs generate    # Compile docs from YAML + project metadata
dbt docs serve       # Open interactive docs site with lineage DAG
```

---

## Pipeline Overview

```
seeds/looker__distribution_centers.csv
        │
        ▼
stg_looker__distribution_centers   stg_looker__orders
        │                                  │
        └──────────────┬───────────────────┘
                       │
                       ▼
              Data Marts (customers, products)
                       │
                       ▼
              Snapshots (orders_snapshot)
                       │
                       ▼
              Tests & Documentation
```

---

## Key Decisions & Why

| Decision | Rationale |
|---|---|
| `distribution_centers` as seed, not source | Small, stable reference data — version controlled as CSV, not owned by an upstream system |
| `orders` as source, not seed | Large, dynamic fact table — 125k+ rows, continuously updated by upstream systems |
| Staging models materialised as `view` | Lightweight — always reflects the latest source data without storage cost |
| Mart models materialised as `table` | Frequently queried by analysts and BI tools — persistent storage improves query performance |
| Jinja loop in `products.sql` | Avoids writing one `COUNT(DISTINCT CASE WHEN ...)` block per status — scalable and maintainable |
| `coalesce_and_round` macro | Centralises null handling and rounding logic — apply consistently across all numeric columns |
| Snapshot strategy: `timestamp` | `orders` has a reliable `created_at` field — timestamp strategy is simpler and more performant than `check` |

---

## Key Takeaways

- A real dbt project is not just SQL — it is **SQL + YAML + Jinja + governance**, all working together
- **Seeds and sources serve different purposes** — know when to use each
- **Staging is the cleaning layer, marts are the business layer** — keep them separate and well-named
- **Macros and loops eliminate repetition** — DRY principles apply to SQL just as much as to software code
- **Snapshots make history queryable** — without them, you only know the current state of your data
- **`dbt build` is the production command** — it runs everything in the right order and stops on failure

> This case study is a blueprint for how analytics engineering works in practice — structured, tested, documented, and built to be maintained.

---

*→ Back to [README](../README.md)*  
*→ Previous: [Intermediate dbt](intermediate-dbt.md)*
