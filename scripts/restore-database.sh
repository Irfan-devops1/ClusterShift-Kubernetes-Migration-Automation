
#!/bin/bash

set -euo pipefail

NAMESPACE="clustershift"
TARGET_CONTEXT="kind-clustershift-target"
BACKUP_FILE="${1:-}"

echo "======================================"
echo " ClusterShift Database Restoration"
echo "======================================"

echo

if [ -z "$BACKUP_FILE" ]; then
    echo "Usage: $0 <backup-file>"
    exit 1
fi

if [ ! -s "$BACKUP_FILE" ]; then
    echo "FAIL: Backup file does not exist or is empty."
    exit 1
fi

echo "[1] Checking target PostgreSQL deployment..."

kubectl get deployment clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  >/dev/null

echo "PASS: Target PostgreSQL deployment found."

echo
echo "[2] Checking target database safety..."

TABLE_EXISTS=$(kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -- psql -At -U postgres -d clustershift \
  -c "SELECT to_regclass('public.migration_records') IS NOT NULL;")

if [ "$TABLE_EXISTS" = "t" ]; then
    echo "FAIL: Target database already contains migration_records."
    echo "Restoration cancelled to prevent overwriting existing data."
    exit 1
fi

echo "PASS: Target database is ready for restoration."

echo
echo "[3] Restoring database backup..."

kubectl exec -i deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -- psql -v ON_ERROR_STOP=1 -U postgres -d clustershift \
  < "$BACKUP_FILE"

echo
echo "[4] Verifying restored records..."

RECORD_COUNT=$(kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -- psql -At -U postgres -d clustershift \
  -c "SELECT COUNT(*) FROM migration_records;")

echo "Restored records: $RECORD_COUNT"

echo
echo "======================================"
echo " DATABASE RESTORATION SUCCESSFUL"
echo "======================================"
