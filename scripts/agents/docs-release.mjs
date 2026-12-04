#!/usr/bin/env node
// Cloud Docs & Release Agent (runs on merge to main in deploy-uat.yml)
// 1. Archives finalized Spec Issue + PR summary into docs/releases/<YYYY-MM-DD>-pr-<num>.md
// 2. Posts plain-English UAT release summary to #external and status to #ops via SLACK_BOT_TOKEN.

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { generateStructuredJson, githubRequest } from './lib/gemini.mjs';

const apiKey = process.env.GEMINI_API_KEY;
const ghToken = process.env.GITHUB_TOKEN;
const repo = process.env.GITHUB_REPOSITORY;
const fromRef = process.env.FROM_REF || 'HEAD~1';
const toRef = process.env.TO_REF || 'HEAD';
const model = process.env.GEMINI_MODEL || 'gemini-4-hydrogen';
const thinkingLevel = process.env.GEMINI_THINKING_LEVEL || 'medium';
const uatDeployed = process.env.UAT_DEPLOYED === 'true';

function notifySlack(channel, text) {
    if (!process.env.SLACK_BOT_TOKEN || !channel || !text) return;
    execFileSync('bash', ['scripts/ci/slack-notify.sh'], {
        stdio: 'inherit',
        env: { ...process.env, SLACK_CHANNEL: channel, SLACK_TEXT: text },
    });
}

let changedFiles = '';
try {
    changedFiles = execFileSync('git', ['diff', '--name-status', `${fromRef}..${toRef}`], {
        encoding: 'utf8',
    }).trim();
} catch {
    changedFiles = execFileSync('git', ['show', '--name-status', '--format=', toRef], {
        encoding: 'utf8',
    }).trim();
}

// Look up merged PR associated with TO_REF
let pr = null;
let specContext = 'No linked Spec Issue.';
if (ghToken && repo) {
    const pullsRes = await githubRequest(`/repos/${repo}/commits/${toRef}/pulls`, { token: ghToken });
    if (pullsRes.ok && Array.isArray(pullsRes.data) && pullsRes.data.length > 0) {
        pr = pullsRes.data[0];
        const issueMatch =
            (pr.body || '').match(/(?:closes|fixes|resolves|spec)\s+#(\d+)/i) ||
            (pr.body || '').match(/#(\d+)/);
        if (issueMatch) {
            const issueRes = await githubRequest(`/repos/${repo}/issues/${issueMatch[1]}`, { token: ghToken });
            if (issueRes.ok) {
                specContext = `Spec Issue #${issueMatch[1]}: ${issueRes.data.title}\n\n${issueRes.data.body || ''}`;
            }
        }
    }
}

const runUrl =
    process.env.GITHUB_SERVER_URL && repo && process.env.GITHUB_RUN_ID
        ? `${process.env.GITHUB_SERVER_URL}/${repo}/actions/runs/${process.env.GITHUB_RUN_ID}`
        : '';

if (!apiKey || !pr) {
    console.log('::notice::Skipping LLM release-doc generation (either initial non-PR push or GEMINI_API_KEY not set).');
    if (uatDeployed) {
        notifySlack(
            process.env.SLACK_OPS_CHANNEL,
            `✅ *UAT Deployed* (\`${toRef.slice(0, 7)}\`) — ${runUrl ? `<${runUrl}|View Run & Rollback Snapshot>` : 'Completed'}`
        );
    }
    process.exit(0);
}

const docsSkill = fs.readFileSync('.agents/skills/docs-release/SKILL.md', 'utf8');

const result = await generateStructuredJson({
    apiKey,
    model,
    thinkingLevel,
    systemInstruction: docsSkill,
    prompt: [
        `Merged PR #${pr.number}: ${pr.title}`,
        `Commit SHA: ${toRef}`,
        `UAT Deployed: ${uatDeployed}`,
        `GitHub Actions Run & Rollback Artifact URL: ${runUrl}`,
        `\n### PR Body\n${pr.body || ''}`,
        `\n### Linked Spec Issue\n${specContext}`,
        `\n### Changed Files (${fromRef}..${toRef})\n${changedFiles}`,
    ].join('\n'),
    responseSchema: {
        type: 'OBJECT',
        properties: {
            releaseDocMarkdown: { type: 'STRING' },
            externalSlackSummary: { type: 'STRING' },
        },
        required: ['releaseDocMarkdown', 'externalSlackSummary'],
    },
});

const dateStr = new Date().toISOString().slice(0, 10);
const outDir = path.join('docs', 'releases');
fs.mkdirSync(outDir, { recursive: true });
const outFile = path.join(outDir, `${dateStr}-pr-${pr.number}.md`);
fs.writeFileSync(outFile, `${result.releaseDocMarkdown.trim()}\n`, 'utf8');

try {
    execFileSync('git', ['config', 'user.name', 'github-actions[bot]']);
    execFileSync('git', ['config', 'user.email', '41898282+github-actions[bot]@users.noreply.github.com']);
    execFileSync('git', ['add', outFile]);
    execFileSync('git', ['commit', '-m', `docs(release): archive spec & release notes for PR #${pr.number} [skip ci]`]);
    execFileSync('git', ['pull', '--rebase', 'origin', 'main']);
    execFileSync('git', ['push', 'origin', 'HEAD:main']);
    console.log(`OK: Archived ${outFile} to main.`);
} catch (err) {
    console.warn(`::warning::Could not push release doc to main (check branch protection bypass): ${err.message}`);
}

notifySlack(
    process.env.SLACK_OPS_CHANNEL,
    `✅ *UAT Deployed — PR #${pr.number}* (\`${toRef.slice(0, 7)}\`) — Archived \`${outFile}\`${runUrl ? ` | <${runUrl}|View Run & Snapshot>` : ''}`
);
notifySlack(
    process.env.SLACK_EXTERNAL_CHANNEL,
    `📣 *Ready for UAT Review — ${pr.title}*\n${result.externalSlackSummary}`
);
