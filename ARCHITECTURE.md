# AI-Native Salesforce Practice: Canonical SDLC & Operating Architecture

## 1. Core Philosophy
* **Frontstage: Intent-Based.** Business stakeholders interact in plain English (via Slack / workshops), react to rapid scratch-org prototypes, and sign off on working outcomes—never 40-page BRDs.
* **Backstage: Spec-Based.** AI agents never guess Salesforce architecture. Business intent is silently compiled into tight, 1-page GitHub Issues (objects, fields, Permission Sets, acceptance criteria) that govern all code generation and satisfy Client IT Guardians.
* **Zero-License, Agent-Native Vanilla Stack.** Skip proprietary SaaS DevOps wrappers (Gearset, Copado, DevOps Center) by default. Standardize on GitHub, `sf` CLI, and open-source plugins invoked through portable repo-local scripts so the delivery engine drops cleanly into a client's GitLab, Azure DevOps, or commercial release tool when required.
* **Git Is the System of Record; Chat Is the UX Layer.** Slack (or MS Teams) handles human notifications, UAT intake, and approval routing. Decisions only take effect once recorded in GitHub Issues/PRs. Agents **never** coordinate with each other over Slack.

---

## 2. Canonical Technical Stack (Vanilla Default)

| Layer | Vanilla Default | Role & Portability Seam |
| :--- | :--- | :--- |
| **Work & Specs** | GitHub Issues (`.github/ISSUE_TEMPLATE/spec.md`) + `docs/releases/` archive | 1-page technical contract labeled `ready` before build; archived to `docs/releases/` on merge so specs travel with Git. |
| **Source Control** | GitHub Organization — **Trunk-Based Development** | Short-lived feature branches -> PR -> `main`. Floating `env/uat` and `env/prod` Git tags make delta baselines self-healing. |
| **Execution Engine** | **`sf` CLI v2** + curated **`forcedotcom/sf-skills`** + repo-local **`SKILL.md`** playbooks | Two-layer skill backbone: 20 curated official Salesforce platform skills (`scripts/sync-skills.sh`) underneath our 5 practice playbooks (`.agents/skills/`). |
| **Agent Runtime** | **Hybrid Split:** Cloud single-pass (`scripts/agents/*.mjs` via Gemini API) + Headless CLI (`scripts/agents/run-issue-build.sh`) | Review & Docs agents run zero-dependency in GitHub Actions (`gemini-2.5-pro` / `gemini-2.5-flash`); Spec runs in `tools/slack-adapter/`; Builder & QA run in separate headless CLI sessions. |
| **Delta Deployments** | **`sfdx-git-delta` (`sgd`)** | Computes exact metadata deltas (`package.xml` + `destructiveChangesPre/Post.xml`) from `env/*` tags. |
| **Quality & Security Gate** | **Salesforce Code Analyzer v5** (`@salesforce/plugin-code-analyzer`) | Unified PMD 7 (Java 21), ESLint v9 (LWC/JS), Flow Scanner, RetireJS, and Regex rulesets (`--severity-threshold 2`). Emits SARIF to GitHub Security. |
| **Unit Testing** | **Apex Tests** + **LWC Jest** (`@salesforce/sfdx-lwc-jest`) | Authored in a separate fresh context by the Independent QA & Test Agent (prevents coverage-gaming). |
| **Config & Seed Data** | **SFDMU** (`sfdmu`) | Version-controlled JSON plans (`data/sfdmu/`) for relational config and synthetic scratch-org test data. |
| **Sandboxing & Auth** | Ephemeral **Scratch Orgs**; SFDX Auth URL (PoC) / **OAuth 2.0 JWT Bearer** (Enterprise) | Isolated per-feature build/test orgs; CI secrets isolated from autonomous build agents. |
| **CI/CD Orchestrator** | **GitHub Actions** | Thin YAML wrappers calling portable scripts in `scripts/ci/`. Two-stage Production Quick Deploy (`validate` -> HITL `production` Environment -> `deploy quick`). |
| **Multiplayer Comms** | **Single Slack App (`SLACK_BOT_TOKEN`)** | Socket Mode for `tools/slack-adapter/` + `chat.postMessage` (`scripts/ci/slack-notify.sh`) across `#external`, `#internal`, and `#ops` with native `thread_ts` support. |

---

## 3. Day-One Guardrails (The "No-Gearset" Rules)

1. **Permission Sets Only:** CI hard-fails any PR touching `*.profile-meta.xml`. All new access lives in modular Permission Sets and Permission Set Groups.
2. **Pre-Deploy Rollback Snapshots:** Before every UAT/Production deploy, CI runs `scripts/ci/rollback-snapshot.sh` (`sf project retrieve` against the exact delta `package.xml`) and uploads the pre-change metadata as a GitHub Actions build artifact.
3. **Human Gate on Deletions:** CI flags and blocks auto-merge whenever `sfdx-git-delta` generates non-empty pre- or post-destructive changes unless `destructive-approved` is explicitly applied.
4. **Credential Isolation, Distinct Bot Identities & Hard HITL Gates:**
   * Autonomous build/QA agents only hold Scratch Org credentials—never UAT or Production.
   * PRs opened by the Builder/QA bot (`acme-sdlc-bot`) are audited in GitHub Actions by `github-actions[bot]` so PR author and PR reviewer identities never collide.
   * Humans own three explicit gates:
     * **Gate 1 (Scope):** Spec Issue reviewed and labeled `ready`.
     * **Gate 2 (Technical):** PR reviewed and merged to `main` after CI + Review Agent pass.
     * **Gate 3 (Release):** Manual approval on the GitHub `production` Environment after Stage 1 Pre-Validation & Snapshot complete, triggering a ~5-second Quick Deploy.

---

## 4. Multiplayer Roster (Humans + Agents)

### Human Pod (3–4 Senior Roles; 3 Mock Personas for PoC)
* **Customer Sponsor / UAT Tester (`Elena`):** Interacts in `#proj-<client>-external` and UAT org only. Never touches GitHub.
* **Functional / Delivery Lead (`Sam`):** Runs workshops, manages `#external` alignment, promotes triaged issues to `ready` (Gate 1).
* **Pod Lead / Technical Architect (`Marcus`):** Owns data model, security/PermSet design, `SKILL.md` guardrails, PR merge (Gate 2), and Production release approval (Gate 3).

### Specialized Agent Roster (5 Roles)
1. **Spec & Triage Agent (`.agents/skills/spec/SKILL.md`):** Runs via `tools/slack-adapter/`, reads repo metadata, compiles 1-page GitHub Spec Issues (`acme-sdlc-bot`), and replies in the customer Slack thread.
2. **Builder Agent (`.agents/skills/builder/SKILL.md`):** Invoked via `scripts/agents/run-issue-build.sh` on `ready` Issues; cuts a feature branch, builds in an isolated Scratch Org, passes Code Analyzer v5, and pushes the branch.
3. **QA & Test Agent (`.agents/skills/qa-test/SKILL.md`):** Invoked in a **fresh headless session** after Builder; writes independent positive/negative/200-bulk/security Apex tests + LWC Jest tests from the Spec, executes in the Scratch Org, and opens the PR (`acme-sdlc-bot`).
4. **Review & Guardrail Agent (`.agents/skills/review-guardrail/SKILL.md`):** Runs automatically in GitHub Actions (`scripts/agents/review-pr.mjs` as `github-actions[bot]`) alongside Code Analyzer v5 to post a structured adversarial review before Gate 2.
5. **Docs & Release Agent (`.agents/skills/docs-release/SKILL.md`):** Runs automatically in GitHub Actions (`scripts/agents/docs-release.mjs`) on merge to `main`; archives finalized Spec + PR summary into `docs/releases/` (`[skip ci]`) and posts plain-English UAT notes to `#external`.

---

## 5. End-to-End Delivery Loop

1. **Intent In:** Customer posts a business need or UAT bug in `#proj-<client>-external`.
2. **Prototype First (If Ambiguous):** Engineer + Builder Agent spin up a throwaway scratch org so the customer reacts to a live screen.
3. **Silent Spec Compilation:** Spec Agent inspects repo metadata, drafts a 1-page GitHub Issue, and replies in the Slack thread.
4. **HITL Gate 1:** Delivery Lead / Architect approves the Issue and adds label `ready`.
5. **Autonomous Build & Independent QA:** `scripts/agents/run-issue-build.sh <issue>` runs Builder Agent and Independent QA Agent in separate contexts, opening a PR as `acme-sdlc-bot`.
6. **Automated CI + Cloud Review Gate:** GitHub Actions runs `check-guardrails.sh` -> ESLint & LWC Jest -> Code Analyzer v5 (SARIF) -> Cloud Review Agent (`github-actions[bot]`) -> optional UAT `delta-validate.sh` (`ready-for-ci` label).
7. **HITL Gate 2 -> UAT:** Architect merges PR to `main` -> CI resolves `env/uat` tag, captures rollback snapshot, deploys delta to UAT, advances `env/uat`, and Docs Agent archives `docs/releases/` + posts UAT summary to `#external`.
8. **HITL Gate 3 -> Production:** `deploy-prod.yml` runs Stage 1 (`validate-production` + 90-day rollback snapshot + pings `#ops`) -> pauses at `production` Environment -> Architect clicks Approve -> Stage 2 executes `sf project deploy quick` (~5s), advances `env/prod` + `release-*` tag, and announces live release in `#external`.
