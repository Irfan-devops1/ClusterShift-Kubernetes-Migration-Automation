
#!/bin/bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

SOURCE_DIR="$PROJECT_ROOT/kubernetes/source"
TARGET_DIR="$PROJECT_ROOT/kubernetes/target"

TARGET_CONTEXT="kind-clustershift-target"

TARGET_VERSION=$(kubectl get nodes \
    --context "$TARGET_CONTEXT" \
    -o jsonpath='{.items[0].status.nodeInfo.kubeletVersion}' \
    2>/dev/null)

if [ -z "$TARGET_VERSION" ]; then
    echo "[FAIL] Unable to detect target Kubernetes node version."
    exit 1
fi

PASS_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0

pass() {
    echo "[PASS] $1"
    PASS_COUNT=$((PASS_COUNT + 1))
}

warn() {
    echo "[WARN] $1"
    WARN_COUNT=$((WARN_COUNT + 1))
}

fail() {
    echo "[FAIL] $1"
    FAIL_COUNT=$((FAIL_COUNT + 1))
}

scan_manifests() {
    local ROLE="$1"
    local DIRECTORY="$2"
    local OUTPUT
    local STATUS

    echo
    echo "======================================"
    echo " Scanning ${ROLE} Kubernetes Manifests"
    echo "======================================"

    if [ ! -d "$DIRECTORY" ]; then
        fail "$ROLE manifest directory does not exist: $DIRECTORY"
        return
    fi

    OUTPUT=$(pluto detect-files \
        --directory "$DIRECTORY" \
        --target-versions "k8s=$TARGET_VERSION" 2>&1)

    STATUS=$?

    echo "$OUTPUT"

    case "$STATUS" in
        0)
            pass "$ROLE manifests have no known deprecated APIs for $TARGET_VERSION."
            ;;
        2)
            warn "$ROLE manifests contain deprecated Kubernetes APIs."
            ;;
        3)
            fail "$ROLE manifests contain APIs removed in $TARGET_VERSION."
            ;;
        4)
            fail "$ROLE manifests contain deprecated APIs with unavailable replacements."
            ;;
        *)
            fail "$ROLE API scan failed with exit code $STATUS."
            ;;
    esac
}

echo "======================================"
echo " ClusterShift API Deprecation Scan"
echo "======================================"

if ! command -v pluto >/dev/null 2>&1; then
    echo "[FAIL] Pluto is not installed or not available in PATH."
    exit 1
fi

echo "Pluto version:"
pluto version

echo
echo "Target Kubernetes version: $TARGET_VERSION"

scan_manifests "SOURCE" "$SOURCE_DIR"
scan_manifests "TARGET" "$TARGET_DIR"

echo
echo "======================================"
echo " API DEPRECATION SCAN SUMMARY"
echo "======================================"

echo "Passed scans : $PASS_COUNT"
echo "Warnings     : $WARN_COUNT"
echo "Failed scans : $FAIL_COUNT"

if [ "$FAIL_COUNT" -gt 0 ]; then
    echo
    echo "API COMPATIBILITY CHECK FAILED"
    exit 1
elif [ "$WARN_COUNT" -gt 0 ]; then
    echo
    echo "API COMPATIBILITY CHECK COMPLETED WITH WARNINGS"
    exit 2
else
    echo
    echo "API COMPATIBILITY CHECK COMPLETED SUCCESSFULLY"
fi
