
#!/bin/bash

set -euo pipefail

NAMESPACE="clustershift"
SOURCE_CONTEXT="kind-clustershift-source"
TARGET_CONTEXT="kind-clustershift-target"
TARGET_URL="http://localhost:5002"

SOURCE_DATA=$(mktemp)
TARGET_DATA=$(mktemp)

trap 'rm -f "$SOURCE_DATA" "$TARGET_DATA"' EXIT

echo "======================================"
echo " ClusterShift Migration Validation"
echo "======================================"

echo
echo "[1] Checking source application status..."

SOURCE_READY=$(kubectl get deployment clustershift-app \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -o jsonpath='{.status.readyReplicas}')

SOURCE_READY=${SOURCE_READY:-0}

if [ "$SOURCE_READY" -eq 0 ]; then
    echo "PASS: Source application is scaled down."
else
    echo "FAIL: Source application is still running."
    exit 1
fi

echo
echo "[2] Checking target application replicas..."

TARGET_READY=$(kubectl get deployment clustershift-app \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -o jsonpath='{.status.readyReplicas}')

TARGET_READY=${TARGET_READY:-0}

if [ "$TARGET_READY" -eq 2 ]; then
    echo "PASS: Target application has 2 ready replicas."
else
    echo "FAIL: Target application replicas are not ready."
    exit 1
fi

echo
echo "[3] Comparing source and target database record counts..."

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

echo "Source database records: $SOURCE_COUNT"
echo "Target database records: $TARGET_COUNT"

if [ "$SOURCE_COUNT" -eq "$TARGET_COUNT" ]; then
    echo "PASS: Database record counts match."
else
    echo "FAIL: Database record counts do not match."
    exit 1
fi

echo
echo "[3.1] Comparing complete database records..."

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

if diff -u "$SOURCE_DATA" "$TARGET_DATA"; then
    echo "PASS: All database records match exactly."
else
    echo "FAIL: Database contents differ."
    exit 1
fi

echo
echo "[4] Checking target application..."

APP_RESPONSE=$(curl -fsS "$TARGET_URL/")

if echo "$APP_RESPONSE" | grep -q '"cluster":"clustershift-target"'; then
    echo "PASS: Target application is responding."
else
    echo "FAIL: Target application response is incorrect."
    exit 1
fi

echo
echo "[5] Checking application health..."

HEALTH_RESPONSE=$(curl -fsS "$TARGET_URL/health")

if echo "$HEALTH_RESPONSE" | grep -q '"status":"healthy"'; then
    echo "PASS: Application health check passed."
else
    echo "FAIL: Application health check failed."
    exit 1
fi

echo
echo "[6] Checking target database connectivity..."

DB_RESPONSE=$(curl -fsS "$TARGET_URL/database")

if echo "$DB_RESPONSE" | grep -q '"database":"connected"'; then
    echo "PASS: Target database connection successful."
else
    echo "FAIL: Target database connection failed."
    exit 1
fi

echo
echo "======================================"
echo " MIGRATION VALIDATION SUCCESSFUL"
echo "======================================"
