
#!/bin/bash

set -euo pipefail

NAMESPACE="clustershift"
SOURCE_CONTEXT="kind-clustershift-source"
BACKUP_DIR="database/backups"

TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
BACKUP_FILE="${BACKUP_DIR}/clustershift-full-${TIMESTAMP}.sql"

echo "======================================"
echo " ClusterShift Database Backup"
echo "======================================"

echo
echo "[1] Checking source PostgreSQL deployment..."

kubectl get deployment clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  >/dev/null

echo "PASS: Source PostgreSQL deployment found."

echo
echo "[2] Creating full database backup..."

mkdir -p "$BACKUP_DIR"

kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -- pg_dump -U postgres -d clustershift \
  > "$BACKUP_FILE"

echo
echo "[3] Verifying backup file..."

if [ ! -s "$BACKUP_FILE" ]; then
    echo "FAIL: Backup file is missing or empty."
    exit 1
fi

echo "PASS: Database backup created successfully."

echo
echo "Backup details:"
ls -lh "$BACKUP_FILE"

echo
echo "======================================"
echo " DATABASE BACKUP SUCCESSFUL"
echo "======================================"

echo "Backup location: $BACKUP_FILE"
