
#!/bin/bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SOURCE_CONTEXT="kind-clustershift-source"
TARGET_CONTEXT="kind-clustershift-target"

PASS_COUNT=0
FAIL_COUNT=0
WARN_COUNT=0

pass() {
    echo "[PASS] $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
    echo "[FAIL] $1"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

warn() {
    echo "[WARN] $1"
    WARN_COUNT=$((WARN_COUNT + 1))
}

get_cluster_version() {
    local CONTEXT="$1"

    kubectl get nodes \
        --context "$CONTEXT" \
        -o jsonpath='{.items[0].status.nodeInfo.kubeletVersion}' \
        2>/dev/null
}

check_cluster() {
    local CONTEXT="$1"
    local ROLE="$2"

    echo
    echo "======================================"
    echo " Checking ${ROLE} Cluster"
    echo "======================================"

    if ! kubectl cluster-info --context "$CONTEXT" >/dev/null 2>&1; then
        fail "$ROLE cluster is not reachable."
        return
    fi

    pass "$ROLE cluster is reachable."

    local VERSION
    VERSION=$(get_cluster_version "$CONTEXT" || true)

    if [ -n "$VERSION" ]; then
        echo "Kubernetes node version: $VERSION"
        pass "$ROLE Kubernetes version retrieved."
    else
        fail "Unable to retrieve $ROLE Kubernetes version."
    fi

    local NOT_READY_NODES
    NOT_READY_NODES=$(kubectl get nodes \
        --context "$CONTEXT" \
        --no-headers 2>/dev/null |
        awk '$2 != "Ready" {print}')

    if [ -z "$NOT_READY_NODES" ]; then
        pass "All $ROLE cluster nodes are Ready."
    else
        fail "$ROLE cluster contains nodes that are not Ready."
        echo "$NOT_READY_NODES"
    fi

    local BAD_PODS
    BAD_PODS=$(kubectl get pods -A \
        --context "$CONTEXT" \
        --no-headers 2>/dev/null |
        awk '$4 != "Running" && $4 != "Completed" {print}')

    if [ -z "$BAD_PODS" ]; then
        pass "No non-running or failed pods detected in $ROLE cluster."
    else
        warn "$ROLE cluster contains pods requiring attention."
        echo "$BAD_PODS"
    fi

    local UNAVAILABLE_DEPLOYMENTS
    UNAVAILABLE_DEPLOYMENTS=$(kubectl get deployments -A \
        --context "$CONTEXT" \
        --no-headers 2>/dev/null |
        awk '{
            split($3, replicas, "/")
            if (replicas[1] != replicas[2]) {
                print
            }
        }')

    if [ -z "$UNAVAILABLE_DEPLOYMENTS" ]; then
        pass "All $ROLE deployments have their desired replicas available."
    else
        warn "$ROLE cluster contains deployments with unavailable replicas."
        echo "$UNAVAILABLE_DEPLOYMENTS"
    fi

    local UNBOUND_PVCS
    UNBOUND_PVCS=$(kubectl get pvc -A \
        --context "$CONTEXT" \
        --no-headers 2>/dev/null |
        awk '$3 != "Bound" {print}')

    if [ -z "$UNBOUND_PVCS" ]; then
        pass "All $ROLE persistent volume claims are Bound."
    else
        warn "$ROLE cluster contains PVCs that are not Bound."
        echo "$UNBOUND_PVCS"
    fi

    local UNAVAILABLE_APISERVICES
    UNAVAILABLE_APISERVICES=$(kubectl get apiservices \
        --context "$CONTEXT" \
        --no-headers 2>/dev/null |
        awk '$3 != "True" {print}')

    if [ -z "$UNAVAILABLE_APISERVICES" ]; then
        pass "All registered API services are available."
    else
        warn "$ROLE cluster contains unavailable API services."
        echo "$UNAVAILABLE_APISERVICES"
    fi
}

echo "======================================"
echo " ClusterShift Pre-Upgrade Assessment"
echo "======================================"

check_cluster "$SOURCE_CONTEXT" "SOURCE"
check_cluster "$TARGET_CONTEXT" "TARGET"

echo
echo "======================================"
echo " Kubernetes Version Comparison"
echo "======================================"

SOURCE_VERSION=$(get_cluster_version "$SOURCE_CONTEXT" || true)
TARGET_VERSION=$(get_cluster_version "$TARGET_CONTEXT" || true)

if [ -n "$SOURCE_VERSION" ] && [ -n "$TARGET_VERSION" ]; then

    echo "Source version: $SOURCE_VERSION"
    echo "Target version: $TARGET_VERSION"

    SOURCE_MAJOR=$(echo "$SOURCE_VERSION" | sed -E 's/^v?([0-9]+)\.([0-9]+).*/\1/')
    SOURCE_MINOR=$(echo "$SOURCE_VERSION" | sed -E 's/^v?([0-9]+)\.([0-9]+).*/\2/')

    TARGET_MAJOR=$(echo "$TARGET_VERSION" | sed -E 's/^v?([0-9]+)\.([0-9]+).*/\1/')
    TARGET_MINOR=$(echo "$TARGET_VERSION" | sed -E 's/^v?([0-9]+)\.([0-9]+).*/\2/')

    if [ "$TARGET_MAJOR" -gt "$SOURCE_MAJOR" ] ||
       { [ "$TARGET_MAJOR" -eq "$SOURCE_MAJOR" ] &&
         [ "$TARGET_MINOR" -gt "$SOURCE_MINOR" ]; }; then

        pass "Target Kubernetes version is newer than source."

    elif [ "$TARGET_MAJOR" -eq "$SOURCE_MAJOR" ] &&
         [ "$TARGET_MINOR" -eq "$SOURCE_MINOR" ]; then

        warn "Source and target Kubernetes minor versions are identical."

    else
        fail "Target Kubernetes version is older than source."
    fi

    if [ "$TARGET_MAJOR" -eq "$SOURCE_MAJOR" ] &&
       [ $((TARGET_MINOR - SOURCE_MINOR)) -gt 1 ]; then
        warn "Target is more than one minor version ahead. Review Kubernetes version-skew guidance."
    fi

else
    fail "Unable to compare Kubernetes versions."
fi

echo
echo "======================================"
echo " API DEPRECATION ASSESSMENT"
echo "======================================"

if [ ! -x "$SCRIPT_DIR/check-api-deprecations.sh" ]; then
    fail "API deprecation scanning script is missing or not executable."
else
    "$SCRIPT_DIR/check-api-deprecations.sh"
    API_STATUS=$?

    case "$API_STATUS" in
        0)
            pass "API compatibility scan completed successfully."
            ;;
        2)
            warn "API compatibility scan completed with warnings."
            ;;
        *)
            fail "API compatibility scan reported failures."
            ;;
    esac
fi

echo
echo "======================================"
echo " PRE-UPGRADE ASSESSMENT SUMMARY"
echo "======================================"

echo "Passed checks : $PASS_COUNT"
echo "Failed checks : $FAIL_COUNT"
echo "Warnings      : $WARN_COUNT"

if [ "$FAIL_COUNT" -gt 0 ]; then
    echo
    echo "PRE-UPGRADE ASSESSMENT FAILED"
    exit 1
elif [ "$WARN_COUNT" -gt 0 ]; then
    echo
    echo "PRE-UPGRADE ASSESSMENT COMPLETED WITH WARNINGS"
    exit 2
else
    echo
    echo "PRE-UPGRADE ASSESSMENT COMPLETED SUCCESSFULLY"
fi
