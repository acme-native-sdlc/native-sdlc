#!/usr/bin/env bash
# Portable Delta Validation Script (CI-agnostic)
# Computes Git delta via sfdx-git-delta and validates deployment against TARGET_ORG.
# If OUTPUT_JOB_ID_FILE is set, writes the validated 0Af... Job ID for Quick Deploy.
set -euo pipefail

FROM_REF="${FROM_REF:-origin/main}"
TO_REF="${TO_REF:-HEAD}"
DELTA_DIR="${DELTA_DIR:-delta}"
TARGET_ORG="${TARGET_ORG:?TARGET_ORG alias or username is required}"
TEST_LEVEL="${TEST_LEVEL:-RunLocalTests}"
OUTPUT_JOB_ID_FILE="${OUTPUT_JOB_ID_FILE:-}"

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
  echo "==> No Salesforce metadata changes in delta. Skipping org validation."
  if [[ -n "${OUTPUT_JOB_ID_FILE}" ]]; then
    echo -n "" > "${OUTPUT_JOB_ID_FILE}"
  fi
  exit 0
fi

CMD=(sf project deploy validate --target-org "${TARGET_ORG}" --test-level "${TEST_LEVEL}" --wait 30 --json)

if [[ "${HAS_CHANGES}" == "true" ]]; then
  CMD+=(--manifest "${PACKAGE_XML}")
fi

if [[ "${ALLOW_DESTRUCTIVE_CHANGES:-false}" == "true" ]]; then
  if [[ "${HAS_PRE_DESTRUCTIVE}" == "true" ]]; then
    CMD+=(--pre-destructive-changes "${PRE_DESTRUCTIVE_XML}")
  fi
  if [[ "${HAS_DESTRUCTIVE}" == "true" ]]; then
    CMD+=(--post-destructive-changes "${DESTRUCTIVE_XML}")
  fi
fi

echo "==> Validating delta against ${TARGET_ORG} (${TEST_LEVEL})..."
JSON_OUT=$(mktemp)
set +e
"${CMD[@]}" > "${JSON_OUT}"
EXIT_CODE=$?
set -e

node -e '
  const fs = require("fs");
  const raw = fs.readFileSync(process.argv[1], "utf8");
  const outFile = process.argv[2];
  try {
    const parsed = JSON.parse(raw);
    const res = parsed.result || {};
    console.log(`Validation status: ${res.status || parsed.status} (Job ID: ${res.id || "n/a"})`);
    if (res.numberComponentsTotal !== undefined) {
      console.log(`Components: ${res.numberComponentsDeployed || 0}/${res.numberComponentsTotal} validated, errors: ${res.numberComponentErrors || 0}`);
    }
    if (res.numberTestsTotal !== undefined) {
      console.log(`Apex tests: ${res.numberTestsCompleted || 0}/${res.numberTestsTotal} passed, errors: ${res.numberTestErrors || 0}`);
    }
    if (res.details?.componentFailures) {
      const failures = Array.isArray(res.details.componentFailures) ? res.details.componentFailures : [res.details.componentFailures];
      for (const f of failures) {
        console.error(`  [Component Failure] ${f.fullName || f.fileName}: ${f.problem}`);
      }
    }
    if (res.details?.runTestResult?.failures) {
      const failures = Array.isArray(res.details.runTestResult.failures) ? res.details.runTestResult.failures : [res.details.runTestResult.failures];
      for (const t of failures) {
        console.error(`  [Test Failure] ${t.name}.${t.methodName}: ${t.message}`);
      }
    }
    if (outFile && res.id) {
      fs.writeFileSync(outFile, String(res.id).trim(), "utf8");
    }
  } catch {
    console.log(raw);
  }
' "${JSON_OUT}" "${OUTPUT_JOB_ID_FILE}"

rm -f "${JSON_OUT}"
exit "${EXIT_CODE}"
