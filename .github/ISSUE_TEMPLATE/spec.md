---
name: Feature / Change Spec (1-Page Contract)
about: Technical specification compiled by the Spec Agent from business intent
title: "[SPEC] "
labels: ["spec", "needs-review"]
assignees: ""
---

## 1. Business Intent & Source
- **Requested by:** *(Stakeholder / Slack thread link)*
- **Business outcome:** *(1–2 sentences in plain English)*
- **Prototype verified?** *(Yes + Scratch Org / Screenshot, or N/A)*

## 2. Metadata & Architecture Impact
- **Objects / Fields:** *(Exact API names, types, defaults)*
- **Security (Permission Sets ONLY — no Profiles):** *(Permission Set / PSG API names + CRUD/FLS)*
- **Automation (Flow / Apex):** *(Trigger/Handler/Service/Flow names + bulkification requirements)*
- **UI (LWC / FlexiPage):** *(Component names + placement)*
- **Config / Seed Data (SFDMU):** *(Any `data/sfdmu/` updates)*

## 3. Acceptance Criteria (Testable Contract)
- [ ] **AC-1:** Given ..., when ..., then ...
- [ ] **AC-2:** Given ..., when ..., then ...
- [ ] **Edge Case / Bulk (200 records):** ...
- [ ] **Security / Negative Case (unauthorized user):** ...

## 4. Non-Goals & Constraints
- Explicit out-of-scope items:
- Destructive metadata changes required? *(No / Yes — requires `destructive-approved` label)*

---
**HITL Gate 1:** Architect / Delivery Lead reviews this 1-page spec and adds the `ready` label to authorize autonomous build.
