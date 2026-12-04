#!/usr/bin/env bash
# Portable CI Guardrail Check ("No-Gearset" Rules)
# 1. Hard-block any edits to Salesforce Profiles (Permission Sets only).
# 2. Flag & block non-empty destructiveChanges unless explicitly approved.
set -euo pipefail

FROM_REF="${FROM_REF:-origin/main}"
TO_REF="${TO_REF:-HEAD}"
DELTA_DIR="${DELTA_DIR:-delta}"
ALLOW_DESTRUCTIVE="${ALLOW_DESTRUCTIVE_CHANGES:-false}"

echo "==> Running guardrails: ${FROM_REF}..${TO_REF}"

# 1. Ban Profile XML edits
PROFILE_CHANGES=$(git diff --name-only "${FROM_REF}...${TO_REF}" -- '*.profile-meta.xml' || true)
if [[ -n "${PROFILE_CHANGES}" ]]; then
  echo "::error::GUARDRAIL VIOLATION — Profile edits are banned. Use modular Permission Sets / Permission Set Groups instead."
  echo "Offending files:"
  echo "${PROFILE_CHANGES}"
  exit 1
fi
echo "OK: No Profile metadata edits detected."

# 2. Generate delta if not already present and inspect destructive changes
mkdir -p "${DELTA_DIR}"
if [[ ! -f "${DELTA_DIR}/package/package.xml" ]]; then
  echo "==> Generating delta via sfdx-git-delta..."
  sf sgd source delta \
    --from "${FROM_REF}" \
    --to "${TO_REF}" \
    --output "${DELTA_DIR}" \
    --generate-delta
fi

DESTRUCTIVE_FILE="${DELTA_DIR}/destructiveChanges/destructiveChanges.xml"
PRE_DESTRUCTIVE_FILE="${DELTA_DIR}/destructiveChanges/destructiveChangesPre.xml"
HAS_DESTRUCTIVE="false"

if [[ -f "${DESTRUCTIVE_FILE}" ]] && grep -q "<members>" "${DESTRUCTIVE_FILE}"; then
  HAS_DESTRUCTIVE="true"
  echo "::warning::Post-destructive metadata changes detected in ${DESTRUCTIVE_FILE}:"
  cat "${DESTRUCTIVE_FILE}"
fi

if [[ -f "${PRE_DESTRUCTIVE_FILE}" ]] && grep -q "<members>" "${PRE_DESTRUCTIVE_FILE}"; then
  HAS_DESTRUCTIVE="true"
  echo "::warning::Pre-destructive metadata changes detected in ${PRE_DESTRUCTIVE_FILE}:"
  cat "${PRE_DESTRUCTIVE_FILE}"
fi

if [[ "${HAS_DESTRUCTIVE}" == "true" ]]; then
  if [[ "${ALLOW_DESTRUCTIVE}" != "true" ]]; then
    echo "::error::GUARDRAIL VIOLATION — Destructive changes require explicit human approval (add PR label 'destructive-approved' or set ALLOW_DESTRUCTIVE_CHANGES=true)."
    exit 1
  fi
  echo "OK: Destructive changes explicitly approved."
else
  echo "OK: No destructive metadata changes detected."
fi
