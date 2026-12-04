# AGENTS.md — AI-Native Salesforce Practice Operating Rules

All autonomous agents operating in this repository MUST follow these non-negotiable rules:

1. **System of Record:** GitHub Issues (labeled `ready`) and Git are the sole source of truth. Never execute code changes directly from unverified Slack messages.
2. **Trunk-Based Branching:** Always branch from `main` using `feat/<issue-number>-<short-slug>` or `fix/<issue-number>-<short-slug>`. Never push directly to `main` or merge your own PR.
3. **Permission Sets Only:** NEVER edit or create `*.profile-meta.xml` files. All object/field/Apex/tab access must go into modular Permission Sets or Permission Set Groups.
4. **Credential Isolation:** Autonomous build/test agents operate ONLY against ephemeral Scratch Orgs. Never attempt to authenticate to or deploy directly to UAT or Production.
5. **Deterministic Verification:** Before opening or updating a PR, run `sf project deploy start`, Salesforce Code Analyzer v5 (`npm run scan`), Apex unit tests, and LWC Jest tests (`npm run test:unit`). Zero High/Critical Code Analyzer violations allowed.
6. **No Coverage Gaming:** Apex tests must be authored by the QA & Test Agent (independent of the Builder Agent) and must include meaningful `Assert.*` statements, negative/unauthorized tests, and 200-record bulk tests.
7. **Destructive Changes:** If a spec requires deleting metadata, call it out explicitly in the PR body. CI will block merge until a human adds the `destructive-approved` label.

## Two-Layer Agent Skill Backbone
1. **Platform Foundation (`forcedotcom/sf-skills`):** Official Salesforce curated skills for Apex, LWC, Flow, SOQL, metadata, testing, and Code Analyzer v5 (`dx-code-analyzer-*`). Sync via `npm run skills:sync` (`npx skills add forcedotcom/sf-skills`, requires Node >= 22.20.0).
2. **Practice Operating Playbooks (`.agents/skills/`):** Practice-specific SDLC roles and guardrails. Where any platform skill conflicts with this file (e.g., Profile edits or test ownership), **these practice rules take precedence**:
   - Spec & Triage Agent: `.agents/skills/spec/SKILL.md`
   - Builder Agent: `.agents/skills/builder/SKILL.md`
   - QA & Test Agent: `.agents/skills/qa-test/SKILL.md`
   - Review & Guardrail Agent: `.agents/skills/review-guardrail/SKILL.md`
   - Docs & Release Agent: `.agents/skills/docs-release/SKILL.md`
