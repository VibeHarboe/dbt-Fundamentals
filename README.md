# 📘 dbt Fundamentals

**Certification:** DataCamp – dbt Fundamentals Skill Track  
**Completed:** May 7, 2025  
**Author:** Vibe Harboe Christensen · Data & Analytics Engineer  
**Credential:** [View Statement of Accomplishment](https://www.datacamp.com/completed/statement-of-accomplishment/track/b243b9761b2b858cd3eaec695c9a192e4e7d413f)

---

## 📌 Overview

This repository documents my completion of the **dbt Fundamentals Skill Track** on DataCamp — a hands-on journey into analytics engineering, data modeling, and SQL transformation pipelines using the **Data Build Tool (dbt)**.

The project is built around a real e-commerce case study (`looker_ecommerce`) and demonstrates how dbt brings **structure, testing, documentation, and automation** to data transformation work. It follows the same portfolio style as my other repositories and is structured for direct use as a professional reference.

> dbt focuses on the **T in ELT** — transforming raw data into clean, tested, analytics-ready models using SQL and version control.

---

## 🎯 Objectives

- Set up and configure a full dbt project following industry best practices
- Transform raw e-commerce data (orders, distribution centers) into analytics-ready models
- Apply Jinja templating and custom macros to write clean, reusable SQL
- Implement data quality tests and YAML-based documentation
- Track historical changes using dbt snapshots (SCD2)
- Generate interactive project documentation with `dbt docs`

---

## 🗂️ Repository Structure

```
dbt-Fundamentals/
├── LICENSE
├── README.md
├── certificate/
│   └── dbt_Fundamentals_certificate.pdf
├── data-project/
│   ├── dbt_project.yml                        # Project configuration
│   ├── models/
│   │   ├── staging/
│   │   │   ├── stg_looker__distribution_centers.sql
│   │   │   ├── stg_looker__orders.sql
│   │   │   └── _looker__models.yml            # Model documentation & tests
│   │   └── marts/
│   │       ├── customers.sql                  # Customer-level data mart
│   │       └── products.sql                   # Product-level data mart
│   ├── seeds/
│   │   └── looker__distribution_centers.csv   # Static seed data
│   ├── snapshots/
│   │   └── orders_snapshot.sql                # SCD2 snapshot for orders
│   ├── macros/
│   │   └── coalesce_and_round.sql             # Reusable Jinja macro
│   ├── tests/
│   │   └── generic_check_positive.sql         # Custom singular test
│   └── _looker__sources.yml                   # Source definitions
└── docs/
    ├── introduction-to-dbt.md                 # Course 1 notes & concepts
    ├── intermediate-dbt.md                    # Course 2 notes & concepts
    └── ecommerce-case-study.md                # Case study walkthrough
```

---

## 🛠️ Tools & Technologies

| Tool | Purpose |
|---|---|
| **dbt Core (v1.8+)** | Project setup, model execution, testing, documentation |
| **DuckDB** | Lightweight local data warehouse for development |
| **SQL** | Core transformation language |
| **Jinja** | Templating for dynamic SQL, macros, and loops |
| **YAML** | Schema definitions, model documentation, and tests |
| **Git & CLI** | Version control and project execution |

---

## 🧩 Key Concepts

| Concept | Description |
|---|---|
| **Models** | SQL files that define transformations — from raw data to clean tables or views |
| **Sources** | External tables referenced via `{{ source() }}` — defined in YAML |
| **Seeds** | Static CSV files loaded into the warehouse with `dbt seed` |
| **Snapshots** | Track historical changes in mutable tables (SCD2 pattern) |
| **Jinja & Macros** | Reusable, dynamic SQL logic using dbt's templating engine |
| **Tests** | Built-in (`unique`, `not_null`) and custom tests to enforce data quality |
| **Documentation** | Auto-generated docs with lineage graphs via `dbt docs generate` |
| **Materializations** | Control how models are stored: `view`, `table`, `ephemeral`, `incremental` |

---

## 💻 Real-World Scenario: E-Commerce Data Pipeline

**Case study:** Transform raw e-commerce data from `looker_ecommerce` into clean, tested, analytics-ready models.

### Data sources

| Source | Type | Description |
|---|---|---|
| `orders` | dbt source (dynamic) | Live order transactions — 125k+ rows |
| `distribution_centers` | dbt seed (static) | Reference table for warehouse locations |

### Pipeline flow

```
Raw data (orders + distribution_centers)
        │
        ▼
Staging models   ←  Clean, standardise, rename fields
        │
        ▼
Data marts       ←  Aggregate into customer- and product-level tables
        │
        ▼
Snapshots        ←  Track historical status changes (SCD2)
        │
        ▼
Tests & Docs     ←  Validate data quality, generate lineage docs
```

### Example: Staging model

```sql
-- models/staging/stg_looker__orders.sql
-- Standardises raw orders data for downstream use

SELECT
  id          AS order_id,
  user_id,
  status,
  created_at::timestamp AS created_at,
  num_of_items
FROM {{ source('looker_ecommerce', 'orders') }}
```

### Example: Data mart

```sql
-- models/marts/customers.sql
-- One row per customer with aggregated order metrics

SELECT
  user_id,
  MAX(gender)       AS gender,
  COUNT(order_id)   AS total_orders,
  SUM(num_of_items) AS total_items
FROM {{ ref('stg_looker__orders') }}
GROUP BY 1
```

### Example: Snapshot (SCD2)

```sql
-- snapshots/orders_snapshot.sql
-- Captures historical changes in order status over time

{% snapshot orders_snapshot %}
{{
  config(
    target_schema = 'snapshots',
    unique_key    = 'order_id',
    strategy      = 'timestamp',
    updated_at    = 'created_at'
  )
}}
SELECT * FROM {{ source('looker_ecommerce', 'orders') }}
{% endsnapshot %}
```

### Example: Jinja macro

```sql
-- macros/coalesce_and_round.sql
-- Reusable macro: handles nulls and rounds to N decimal places

{% macro coalesce_and_round(column_name, decimal_places=2) %}
  ROUND(COALESCE({{ column_name }}, 0), {{ decimal_places }})
{% endmacro %}
```

Usage in a model:
```sql
SELECT
  {{ coalesce_and_round('sales_amount', 2) }}       AS sales_amount,
  {{ coalesce_and_round('cost_of_goods_sold', 2) }} AS cost_of_goods_sold
FROM {{ ref('stg_looker__orders') }}
```

### Example: YAML tests & documentation

```yaml
# models/staging/_looker__models.yml

version: 2
models:
  - name: stg_looker__orders
    description: "Staging model for raw orders data"
    columns:
      - name: order_id
        description: "Unique order identifier"
        tests:
          - unique
          - not_null
      - name: status
        description: "Current status of the order"
        tests:
          - accepted_values:
              values: ['processing', 'shipped', 'complete', 'cancelled', 'returned']
      - name: user_id
        description: "ID of the customer placing the order"
        tests:
          - not_null
```

---

## 🔍 Learning Outcomes

- ✅ Set up dbt projects with `dbt_project.yml`, `profiles.yml`, and folder conventions
- ✅ Write staging models using `{{ source() }}` and data mart models using `{{ ref() }}`
- ✅ Use Jinja for dynamic SQL — loops, set statements, conditionals, and macros
- ✅ Implement YAML-based schema documentation and data quality tests
- ✅ Build snapshots for slowly changing dimensions (SCD2)
- ✅ Control materializations: `view`, `table`, `ephemeral`, `incremental`
- ✅ Generate and serve interactive dbt documentation with lineage graphs
- ✅ Run production-grade pipelines with `dbt build`

---

## 🧭 Commands Reference

| Command | Description |
|---|---|
| `dbt init <project>` | Initialise a new dbt project |
| `dbt debug` | Test connections and validate setup |
| `dbt seed` | Load CSV seed files into the warehouse |
| `dbt run` | Execute all models (or `--select` for specific ones) |
| `dbt test` | Run all data quality tests |
| `dbt snapshot` | Capture historical state changes |
| `dbt build` | Run models + tests + seeds + snapshots in sequence |
| `dbt compile` | Compile Jinja to raw SQL (useful for debugging) |
| `dbt docs generate` | Generate the documentation site |
| `dbt docs serve` | Serve docs locally in the browser |
| `dbt source freshness` | Check whether source data meets freshness SLAs |

> Most commands support flags: `--select`, `--exclude`, `--full-refresh`, `--vars`, `--project-dir`

---

## 🧠 Reflection

The dbt Fundamentals track was more than a technical course — it introduced a new way of thinking about data work. Key shifts:

- **From ad hoc SQL to modular pipelines** — every transformation is a versioned, testable, documented unit
- **From output-focused to quality-focused** — tests and documentation are first-class citizens, not afterthoughts
- **From analyst to analytics engineer** — dbt bridges the gap between SQL skills and engineering practices

> dbt is not just a technical tool — it is a methodology for structure, quality, and transparency in data work.

---

## 🏆 Certification

**Track:** dbt Fundamentals (3 courses)  
**Courses completed:**
1. Introduction to dbt
2. Intermediate dbt
3. Case Study: Building E-Commerce Data Models with dbt

**Completed:** May 7, 2025  
**Credential:** [DataCamp Statement of Accomplishment](https://www.datacamp.com/completed/statement-of-accomplishment/track/b243b9761b2b858cd3eaec695c9a192e4e7d413f)

---

## 👤 Author

**Vibe Harboe Christensen**  
Data & Analytics Engineer · Copenhagen, Denmark  
[GitHub](https://github.com/VibeHarboe) · [LinkedIn](https://www.linkedin.com/in/vibeharboe)

*This repository is part of my professional Data & Analytics Engineer portfolio, built from hands-on DataCamp coursework and real-world project experience.*
