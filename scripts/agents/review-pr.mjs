#!/usr/bin/env node
// Cloud Review & Guardrail Agent (runs in GitHub Actions via GITHUB_TOKEN -> github-actions[bot])
// Audits PR diff + linked Spec Issue + Code Analyzer report before HITL Gate 2.

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { generateStructuredJson, githubRequest } from './lib/gemini.mjs';

const apiKey = process.env.GEMINI_API_KEY;
const ghToken = process.env.GITHUB_TOKEN;
const repo = process.env.GITHUB_REPOSITORY; // owner/repo
const prNumber = process.env.PR_NUMBER;
const baseRef = process.env.BASE_REF || 'origin/main';
const model = process.env.GEMINI_MODEL || 'gemini-4-neon';
const thinkingLevel = process.env.GEMINI_THINKING_LEVEL || 'medium';

if (!apiKey) {
    console.log('::notice::GEMINI_API_KEY secret not configured yet. Skipping Review & Guardrail Agent audit.');
    process.exit(0);
}
if (!ghToken || !repo || !prNumber) {
    console.error('Missing GITHUB_TOKEN, GITHUB_REPOSITORY, or PR_NUMBER.');
    process.exit(1);
}

const agentsRules = fs.readFileSync('AGENTS.md', 'utf8');
const reviewSkill = fs.readFileSync('.agents/skills/review-guardrail/SKILL.md', 'utf8');

const prRes = await githubRequest(`/repos/${repo}/pulls/${prNumber}`, { token: ghToken });
if (!prRes.ok) {
    throw new Error(`Failed to fetch PR #${prNumber}: HTTP ${prRes.status}`);
}
const pr = prRes.data;

// Extract linked Spec Issue (#N) from PR body or branch name
let specContext = 'No linked Spec Issue found in PR body.';
const issueMatch =
    (pr.body || '').match(/(?:closes|fixes|resolves|spec)\s+#(\d+)/i) ||
    (pr.body || '').match(/#(\d+)/) ||
    (pr.head?.ref || '').match(/^(?:feat|fix)\/(\d+)-/);

if (issueMatch) {
    const issueNum = issueMatch[1];
    const issueRes = await githubRequest(`/repos/${repo}/issues/${issueNum}`, { token: ghToken });
    if (issueRes.ok) {
        specContext = `Issue #${issueNum}: ${issueRes.data.title}\nLabels: ${(issueRes.data.labels || []).map((l) => l.name).join(', ')}\n\n${issueRes.data.body || ''}`;
    }
}

let diff = execFileSync('git', ['diff', `${baseRef}...HEAD`], {
    encoding: 'utf8',
    maxBuffer: 10 * 1024 * 1024,
});
if (diff.length > 120_000) {
    diff = `${diff.slice(0, 120_000)}\n\n[...diff truncated at 120KB...]`;
}

let analyzerSummary = 'No Code Analyzer JSON report artifact found.';
if (fs.existsSync('reports/code-analyzer.json')) {
    try {
        const ca = JSON.parse(fs.readFileSync('reports/code-analyzer.json', 'utf8'));
        const violations = ca.violations || [];
        analyzerSummary = `Total violations: ${violations.length}\n` +
            violations
                .slice(0, 25)
                .map((v) => `- [Sev ${v.severity}] ${v.engine}:${v.rule} in ${v.locations?.[0]?.file || 'unknown'}:${v.locations?.[0]?.startLine || '?'} — ${v.message}`)
                .join('\n');
    } catch (err) {
        analyzerSummary = `Could not parse reports/code-analyzer.json: ${err.message}`;
    }
}

const schema = {
    type: 'OBJECT',
    properties: {
        verdict: { type: 'STRING', enum: ['APPROVE', 'REQUEST_CHANGES', 'COMMENT'] },
        riskLevel: { type: 'STRING', enum: ['Low', 'Medium', 'High', 'Critical'] },
        specFidelity: { type: 'STRING' },
        guardrailsCheck: { type: 'STRING' },
        testAudit: { type: 'STRING' },
        findings: {
            type: 'ARRAY',
            items: {
                type: 'OBJECT',
                properties: {
                    severity: { type: 'STRING' },
                    file: { type: 'STRING' },
                    line: { type: 'INTEGER' },
                    detail: { type: 'STRING' },
                },
                required: ['severity', 'file', 'detail'],
            },
        },
        architectSummary: { type: 'STRING' },
    },
    required: ['verdict', 'riskLevel', 'specFidelity', 'guardrailsCheck', 'testAudit', 'findings', 'architectSummary'],
};

const review = await generateStructuredJson({
    apiKey,
    model,
    thinkingLevel,
    systemInstruction: `${agentsRules}\n\n${reviewSkill}`,
    prompt: [
        `## Pull Request #${prNumber}: ${pr.title}`,
        `Author: @${pr.user?.login} | Branch: ${pr.head?.ref} -> ${pr.base?.ref}`,
        `Labels: ${(pr.labels || []).map((l) => l.name).join(', ') || 'none'}`,
        `\n### PR Description\n${pr.body || '(empty)'}`,
        `\n### Linked Spec Issue\n${specContext}`,
        `\n### Salesforce Code Analyzer v5 Summary\n${analyzerSummary}`,
        `\n### Git Diff\n\`\`\`diff\n${diff}\n\`\`\``,
    ].join('\n'),
    responseSchema: schema,
});

const badge =
    review.verdict === 'APPROVE'
        ? 'PASS (Ready for HITL Gate 2)'
        : review.verdict === 'REQUEST_CHANGES'
          ? 'CHANGES REQUESTED'
          : 'AUDIT COMMENT';

const findingsMd =
    review.findings.length === 0
        ? '- None — zero security, governor-limit, or anti-gaming issues identified.'
        : review.findings
              .map((f) => `- **[${f.severity}]** \`${f.file}${f.line ? `:${f.line}` : ''}\` — ${f.detail}`)
              .join('\n');

const bodyMd = [
    `## Review & Guardrail Agent — ${badge}`,
    `**Risk Level:** \`${review.riskLevel}\` | **Model:** \`${model}\``,
    '',
    `- **Spec Fidelity:** ${review.specFidelity}`,
    `- **No-Gearset Guardrails:** ${review.guardrailsCheck}`,
    `- **Anti-Gaming Test Audit:** ${review.testAudit}`,
    '',
    '### Findings',
    findingsMd,
    '',
    `### Notes for Human Architect (HITL Gate 2)\n${review.architectSummary}`,
].join('\n');

let postRes = await githubRequest(`/repos/${repo}/pulls/${prNumber}/reviews`, {
    token: ghToken,
    method: 'POST',
    body: { event: review.verdict, body: bodyMd },
});

// Fallback to COMMENT if GitHub blocks APPROVE/REQUEST_CHANGES (e.g. repo policy or self-review)
if (!postRes.ok && review.verdict !== 'COMMENT') {
    console.warn(`GitHub review event ${review.verdict} returned HTTP ${postRes.status}; falling back to COMMENT.`);
    postRes = await githubRequest(`/repos/${repo}/pulls/${prNumber}/reviews`, {
        token: ghToken,
        method: 'POST',
        body: { event: 'COMMENT', body: bodyMd },
    });
}

if (!postRes.ok) {
    throw new Error(`Failed to post PR review: HTTP ${postRes.status} ${JSON.stringify(postRes.data)}`);
}

console.log(`OK: Posted Review & Guardrail Agent ${review.verdict} review on PR #${prNumber}.`);
if (review.verdict === 'REQUEST_CHANGES') {
    process.exitCode = 1;
}
