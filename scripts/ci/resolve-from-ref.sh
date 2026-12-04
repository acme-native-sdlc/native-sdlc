#!/usr/bin/env bash
# Resolves a self-healing FROM_REF for delta deployments:
# 1. Explicit EXPLICIT_FROM_REF (if provided and non-empty)
# 2. Floating environment tag (e.g., refs/tags/env/uat or refs/tags/env/prod)
# 3. Repository root commit (initial scaffold commit with empty force-app/)
set -euo pipefail

ENV_TAG="${ENV_TAG:?ENV_TAG (e.g. env/uat or env/prod) is required}"
EXPLICIT_FROM_REF="${EXPLICIT_FROM_REF:-}"

if [[ -n "${EXPLICIT_FROM_REF}" ]]; then
  echo "${EXPLICIT_FROM_REF}"
  exit 0
fi

if git rev-parse --verify --quiet "refs/tags/${ENV_TAG}" >/dev/null; then
  git rev-parse "refs/tags/${ENV_TAG}"
else
  # First-ever deploy for this environment: diff from initial root commit
  git rev-list --max-parents=0 HEAD | tail -n 1
fi
