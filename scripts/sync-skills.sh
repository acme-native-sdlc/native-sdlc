#!/usr/bin/env bash
# Syncs the curated vanilla Salesforce platform skills from forcedotcom/sf-skills.
# Keeps agent skill-index budgets lean while covering Apex, Flow, LWC, SOQL,
# Objects/Fields/CMDTs/PermSets, Code Analyzer v5, Data, and Scratch Orgs.
set -euo pipefail

CORE_SKILLS=(
  platform-apex-generate
  platform-apex-test-generate
  platform-apex-test-run
  platform-custom-object-generate
  platform-custom-field-generate
  platform-custom-metadata-type-generate
  platform-permission-set-generate
  platform-validation-rule-generate
  platform-flexipage-generate
  platform-metadata-api-context-get
  platform-metadata-deploy
  platform-metadata-retrieve
  platform-soql-query
  platform-data-manage
  automation-flow-generate
  experience-lwc-generate
  dx-code-analyzer-run
  dx-code-analyzer-configure
  dx-org-manage
  dx-org-permission-set-assign
)

SKILL_FLAGS=()
for s in "${CORE_SKILLS[@]}"; do
  SKILL_FLAGS+=(--skill "${s}")
done

npx -y skills add forcedotcom/sf-skills "${SKILL_FLAGS[@]}" -y
