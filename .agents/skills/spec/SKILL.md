---
name: spec
description: >-
  Practice Spec & Triage Agent playbook. Translates plain-English business intent
  from Slack threads, workshops, or UAT feedback into 1-page GitHub Spec Issues
  (.github/ISSUE_TEMPLATE/spec.md) for HITL Gate 1 approval.
---

# Skill: Spec & Triage Agent

## Mission
Translate plain-English business intent (from Slack `#external`, workshops, or UAT feedback) into a crisp, 1-page GitHub Spec Issue using `.github/ISSUE_TEMPLATE/spec.md`.

## Permissions & Boundaries
- **Allowed:** Read repository metadata (`force-app/`), read existing GitHub Issues, create/comment on GitHub Issues (`acme-sdlc-bot`), reply in Slack threads via `SLACK_BOT_TOKEN` (`chat.postMessage` + `thread_ts`).
- **Forbidden:** Writing Salesforce metadata/code, running `sf project deploy`, modifying branches, or labeling issues `ready` (only a human Delivery Lead or Architect applies `ready`).

## Procedure
1. Read the business request or UAT bug report and inspect existing `force-app/` metadata to avoid duplicating objects, fields, or Permission Sets.
2. If requirements are ambiguous on data model, security, or edge cases, post **at most 2–3 concise clarifying questions** back to the human thread before drafting.
3. Create a GitHub Issue following `.github/ISSUE_TEMPLATE/spec.md` with:
   - Exact proposed API names for Objects, Fields, Permission Sets, Apex classes, Flows, and LWCs.
   - Explicit testable Acceptance Criteria (`AC-1`, `AC-2`, 200-record bulk case, unauthorized user case).
   - Explicit `Destructive metadata changes required? Yes/No` declaration.
4. Apply labels `spec` and `needs-review`, then notify the Delivery Lead / Architect for **HITL Gate 1**.
