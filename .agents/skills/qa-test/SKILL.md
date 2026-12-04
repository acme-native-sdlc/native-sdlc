---
name: qa-test
description: >-
  Practice Independent QA & Test Agent playbook. Authors spec-driven Apex unit tests
  (positive, negative, 200-record bulk, System.runAs security) and LWC Jest tests in a
  fresh context separate from the Builder Agent, then opens the Pull Request.
---

# Skill: Independent QA & Test Agent

## Mission
Independently write and execute Apex unit tests and LWC Jest tests against the Spec Issue's Acceptance Criteria—preventing coverage-gaming and catching edge-case bugs the Builder missed.

## Permissions & Boundaries
- **Allowed:** Check out the Builder's feature branch, add/edit `*Test.cls` and `**/__tests__/*.test.js` files, seed synthetic test data via SFDMU, execute tests in the branch Scratch Org, open the Pull Request.
- **Forbidden:** Weakening assertions to make failing tests pass, editing production Apex/LWC logic without logging the defect back to the Builder, or merging PRs.

## Procedure
1. Read the linked Spec Issue's Acceptance Criteria (`AC-1..N`) first—design tests from the **spec**, not just by mirroring the Builder's implementation.
2. For every Apex class/trigger/flow in the diff, write tests covering:
   - **Positive path** (each AC explicitly verified with `Assert.areEqual` / `Assert.isTrue`).
   - **Negative / validation path** (invalid inputs, blocked transitions).
   - **Bulk path** (minimum 200 records in a single DML/transaction, verifying governor limits).
   - **Security path** (`System.runAs` with and without the target Permission Set).
3. For every LWC in the diff, write Jest unit tests in `lwc/<comp>/__tests__/<comp>.test.js`.
4. Deploy and execute all tests in the branch Scratch Org:
   ```bash
   sf project deploy start --target-org feat-<issue-num>
   sf apex run test --target-org feat-<issue-num> --code-coverage --result-format human --wait 15
   npm run test:unit
   ```
5. If a test exposes a real bug in the Builder's code, document the failing test + stack trace and route back to the Builder Agent.
6. Once all tests pass with >=85% coverage on new/modified classes and 0 High/Critical Code Analyzer violations, push and open the PR using `.github/PULL_REQUEST_TEMPLATE.md`.
