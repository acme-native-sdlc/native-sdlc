#!/usr/bin/env bash
# Hybrid Orchestrator: Runs Builder Agent -> Independent QA & Test Agent
# in two strictly separate headless CLI contexts so QA never shares Builder's reasoning.
# Supports AGENT_CLI=agy (default on local Mac) or AGENT_CLI=gemini (portable CI/Linux runner).
set -euo pipefail

ISSUE_NUM="${1:-}"

# Auto-load local .env (gitignored) so ACME_BOT_GH_TOKEN is available for PR creation
if [[ -f ".env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source ".env"
  set +a
fi

if [[ -z "${ISSUE_NUM}" ]]; then
  ISSUE_NUM=$(gh issue list --label ready --state open --limit 1 --json number --jq '.[0].number // empty')
  if [[ -z "${ISSUE_NUM}" ]]; then
    echo "Usage: bash scripts/agents/run-issue-build.sh <github-issue-number> (no open 'ready' issues found)"
    exit 1
  fi
  echo "==> Auto-selected open 'ready' Issue #${ISSUE_NUM}"
fi
AGENT_CLI="${AGENT_CLI:-agy}"
AGY_EFFORT="${AGY_EFFORT:-medium}"
AGY_MODEL="${AGY_MODEL:-}"

run_agent() {
  local prompt="$1"
  if [[ "${AGENT_CLI}" == "agy" ]]; then
    local cmd=(agy --dangerously-skip-permissions --effort "${AGY_EFFORT}")
    if [[ -n "${AGY_MODEL}" ]]; then
      cmd+=(--model "${AGY_MODEL}")
    fi
    cmd+=(-p "${prompt}")
    "${cmd[@]}"
  else
    "${AGENT_CLI}" -y -p "${prompt}"
  fi
}

echo "==> Checking HITL Gate 1 ('ready' label) on Issue #${ISSUE_NUM}..."
ISSUE_JSON=$(gh issue view "${ISSUE_NUM}" --json number,title,labels,state)

node -e '
  const issue = JSON.parse(process.argv[1]);
  if (issue.state !== "OPEN") {
    console.error(`ERROR: Issue #${issue.number} is ${issue.state} (must be OPEN).`);
    process.exit(1);
  }
  const labels = (issue.labels || []).map((l) => l.name);
  if (!labels.includes("ready")) {
    console.error(`ERROR: HITL Gate 1 Violation — Issue #${issue.number} does not have the "ready" label (current labels: ${labels.join(", ") || "none"}).`);
    process.exit(1);
  }
  console.log(`OK: Issue #${issue.number} ("${issue.title}") is approved and labeled ready.`);
' "${ISSUE_JSON}"

echo "==> [1/2] Launching Builder Agent via ${AGENT_CLI} (isolated headless session)..."
run_agent "Read AGENTS.md and .agents/skills/builder/SKILL.md. Implement GitHub Spec Issue #${ISSUE_NUM} in an isolated Scratch Org (feat-${ISSUE_NUM}), verify deployment and Code Analyzer v5 (--severity-threshold 2), commit and push the feat/${ISSUE_NUM}-* branch. Do NOT write Apex/Jest unit tests or open the PR — stop once the branch is pushed so the Independent QA Agent can take over."

echo "==> [2/2] Launching Independent QA & Test Agent via ${AGENT_CLI} (fresh context)..."
GH_TOKEN="${ACME_BOT_GH_TOKEN:-${GH_TOKEN:-}}" \
  run_agent "Read AGENTS.md and .agents/skills/qa-test/SKILL.md. Inspect GitHub Spec Issue #${ISSUE_NUM} and check out the pushed feat/${ISSUE_NUM}-* branch. Design and implement independent Apex unit tests (positive, negative, 200-record bulk, System.runAs security) and LWC Jest tests strictly from the Spec Acceptance Criteria, run all tests in Scratch Org feat-${ISSUE_NUM}, push, and open a Pull Request to main using .github/PULL_REQUEST_TEMPLATE.md."

echo "==> Done: Builder + Independent QA completed for Issue #${ISSUE_NUM}."
