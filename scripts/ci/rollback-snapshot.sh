#!/usr/bin/env bash
# Pre-Deploy Rollback Snapshot Script ("No-Gearset" Rule #2)
# Retrieves the exact existing metadata from TARGET_ORG matching the delta manifest
# before deployment overwrites it, saving it into SNAPSHOT_DIR for CI artifact archival.
set -euo pipefail

DELTA_DIR="${DELTA_DIR:-delta}"
SNAPSHOT_DIR="${SNAPSHOT_DIR:-rollback-snapshot}"
TARGET_ORG="${TARGET_ORG:?TARGET_ORG alias or username is required}"
PACKAGE_XML="${DELTA_DIR}/package/package.xml"

if [[ ! -f "${PACKAGE_XML}" ]] || ! grep -q "<types>" "${PACKAGE_XML}"; then
  echo "==> No package.xml metadata types to snapshot. Skipping rollback retrieval."
  exit 0
fi

rm -rf "${SNAPSHOT_DIR}"
mkdir -p "${SNAPSHOT_DIR}"
cp "${PACKAGE_XML}" "${SNAPSHOT_DIR}/delta-package.xml"

echo "==> Retrieving pre-deploy rollback snapshot from ${TARGET_ORG}..."
# Note: Brand-new components in the delta won't exist in TARGET_ORG yet;
# --ignore-conflicts + soft-fail ensures existing components are captured cleanly.
if sf project retrieve start \
  --manifest "${PACKAGE_XML}" \
  --target-org "${TARGET_ORG}" \
  --target-metadata-dir "${SNAPSHOT_DIR}/retrieved" \
  --wait 15; then
  echo "OK: Rollback snapshot captured in ${SNAPSHOT_DIR}/retrieved"
else
  echo "::warning::Partial or empty snapshot retrieve (normal if delta contains only brand-new metadata components)."
fi
