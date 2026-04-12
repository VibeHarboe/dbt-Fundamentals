# Introduction to dbt

**Course:** Introduction to dbt — DataCamp  
**Track:** dbt Fundamentals Skill Track  
**Part:** 1 of 3

---

## Overview

This document covers the foundational concepts from the first course in the dbt Fundamentals track. It introduces dbt as a tool, walks through project setup, models, sources, seeds, materializations, tests, and documentation — building the mental model needed for everything that follows.

> dbt focuses on the **T in ELT** — it transforms data that is already loaded into your warehouse using SQL. Everything else (extract, load) happens upstream.

---

## 1 · What is dbt?

| Concept | Detail |
|---|---|
| **Full name** | Data Build Tool |
| **Purpose** | Transform raw data in a warehouse using SQL |
| **Focus** | The **T** in ELT — not extraction or loading |
| **Versions** | `dbt Core` (free, CLI) · `dbt Cloud` (paid, hosted UI) |
| **Language** | SQL + Jinja templating + YAML |

dbt lets analysts and engineers write **modular, versioned, tested SQL transformations** — and run them as a pipeline. It brings software engineering practices (testing, documentation, version control) to analytics work.

```bash
dbt --version    # Check installed version
dbt -h           # Help
dbt debug        # Test connections and validate setup
```

---

## 2 · Project Setup

### Initialise a project

```bash
dbt init <project_name>
```

This creates the full folder structure automatically.

### Core files

| File | Purpose |
|---|---|
| `dbt_project.yml` | Global project configuration — name, version, folder paths |
| `profiles.yml` | Connection settings per environment (dev / prod / test) |
| `models/` | SQL transformation files |
| `seeds/` | Static CSV files loaded into the warehouse |
| `snapshots/` | SCD2 historical tracking definitions |
| `macros/` | Reusable Jinja functions |
| `tests/` | Custom singular test SQL files |

### Example `profiles.yml` (DuckDB)

```yaml
marketing_project:
  target: dev
  outputs:
    dev:
      type: duckdb
      path: dbt.duckdb
```

### Navigating projects

```bash
cd /path/to/project                              # Navigate to project folder
dbt run --project-dir path/to/project            # Run from outside the folder
dbt run --project-dir my_project --profiles-dir ~/.dbt   # Combine with profiles path
```

---

## 3 · Models

A **model** is a single SQL file in `models/` that defines one transformation. dbt compiles and runs it against your warehouse.

### The basics

```sql
-- models/stg_orders.sql
-- Selects from a raw source table

SELECT *
FROM {{ source('raw', 'orders') }}
```

```sql
-- Reference another model using ref()
SELECT order_id, total_amount
FROM {{ ref('stg_orders') }}
WHERE total_amount > 100
```

- `{{ source() }}` — references an external/raw table defined in a YAML sources file
- `{{ ref() }}` — references another dbt model; ensures correct execution order

### Using `ref()` in JOINs

```sql
-- Joining two dbt models together

SELECT
  o.order_id,
  o.total_amount,
  c.customer_name
FROM {{ ref('int_orders__totals') }} o
LEFT JOIN {{ ref('dim_customers') }} c
  ON o.customer_id = c.customer_id
```

### Run models

```bash
dbt run                          # Run all models
dbt run --select stg_orders      # Run a specific model
dbt run --select staging.*       # Run all models in a folder
dbt run --exclude stg_orders     # Run everything except one model
```

---

## 4 · Materializations

Materializations control **how** a model is stored in the warehouse.

| Type | Behaviour | When to use |
|---|---|---|
| `view` *(default)* | Dynamic — recalculated on every query | Lightweight staging models |
| `table` | Persisted — stored physically in the warehouse | Frequently queried marts |
| `ephemeral` | Never stored — inlined into dependent queries as a CTE | Small intermediate logic |
| `incremental` | Only processes new/changed rows on each run | Large tables, performance-critical pipelines |

### Set materialization in a model

```sql
-- Set at the top of any .sql model file

{{ config(materialized='table') }}

SELECT *
FROM {{ ref('stg_orders') }}
WHERE order_status = 'completed'
```

### Set materialization globally in `dbt_project.yml`

```yaml
models:
  my_project:
    staging:
      +materialized: view
    marts:
      +materialized: table
```

> **View vs Table:** Views are dynamic and use no storage but recalculate on every query. Tables are faster to query but require storage and a full refresh to update.

---

## 5 · Sources & Seeds

### Sources — dynamic external data

Sources are raw tables that already exist in your warehouse (loaded by an upstream process). You define them in a YAML file and reference them in models with `{{ source() }}`.

```yaml
# models/_looker__sources.yml

version: 2
sources:
  - name: looker_ecommerce
    tables:
      - name: orders
      - name: products
```

```sql
-- Reference a source in a model

SELECT *
FROM {{ source('looker_ecommerce', 'orders') }}
```

### Seeds — static CSV data

Seeds are small, static reference tables you maintain as CSV files in `seeds/`. Load them into the warehouse with `dbt seed` and reference them with `{{ ref() }}`.

```bash
dbt seed    # Loads all CSV files in seeds/ into the warehouse
```

```sql
-- Reference a seed in a model

SELECT *
FROM {{ ref('looker__distribution_centers') }}
```

**When to use which:**

| | Source | Seed |
|---|---|---|
| Data volume | Large (dynamic) | Small (static) |
| Updated by | Upstream pipeline | Manual CSV update |
| Examples | Orders, events, users | Distribution centers, country codes, status maps |

---

## 6 · Tests

Tests enforce **data quality**. dbt runs them with `dbt test` and reports any rows that fail.

### Built-in generic tests (defined in YAML)

```yaml
# models/staging/_looker__models.yml

version: 2
models:
  - name: stg_looker__orders
    columns:
      - name: order_id
        tests:
          - unique        # No duplicate order IDs
          - not_null      # No missing order IDs
      - name: status
        tests:
          - accepted_values:
              values: ['processing', 'shipped', 'complete', 'cancelled', 'returned']
      - name: user_id
        tests:
          - not_null
          - relationships:
              to: ref('stg_looker__customers')
              field: user_id
```

| Test | What it checks |
|---|---|
| `unique` | Every value in the column is distinct |
| `not_null` | No NULL values present |
| `accepted_values` | Values are restricted to a defined list |
| `relationships` | Referential integrity between two models |

### Singular tests (custom SQL in `tests/`)

A singular test is a plain SQL file that **returns rows when something is wrong**. If it returns 0 rows, the test passes.

```sql
-- tests/test_order_total_vs_items.sql
-- Fails if any order has items but zero total amount

SELECT *
FROM {{ ref('stg_looker__orders') }}
WHERE num_of_items > 0
  AND total_amount = 0
```

### Generic reusable tests (in `macros/`)

```sql
-- macros/generic_check_positive.sql
-- Reusable: can be applied to any column in any model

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

### Run tests

```bash
dbt test                          # Run all tests
dbt test --select stg_orders      # Run tests for a specific model
dbt test --select source:looker_ecommerce  # Run tests for a source
```

---

## 7 · Documentation

Documentation is written in YAML alongside the models — and rendered automatically by dbt into an interactive site with lineage graphs.

### Add descriptions in YAML

```yaml
version: 2
models:
  - name: stg_looker__distribution_centers
    description: "Staging model for distribution center reference data"
    columns:
      - name: id
        description: "Unique identifier for each distribution center"
      - name: name
        description: "Name of the distribution center"
      - name: latitude
        description: "Latitude coordinate"
      - name: longitude
        description: "Longitude coordinate"
```

### Generate and serve docs

```bash
dbt docs generate    # Compile documentation from YAML + project metadata
dbt docs serve       # Open interactive docs site in browser (localhost)
```

The generated site includes:
- Model descriptions and column-level metadata
- **DAG lineage graph** — visualises dependencies between all models, sources, and seeds
- Test results and source freshness

---

## 8 · Project Configuration (`dbt_project.yml`)

The `dbt_project.yml` is the entry point for the entire project. It defines the project name, paths, and default settings for all models.

```yaml
name: 'looker_ecommerce'
version: '1.0'
config-version: 2

profile: 'default'

model-paths: ["models"]
seed-paths: ["seeds"]
snapshot-paths: ["snapshots"]
macro-paths: ["macros"]
test-paths: ["tests"]

target-path: "target"
clean-targets:
  - "target"
  - "dbt_modules"

models:
  looker_ecommerce:
    staging:
      +materialized: view
    marts:
      +materialized: table
```

---

## 9 · Key Commands

```bash
dbt init <project>      # Create a new project
dbt debug               # Verify connections and setup
dbt seed                # Load CSV seed files
dbt run                 # Execute all models
dbt test                # Run all data quality tests
dbt build               # Run models + tests + seeds + snapshots in sequence
dbt compile             # Compile Jinja to raw SQL (useful for debugging)
dbt docs generate       # Generate documentation
dbt docs serve          # Serve documentation locally
dbt clean               # Remove compiled/target files
```

> `dbt build` is the recommended production command — it runs everything in the correct order and stops on failure.

---

## 10 · Naming Conventions & Best Practices

| Convention | Example |
|---|---|
| Staging model names | `stg_<source>__<table>.sql` |
| Mart model names | `customers.sql`, `orders_fct.sql` |
| Source YAML files | `_<source>__sources.yml` |
| Model YAML files | `_<source>__models.yml` |
| Seed files | `<source>__<table>.csv` |

- Always use `{{ ref() }}` to reference models — never hardcode schema or table names
- Always use `{{ source() }}` for raw external tables — never `FROM raw.orders`
- Keep staging models simple: one model per source table, minimal transformation
- Put business logic in marts — not staging

---

## Key Takeaways

- dbt is the **T in ELT** — it transforms data that is already in the warehouse
- Everything is **SQL + version control** — no black-box transformations
- `ref()` and `source()` are the foundation — they manage dependencies automatically
- **Tests are not optional** — they are how you trust your data
- **Documentation is built-in** — YAML descriptions generate a full interactive site

---

*→ Back to [README](../README.md)*  
*→ Next: [Intermediate dbt](intermediate-dbt.md)*
