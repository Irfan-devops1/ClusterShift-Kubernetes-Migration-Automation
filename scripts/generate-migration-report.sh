
#!/bin/bash

set -euo pipefail

NAMESPACE="clustershift"
SOURCE_CONTEXT="kind-clustershift-source"
TARGET_CONTEXT="kind-clustershift-target"
TARGET_URL="http://localhost:5002"
REPORT_DIR="reports"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJECT_ROOT"

TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
REPORT_FILE="${REPORT_DIR}/migration-report-${TIMESTAMP}.md"

SOURCE_DATA=$(mktemp)
TARGET_DATA=$(mktemp)
PRECHECK_OUTPUT=$(mktemp)

trap 'rm -f "$SOURCE_DATA" "$TARGET_DATA" "$PRECHECK_OUTPUT"' EXIT

mkdir -p "$REPORT_DIR"

echo "Collecting migration information..."

echo "[1] Checking cluster workloads..."

SOURCE_APP=$(kubectl get deployment clustershift-app \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -o jsonpath='{.status.readyReplicas}')

SOURCE_DB=$(kubectl get deployment clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -o jsonpath='{.status.readyReplicas}')

TARGET_APP=$(kubectl get deployment clustershift-app \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -o jsonpath='{.status.readyReplicas}')

TARGET_DB=$(kubectl get deployment clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -o jsonpath='{.status.readyReplicas}')

SOURCE_APP=${SOURCE_APP:-0}
SOURCE_DB=${SOURCE_DB:-0}
TARGET_APP=${TARGET_APP:-0}
TARGET_DB=${TARGET_DB:-0}

echo "[2] Detecting Kubernetes node versions..."

SOURCE_VERSION=$(kubectl get nodes \
  --context "$SOURCE_CONTEXT" \
  -o jsonpath='{.items[0].status.nodeInfo.kubeletVersion}' \
  2>/dev/null || echo "Unavailable")

TARGET_VERSION=$(kubectl get nodes \
  --context "$TARGET_CONTEXT" \
  -o jsonpath='{.items[0].status.nodeInfo.kubeletVersion}' \
  2>/dev/null || echo "Unavailable")

echo "Source node version: $SOURCE_VERSION"
echo "Target node version: $TARGET_VERSION"

echo "[3] Running pre-upgrade assessment..."

PRECHECK_STATUS=0

if "$SCRIPT_DIR/pre-upgrade-check.sh" > "$PRECHECK_OUTPUT" 2>&1; then
    PRECHECK_STATUS=0
else
    PRECHECK_STATUS=$?
fi

PRECHECK_RESULT="FAILED"

if [ "$PRECHECK_STATUS" -eq 0 ]; then
    PRECHECK_RESULT="PASSED"
elif [ "$PRECHECK_STATUS" -eq 2 ]; then
    PRECHECK_RESULT="COMPLETED WITH WARNINGS"
fi

PRECHECK_PASSED=$(awk -F: '/Passed checks/ {gsub(/ /, "", $2); print $2; exit}' "$PRECHECK_OUTPUT")
PRECHECK_FAILED=$(awk -F: '/Failed checks/ {gsub(/ /, "", $2); print $2; exit}' "$PRECHECK_OUTPUT")
PRECHECK_WARNINGS=$(awk -F: '/Warnings[[:space:]]*:/ {gsub(/ /, "", $2); value=$2} END {print value}' "$PRECHECK_OUTPUT")

PRECHECK_PASSED=${PRECHECK_PASSED:-0}
PRECHECK_FAILED=${PRECHECK_FAILED:-0}
PRECHECK_WARNINGS=${PRECHECK_WARNINGS:-0}

API_SCAN_STATUS=$(grep -E 'API COMPATIBILITY CHECK COMPLETED' "$PRECHECK_OUTPUT" | tail -1 || true)

API_PASSED=$(awk -F: '/Passed scans/ {gsub(/ /, "", $2); print $2; exit}' "$PRECHECK_OUTPUT")
API_WARNINGS=$(awk -F: '/Warnings/ {gsub(/ /, "", $2); print $2; exit}' "$PRECHECK_OUTPUT")
API_FAILED=$(awk -F: '/Failed scans/ {gsub(/ /, "", $2); print $2; exit}' "$PRECHECK_OUTPUT")

API_PASSED=${API_PASSED:-0}
API_WARNINGS=${API_WARNINGS:-0}
API_FAILED=${API_FAILED:-0}

if echo "$API_SCAN_STATUS" | grep -q "SUCCESSFULLY"; then
    API_SCAN_RESULT="PASSED"
elif echo "$API_SCAN_STATUS" | grep -q "WITH WARNINGS"; then
    API_SCAN_RESULT="COMPLETED WITH WARNINGS"
else
    API_SCAN_RESULT="FAILED"
fi

echo "Pre-upgrade assessment: $PRECHECK_RESULT"
echo "API compatibility scan: $API_SCAN_RESULT"

echo "[4] Comparing database records..."

SOURCE_COUNT=$(kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -- psql -At -U postgres -d clustershift \
  -c "SELECT COUNT(*) FROM migration_records;")

TARGET_COUNT=$(kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -- psql -At -U postgres -d clustershift \
  -c "SELECT COUNT(*) FROM migration_records;")

kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -- psql -At -F '|' -U postgres -d clustershift \
  -c "SELECT id, application_name, source_cluster, target_cluster, migration_status, created_at FROM migration_records ORDER BY id;" \
  > "$SOURCE_DATA"

kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -- psql -At -F '|' -U postgres -d clustershift \
  -c "SELECT id, application_name, source_cluster, target_cluster, migration_status, created_at FROM migration_records ORDER BY id;" \
  > "$TARGET_DATA"

RECORDS_MATCH="NO"

if diff -q "$SOURCE_DATA" "$TARGET_DATA" >/dev/null; then
    RECORDS_MATCH="YES"
fi

echo "[5] Checking target application..."

TARGET_APP_RESPONSE=$(curl -fsS "$TARGET_URL/" 2>/dev/null || true)
TARGET_HEALTH_RESPONSE=$(curl -fsS "$TARGET_URL/health" 2>/dev/null || true)
TARGET_DB_RESPONSE=$(curl -fsS "$TARGET_URL/database" 2>/dev/null || true)

APP_CHECK="FAIL"
HEALTH_CHECK="FAIL"
DB_CHECK="FAIL"

if echo "$TARGET_APP_RESPONSE" | grep -q '"cluster":"clustershift-target"'; then
    APP_CHECK="PASS"
fi

if echo "$TARGET_HEALTH_RESPONSE" | grep -q '"status":"healthy"'; then
    HEALTH_CHECK="PASS"
fi

if echo "$TARGET_DB_RESPONSE" | grep -q '"database":"connected"'; then
    DB_CHECK="PASS"
fi

echo "[6] Locating latest database backup..."

LATEST_BACKUP=$(find database/backups -maxdepth 1 \
  -type f -name '*.sql' -printf '%T@ %p\n' |
  sort -nr | head -1 | cut -d' ' -f2-)

if [ -z "$LATEST_BACKUP" ]; then
    LATEST_BACKUP="Not found"
fi

echo "[7] Determining migration status..."

MIGRATION_STATUS="REQUIRES REVIEW"

if [ "$SOURCE_APP" -eq 0 ] &&
   [ "$TARGET_APP" -eq 2 ] &&
   [ "$SOURCE_DB" -ge 1 ] &&
   [ "$TARGET_DB" -ge 1 ] &&
   [ "$SOURCE_COUNT" -eq "$TARGET_COUNT" ] &&
   [ "$RECORDS_MATCH" = "YES" ] &&
   [ "$APP_CHECK" = "PASS" ] &&
   [ "$HEALTH_CHECK" = "PASS" ] &&
   [ "$DB_CHECK" = "PASS" ] &&
   [ "$PRECHECK_STATUS" -eq 0 ]; then

    MIGRATION_STATUS="SUCCESSFUL"
fi

cat > "$REPORT_FILE" <<EOF
# ClusterShift Migration Report

## 1. Migration Information

| Field | Details |
|---|---|
| Project | ClusterShift |
| Date | $(date '+%Y-%m-%d %H:%M:%S') |
| Source Cluster | ${SOURCE_CONTEXT} |
| Target Cluster | ${TARGET_CONTEXT} |
| Kubernetes Namespace | ${NAMESPACE} |
| Migration Status | ${MIGRATION_STATUS} |

## 2. Kubernetes Version Information

| Cluster | Kubernetes Node Version |
|---|---|
| Source Cluster | ${SOURCE_VERSION} |
| Target Cluster | ${TARGET_VERSION} |

## 3. Pre-Upgrade Assessment

| Assessment | Result |
|---|---|
| Overall Pre-Upgrade Assessment | ${PRECHECK_RESULT} |
| Passed Checks | ${PRECHECK_PASSED} |
| Failed Checks | ${PRECHECK_FAILED} |
| Warnings | ${PRECHECK_WARNINGS} |

## 4. API Deprecation Assessment

| Assessment | Result |
|---|---|
| API Compatibility Scan | ${API_SCAN_RESULT} |
| Passed Manifest Scans | ${API_PASSED} |
| Warnings | ${API_WARNINGS} |
| Failed Scans | ${API_FAILED} |
| Target Kubernetes Version | ${TARGET_VERSION} |
| Tool | Pluto |

## 5. Cluster Workload Status

| Component | Source Cluster | Target Cluster |
|---|---:|---:|
| Application Ready Replicas | ${SOURCE_APP} | ${TARGET_APP} |
| PostgreSQL Ready Replicas | ${SOURCE_DB} | ${TARGET_DB} |

## 6. Database Migration Verification

| Verification | Result |
|---|---|
| Source Database Records | ${SOURCE_COUNT} |
| Target Database Records | ${TARGET_COUNT} |
| Database Record Counts Match | $([ "$SOURCE_COUNT" -eq "$TARGET_COUNT" ] && echo YES || echo NO) |
| Complete Database Records Match | ${RECORDS_MATCH} |

## 7. Target Application Validation

| Validation Test | Result |
|---|---|
| Target Application Response | ${APP_CHECK} |
| Application Health Endpoint | ${HEALTH_CHECK} |
| Target Database Connectivity | ${DB_CHECK} |

## 8. Database Backup Information

| Field | Details |
|---|---|
| Latest Backup | ${LATEST_BACKUP} |
| Backup Directory | database/backups/ |

## 9. Migration Summary

The ClusterShift migration lab demonstrates application and database
migration between two independent Kubernetes clusters.

The pre-upgrade assessment checks cluster health, node versions,
workload readiness, storage status, and API compatibility.

Pluto scans the source and target Kubernetes manifests for known
deprecated APIs against the target Kubernetes version.

The source application is scaled down after the migration cutover,
while the target application remains operational.

PostgreSQL data is backed up from the source cluster and restored
to the target cluster.

Database record counts and complete record contents are compared
to verify data consistency.

The target application is checked for application availability,
health status, and database connectivity.

## 10. Final Result

Migration Status: **${MIGRATION_STATUS}**

Pre-Upgrade Assessment: **${PRECHECK_RESULT}**

API Compatibility Scan: **${API_SCAN_RESULT}**

This report reflects the cluster and application state at the
time of report generation.

EOF

echo
echo "======================================"
echo " MIGRATION REPORT GENERATED"
echo "======================================"
echo "Report: $REPORT_FILE"
echo "Status: $MIGRATION_STATUS"
echo "Pre-Upgrade Assessment: $PRECHECK_RESULT"
echo "API Compatibility Scan: $API_SCAN_RESULT"
