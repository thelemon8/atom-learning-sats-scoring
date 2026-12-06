#!/usr/bin/env bash
set -euo pipefail

# Write-Audit-Publish (WAP) pipeline runner for BigQuery.
# Any failure in WRITE or AUDIT exits immediately before PUBLISH, leaving live marts untouched.

DBT_BIN="${DBT_BIN:-dbt}"

echo "=== [1/2] WRITE + AUDIT: Building & testing isolated *__wap_stage marts ==="
"$DBT_BIN" build --profiles-dir . --vars '{"wap_stage": true}'

echo "=== [2/2] PUBLISH: Atomically promoting audited marts via BigQuery CLONE ==="
"$DBT_BIN" run-operation wap_publish --profiles-dir .

echo "=== WAP COMPLETE ==="
