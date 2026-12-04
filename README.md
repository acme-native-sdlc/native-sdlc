# Native SDLC — AI-Native Salesforce Practice Template

Vanilla, zero-license, agent-native SDLC & DevOps starter repository for Salesforce implementations.

See [ARCHITECTURE.md](./ARCHITECTURE.md) for the full operating blueprint and [AGENTS.md](./AGENTS.md) for autonomous agent rules.

## Quick Start (Local Setup)

1. **Install prerequisites (Node.js >= 22.20.0, Java 21 LTS for Code Analyzer PMD, GitHub CLI):**
   ```bash
   brew install openjdk@21 gh sf
   brew link --force openjdk@21
   sf plugins install sfdx-git-delta
   sf plugins install @salesforce/plugin-code-analyzer
   sf plugins install sfdmu
   npm install
   npm run skills:sync   # Syncs 20 curated core skills from forcedotcom/sf-skills
   ```
2. **Authenticate your Dev Hub (Scratch Orgs for Builder & QA Agents):**
   ```bash
   sf org login web --set-default-dev-hub --alias devhub
   ```
3. **Configure GitHub Repository Secrets & Variables:**
   - **Secrets:**
     - `GEMINI_API_KEY` — Pay-As-You-Go Tier 1 Google AI Studio key (used by Cloud Review & Docs agents)
     - `SF_UAT_AUTH_URL` — SFDX Auth URL (`sf org display --verbose --json`) for UAT org
     - `SF_PROD_AUTH_URL` — SFDX Auth URL for Production org
     - `SLACK_BOT_TOKEN` *(optional)* — Single Slack App `xoxb-...` Bot Token
   - **Variables:**
     - `SLACK_OPS_CHANNEL` *(optional)* — Channel ID for `#proj-<client>-ops`
     - `SLACK_EXTERNAL_CHANNEL` *(optional)* — Channel ID for `#proj-<client>-external`
   - **Environments:**
     - `uat` — Target for automatic merge deployments from `main`
     - `production` — Configure **Required Reviewers** (HITL Gate 3) so Stage 2 Quick Deploy waits for human sign-off

## Running Autonomous Build + Independent QA on a `ready` Issue
```bash
export GEMINI_API_KEY="..."
export ACME_BOT_GH_TOKEN="..."   # PAT for acme-sdlc-bot (PR author)
bash scripts/agents/run-issue-build.sh <issue-number>
```

## Directory Layout
- `force-app/` — Salesforce DX metadata (Permission Sets only; no Profiles)
- `.agents/skills/` — 5 versioned practice `SKILL.md` playbooks (`spec`, `builder`, `qa-test`, `review-guardrail`, `docs-release`) + 20 synced core Salesforce skills (gitignored via `skills-lock.json`)
- `scripts/ci/` — Portable CI/CD scripts (`check-guardrails.sh`, `resolve-from-ref.sh`, `delta-validate.sh`, `delta-deploy.sh`, `rollback-snapshot.sh`, `slack-notify.sh`)
- `scripts/agents/` — Hybrid agent runners (`run-issue-build.sh`, `review-pr.mjs`, `docs-release.mjs`)
- `.github/workflows/` — GitHub Actions pipelines (`pr-validate.yml`, `deploy-uat.yml`, `deploy-prod.yml`)
- `data/sfdmu/` — Version-controlled SFDMU relational config & seed data plans
- `docs/releases/` — Archived spec contracts & release notes generated on merge
