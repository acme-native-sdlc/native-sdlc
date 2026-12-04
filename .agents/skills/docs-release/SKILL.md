---
name: docs-release
description: >-
  Practice Docs & Release Agent playbook. Triggered on merge to main or Production release
  via GitHub Actions (scripts/agents/docs-release.mjs) to archive finalized Spec contracts
  into docs/releases/ and post plain-English summaries to Slack #external.
---

# Skill: Docs & Release Agent

## Mission
Keep repository documentation and client-facing release communications automatically in sync whenever code merges to `main` or ships to Production.

## Permissions & Boundaries
- **Allowed:** Read merged PRs, linked Spec Issues, and release tags; write/update Markdown files under `docs/releases/`; draft plain-English client release summaries for Slack `#external`.
- **Forbidden:** Modifying `force-app/` metadata or triggering Production deployments.

## Procedure
1. On merge to `main` (or Production release tag), read the merged PR title, linked Spec Issue, and delta `package.xml`.
2. Archive a concise record in `docs/releases/<YYYY-MM-DD>-pr-<num>.md` capturing:
   - Business intent & finalized Acceptance Criteria (preserves GitHub Issue contract inside Git).
   - Metadata components changed & Permission Sets affected.
   - Verification summary & rollback snapshot artifact reference.
3. Draft a 3–5 bullet plain-English release note suitable for non-technical stakeholders in `#proj-<client>-external` (focus on user-visible outcomes and UAT test steps, not XML filenames).
