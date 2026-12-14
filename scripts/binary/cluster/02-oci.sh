#!/usr/bin/env bash
# OCI operations: push to $OCI_REGISTRY, install from OCI, install by digest.
# Push works without a cluster. Install requires a live cluster.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../common.sh"

echo ""
echo "=== 02: OCI OPERATIONS (CLUSTER) ==="
echo ""

CHART_NAME="oci-test-chart"
OCI_REPO="${OCI_REGISTRY}/helm-prerelease-$$"

if ! oci_registry_reachable; then
    skip_or_fail "$OCI_REGISTRY_REQUIRED" "Push chart to OCI" \
        "registry ${OCI_REGISTRY} unreachable (${OCI_SCHEME}://${OCI_REGISTRY}/v2/)"
    for check in "Install from OCI" "Install from OCI by digest"; do
        if has_cluster; then
            skip_or_fail "$OCI_REGISTRY_REQUIRED" "$check" "registry ${OCI_REGISTRY} unreachable"
        else
            skip "$check" "no cluster available"
        fi
    done
    summary
    exit $?
fi

rm -rf "$CHART_NAME" "${CHART_NAME}-0.1.0.tgz"
run_cmd "$HELM_BIN" create "$CHART_NAME"
run_cmd "$HELM_BIN" package "$CHART_NAME"

# ---------------------------------------------------------------------------
# Push chart to OCI
# ---------------------------------------------------------------------------
push_output="$("$HELM_BIN" push "${CHART_NAME}-0.1.0.tgz" "oci://${OCI_REPO}" ${OCI_PLAIN_HTTP_FLAG} 2>&1)" || true
log_captured "$HELM_BIN push ${CHART_NAME}-0.1.0.tgz oci://${OCI_REPO} ${OCI_PLAIN_HTTP_FLAG}" "$push_output"
if echo "$push_output" | grep -q "Pushed:" && echo "$push_output" | grep -q "Digest:"; then
    OCI_DIGEST="$(echo "$push_output" | grep "Digest:" | awk '{print $2}')"
    pass "Push chart to OCI"
else
    fail "Push chart to OCI" "$push_output"
    rm -rf "$CHART_NAME" "${CHART_NAME}-0.1.0.tgz"
    summary
    exit 1
fi

# ---------------------------------------------------------------------------
# Install from OCI (cluster required)
# ---------------------------------------------------------------------------
if has_cluster; then
    RELEASE_OCI="oci-install-$$"
    install_output="$("$HELM_BIN" install "$RELEASE_OCI" "oci://${OCI_REPO}/${CHART_NAME}" --version 0.1.0 --wait --timeout 5m ${OCI_PLAIN_HTTP_FLAG} 2>&1)" || true
    log_captured "$HELM_BIN install $RELEASE_OCI oci://${OCI_REPO}/${CHART_NAME} --version 0.1.0 --wait --timeout 5m ${OCI_PLAIN_HTTP_FLAG}" "$install_output"
    if echo "$install_output" | grep -qi "STATUS: deployed"; then
        pass "Install from OCI"
    else
        fail "Install from OCI" "$install_output"
    fi
    run_cmd "$HELM_BIN" uninstall "$RELEASE_OCI" || true
else
    skip "Install from OCI" "no cluster available"
fi

# ---------------------------------------------------------------------------
# Install by digest (cluster required)
# ---------------------------------------------------------------------------
if has_cluster; then
    RELEASE_DIGEST="oci-digest-$$"
    install_output="$("$HELM_BIN" install "$RELEASE_DIGEST" "oci://${OCI_REPO}/${CHART_NAME}@${OCI_DIGEST}" --wait --timeout 5m ${OCI_PLAIN_HTTP_FLAG} 2>&1)" || true
    log_captured "$HELM_BIN install $RELEASE_DIGEST oci://${OCI_REPO}/${CHART_NAME}@${OCI_DIGEST} --wait --timeout 5m ${OCI_PLAIN_HTTP_FLAG}" "$install_output"
    if echo "$install_output" | grep -qi "STATUS: deployed"; then
        pass "Install from OCI by digest"
    else
        fail "Install from OCI by digest" "$install_output"
    fi
    run_cmd "$HELM_BIN" uninstall "$RELEASE_DIGEST" || true
else
    skip "Install from OCI by digest" "no cluster available"
fi

# ---------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------
rm -rf "$CHART_NAME" "${CHART_NAME}-0.1.0.tgz"

summary
