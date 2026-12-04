#!/usr/bin/env bash
# Portable Delta Deployment Script (CI-agnostic)
# 1. Computes delta (if not already present)
# 2. Captures pre-deploy rollback snapshot
# 3. Deploys delta to TARGET_ORG
set -euo pipefail

FROM_REF="${FROM_REF:-HEAD~1}"
TO_REF="${TO_REF:-HEAD}"
DELTA_DIR="${DELTA_DIR:-delta}"
TARGET_ORG="${TARGET_ORG:?TARGET_ORG alias or username is required}"
TEST_LEVEL="${TEST_LEVEL:-RunLocalTests}"
SKIP_SNAPSHOT="${SKIP_SNAPSHOT:-false}"

mkdir -p "${DELTA_DIR}"

if [[ ! -f "${DELTA_DIR}/package/package.xml" ]]; then
  echo "==> Computing metadata delta (${FROM_REF}..${TO_REF})..."
  sf sgd source delta \
    --from "${FROM_REF}" \
    --to "${TO_REF}" \
    --output "${DELTA_DIR}" \
    --generate-delta
fi

PACKAGE_XML="${DELTA_DIR}/package/package.xml"
DESTRUCTIVE_XML="${DELTA_DIR}/destructiveChanges/destructiveChanges.xml"
PRE_DESTRUCTIVE_XML="${DELTA_DIR}/destructiveChanges/destructiveChangesPre.xml"

HAS_CHANGES="false"
if [[ -f "${PACKAGE_XML}" ]] && grep -q "<types>" "${PACKAGE_XML}"; then
  HAS_CHANGES="true"
fi

HAS_DESTRUCTIVE="false"
if [[ -f "${DESTRUCTIVE_XML}" ]] && grep -q "<members>" "${DESTRUCTIVE_XML}"; then
  HAS_DESTRUCTIVE="true"
fi

HAS_PRE_DESTRUCTIVE="false"
if [[ -f "${PRE_DESTRUCTIVE_XML}" ]] && grep -q "<members>" "${PRE_DESTRUCTIVE_XML}"; then
  HAS_PRE_DESTRUCTIVE="true"
fi

if [[ "${HAS_CHANGES}" == "false" && "${HAS_DESTRUCTIVE}" == "false" && "${HAS_PRE_DESTRUCTIVE}" == "false" ]]; then
  echo "==> No Salesforce metadata changes to deploy."
  exit 0
fi

if [[ "${SKIP_SNAPSHOT}" != "true" ]]; then
  DELTA_DIR="${DELTA_DIR}" TARGET_ORG="${TARGET_ORG}" bash "$(dirname "$0")/rollback-snapshot.sh"
fi

CMD=(sf project deploy start --target-org "${TARGET_ORG}" --test-level "${TEST_LEVEL}" --wait 30)

if [[ "${HAS_CHANGES}" == "true" ]]; then
  CMD+=(--manifest "${PACKAGE_XML}")
fi

if [[ "${HAS_DESTRUCTIVE}" == "true" || "${HAS_PRE_DESTRUCTIVE}" == "true" ]]; then
  if [[ "${ALLOW_DESTRUCTIVE_CHANGES:-false}" != "true" ]]; then
    echo "::error::Refusing to deploy destructive changes without ALLOW_DESTRUCTIVE_CHANGES=true."
    exit 1
  fi
  if [[ "${HAS_PRE_DESTRUCTIVE}" == "true" ]]; then
    CMD+=(--pre-destructive-changes "${PRE_DESTRUCTIVE_XML}")
  fi
  if [[ "${HAS_DESTRUCTIVE}" == "true" ]]; then
    CMD+=(--post-destructive-changes "${DESTRUCTIVE_XML}")
  fi
fi

echo "==> Deploying delta to ${TARGET_ORG} (${TEST_LEVEL})..."
"${CMD[@]}"
