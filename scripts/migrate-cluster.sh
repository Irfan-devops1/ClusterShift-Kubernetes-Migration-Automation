
#!/bin/bash

set -Eeuo pipefail

NAMESPACE="clustershift"
SOURCE_CONTEXT="kind-clustershift-source"
TARGET_CONTEXT="kind-clustershift-target"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

SOURCE_REPLICAS=0
SOURCE_QUIESCED=false
TARGET_APP_CREATED=false
MIGRATION_COMPLETE=false
PORT_FORWARD_PID=""

TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
BACKUP_DIR="database/backups"
BACKUP_FILE="${BACKUP_DIR}/clustershift-migration-${TIMESTAMP}.sql"
PORT_FORWARD_LOG=""

cleanup() {
    if [ -n "$PORT_FORWARD_PID" ]; then
        kill "$PORT_FORWARD_PID" 2>/dev/null || true
        wait "$PORT_FORWARD_PID" 2>/dev/null || true
    fi

    if [ -n "$PORT_FORWARD_LOG" ]; then
        rm -f "$PORT_FORWARD_LOG"
    fi
}

rollback() {
    EXIT_CODE=$?

    trap - EXIT
    cleanup

    if [ "$MIGRATION_COMPLETE" = false ] && \
       [ "$SOURCE_QUIESCED" = true ]; then

        echo
        echo "WARNING: Migration did not complete."
        echo "Attempting rollback..."

        if [ "$TARGET_APP_CREATED" = true ]; then
            echo "Removing target application resources created by this run..."

            kubectl delete deployment clustershift-app \
              -n "$NAMESPACE" \
              --context "$TARGET_CONTEXT" \
              --ignore-not-found \
              --wait=true || true

            kubectl delete service clustershift-app \
              -n "$NAMESPACE" \
              --context "$TARGET_CONTEXT" \
              --ignore-not-found || true
        fi

        echo "Restoring source application replicas..."

        if kubectl scale deployment clustershift-app \
          --replicas="$SOURCE_REPLICAS" \
          -n "$NAMESPACE" \
          --context "$SOURCE_CONTEXT"; then

            if kubectl rollout status deployment/clustershift-app \
              -n "$NAMESPACE" \
              --context "$SOURCE_CONTEXT" \
              --timeout=180s; then

                SOURCE_READY=$(kubectl get deployment clustershift-app \
                  -n "$NAMESPACE" \
                  --context "$SOURCE_CONTEXT" \
                  -o jsonpath='{.status.readyReplicas}')

                SOURCE_READY=${SOURCE_READY:-0}

                if [ "$SOURCE_READY" -eq "$SOURCE_REPLICAS" ]; then
                    echo "PASS: Source application recovered."
                else
                    echo "WARNING: Source application replica count is not fully restored."
                fi
            else
                echo "WARNING: Source rollout recovery failed."
            fi
        else
            echo "WARNING: Could not restore source replicas."
        fi

        echo
        echo "NOTE: Any restored target database data has been preserved."
    fi

    exit "$EXIT_CODE"
}

trap rollback EXIT

echo "======================================"
echo " ClusterShift Migration Orchestrator"
echo "======================================"

echo
echo "[1] Checking Kubernetes clusters..."

kubectl get nodes --context "$SOURCE_CONTEXT"
kubectl get nodes --context "$TARGET_CONTEXT"

echo
echo "[2] Checking source application..."

SOURCE_REPLICAS=$(kubectl get deployment clustershift-app \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -o jsonpath='{.spec.replicas}')

SOURCE_READY=$(kubectl get deployment clustershift-app \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -o jsonpath='{.status.readyReplicas}')

SOURCE_READY=${SOURCE_READY:-0}

if [ "$SOURCE_REPLICAS" -lt 1 ] || \
   [ "$SOURCE_READY" -ne "$SOURCE_REPLICAS" ]; then
    echo "FAIL: Source application is not fully running."
    exit 1
fi

echo "PASS: Source application is running."

echo
echo "[3] Checking PostgreSQL readiness..."

kubectl rollout status deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  --timeout=120s

kubectl rollout status deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  --timeout=120s

echo "PASS: Both PostgreSQL deployments are ready."

echo
echo "[4] Checking target application and database..."

if kubectl get deployment clustershift-app \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" >/dev/null 2>&1; then
    echo "FAIL: Target application already exists."
    echo "Migration cancelled to protect existing workloads."
    exit 1
fi

if kubectl get service clustershift-app \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" >/dev/null 2>&1; then
    echo "FAIL: Target application Service already exists."
    exit 1
fi

TABLE_EXISTS=$(kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  -- psql -At -U postgres -d clustershift \
  -c "SELECT to_regclass('public.migration_records') IS NOT NULL;")

if [ "$TABLE_EXISTS" = "t" ]; then
    echo "FAIL: Target database already contains migration data."
    echo "Migration cancelled to protect existing data."
    exit 1
fi

echo "PASS: Target application is absent and target database is empty."

echo
echo "[5] Scaling down source application..."

kubectl scale deployment clustershift-app \
  --replicas=0 \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT"

SOURCE_QUIESCED=true

kubectl rollout status deployment/clustershift-app \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  --timeout=120s

echo "PASS: Source application stopped."

echo
echo "[6] Creating source database backup..."

mkdir -p "$BACKUP_DIR"

kubectl exec deployment/clustershift-postgres \
  -n "$NAMESPACE" \
  --context "$SOURCE_CONTEXT" \
  -- pg_dump -U postgres -d clustershift \
  > "$BACKUP_FILE"

if [ ! -s "$BACKUP_FILE" ]; then
    echo "FAIL: Database backup is empty."
    exit 1
fi

echo "PASS: Database backup created."
echo "Backup: $BACKUP_FILE"

echo
echo "[7] Restoring database to target cluster..."

"$SCRIPT_DIR/restore-database.sh" "$BACKUP_FILE"

echo
echo "[8] Deploying target application..."

TARGET_APP_CREATED=true

kubectl apply -f kubernetes/target/app.yaml \
  --context "$TARGET_CONTEXT"

kubectl rollout status deployment/clustershift-app \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  --timeout=180s

echo "PASS: Target application deployed."

echo
echo "[9] Starting target application port-forward..."

PORT_FORWARD_LOG=$(mktemp)

kubectl port-forward \
  --address 127.0.0.1 \
  svc/clustershift-app 5002:80 \
  -n "$NAMESPACE" \
  --context "$TARGET_CONTEXT" \
  > "$PORT_FORWARD_LOG" 2>&1 &

PORT_FORWARD_PID=$!

TARGET_READY=false

for ATTEMPT in $(seq 1 30); do
    if ! kill -0 "$PORT_FORWARD_PID" 2>/dev/null; then
        echo "FAIL: Port-forward process stopped."
        cat "$PORT_FORWARD_LOG"
        exit 1
    fi

    RESPONSE=$(curl -fsS http://localhost:5002/ 2>/dev/null || true)

    if [[ "$RESPONSE" == *'"cluster":"clustershift-target"'* ]]; then
        TARGET_READY=true
        break
    fi

    sleep 1
done

if [ "$TARGET_READY" != true ]; then
    echo "FAIL: Target application did not become accessible."
    cat "$PORT_FORWARD_LOG"
    exit 1
fi

echo "PASS: Target application is accessible."

echo
echo "[10] Running migration validation..."

"$SCRIPT_DIR/validate-migration.sh"

MIGRATION_COMPLETE=true

echo
echo "======================================"
echo " CLUSTER MIGRATION SUCCESSFUL"
echo "======================================"

echo "Source cluster: $SOURCE_CONTEXT"
echo "Target cluster: $TARGET_CONTEXT"
echo "Database backup: $BACKUP_FILE"
