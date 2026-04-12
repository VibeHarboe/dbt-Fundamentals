-- models/staging/stg_looker__distribution_centers.sql
-- Staging model for the distribution centers reference table.
-- Source: seeds/looker__distribution_centers.csv (static seed)
-- One row per distribution center — used for enrichment in downstream models.

SELECT
  id          AS distribution_center_id,
  name        AS distribution_center_name,
  latitude,
  longitude
FROM {{ ref('looker__distribution_centers') }}
