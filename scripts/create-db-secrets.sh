#!/bin/bash

set -Eeuo pipefail

NAMESPACE="clustershift"
SOURCE_CONTEXT="kind-clustershift-source"
TARGET_CONTEXT="kind-clustershift-target"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

if [ ! -f "$PROJECT_DIR/.env" ]; then
    echo "FAIL: .env file not found."
    exit 1
fi

set -a
source "$PROJECT_DIR/.env"
set +a

if [ -z "${DB_PASSWORD:-}" ]; then
    echo "FAIL: DB_PASSWORD is missing from .env."
    exit 1
fi

umask 077
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

printf '%s' "postgres" > "$TEMP_DIR/POSTGRES_USER"
printf '%s' "$DB_PASSWORD" > "$TEMP_DIR/POSTGRES_PASSWORD"
printf '%s' "clustershift" > "$TEMP_DIR/POSTGRES_DB"

echo "======================================"
echo " ClusterShift Kubernetes Secrets"
echo "======================================"

for CONTEXT in "$SOURCE_CONTEXT" "$TARGET_CONTEXT"; do
    echo
    echo "Updating Secret in: $CONTEXT"

    kubectl get namespace "$NAMESPACE" \
      --context "$CONTEXT" >/dev/null

    kubectl create secret generic clustershift-db-secret \
      --namespace "$NAMESPACE" \
      --from-file=POSTGRES_USER="$TEMP_DIR/POSTGRES_USER" \
      --from-file=POSTGRES_PASSWORD="$TEMP_DIR/POSTGRES_PASSWORD" \
      --from-file=POSTGRES_DB="$TEMP_DIR/POSTGRES_DB" \
      --dry-run=client \
      -o yaml |
      kubectl apply --context "$CONTEXT" -f -

    echo "PASS: Secret configured in $CONTEXT."
done

echo
echo "Kubernetes database Secrets configured successfully."
