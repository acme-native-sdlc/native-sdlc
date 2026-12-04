#!/usr/bin/env node
// Thin Socket Mode Slack Adapter -> Spec & Triage Agent
// Zero external dependencies (uses Node 22 native WebSocket + fetch).
// Listens for @Acme SDLC Bot mentions (and thread follow-ups), inspects force-app/,
// compiles a 1-page GitHub Spec Issue via Gemini, and replies in-thread.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { generateStructuredJson, githubRequest } from '../../scripts/agents/lib/gemini.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, '../..');

const SLACK_APP_TOKEN = process.env.SLACK_APP_TOKEN;
const SLACK_BOT_TOKEN = process.env.SLACK_BOT_TOKEN;
const GEMINI_API_KEY = process.env.GEMINI_API_KEY;
const GH_TOKEN = process.env.ACME_BOT_GH_TOKEN || process.env.GH_TOKEN;
const GITHUB_REPO = process.env.GITHUB_REPOSITORY || 'acme-native-sdlc/native-sdlc';
const GEMINI_MODEL = process.env.GEMINI_SPEC_MODEL || 'gemini-4-hydrogen';
const GEMINI_THINKING = process.env.GEMINI_SPEC_THINKING || 'medium';

for (const [k, v] of Object.entries({ SLACK_APP_TOKEN, SLACK_BOT_TOKEN, GEMINI_API_KEY, GH_TOKEN })) {
    if (!v) {
        console.error(`Missing required environment variable: ${k}`);
        process.exit(1);
    }
}

async function slackApi(method, body = {}, token = SLACK_BOT_TOKEN) {
    const res = await fetch(`https://slack.com/api/${method}`, {
        method: 'POST',
        headers: {
            Authorization: `Bearer ${token}`,
            'Content-Type': 'application/json; charset=utf-8',
        },
        body: JSON.stringify(body),
    });
    const data = await res.json();
    if (!data.ok) {
        console.warn(`Slack API ${method} warning: ${data.error}`);
    }
    return data;
}

function listForceAppFiles(dir, prefix = '') {
    if (!fs.existsSync(dir)) return [];
    const results = [];
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        if (entry.name.startsWith('.')) continue;
        const rel = prefix ? `${prefix}/${entry.name}` : entry.name;
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) {
            results.push(...listForceAppFiles(full, rel));
        } else {
            results.push(rel);
        }
    }
    return results;
}

async function getUserDisplayName(userId) {
    if (!userId) return 'Stakeholder';
    const res = await slackApi('users.info', { user: userId });
    return res.user?.profile?.real_name || res.user?.real_name || res.user?.name || userId;
}

async function handleMention(event) {
    const channel = event.channel;
    const threadTs = event.thread_ts || event.ts;
    const cleanText = (event.text || '').replace(/<@[A-Z0-9]+>/g, '').trim();

    if (!cleanText) {
        await slackApi('chat.postMessage', {
            channel,
            thread_ts: threadTs,
            text: 'Hi! Describe the Salesforce feature or change you need in plain English, and I will draft a 1-page GitHub Spec Issue for Delivery Lead / Architect review (HITL Gate 1).',
        });
        return;
    }

    console.log(`==> Received mention in ${channel} (thread ${threadTs}): ${cleanText}`);
    await slackApi('reactions.add', { channel, timestamp: event.ts, name: 'eyes' });

    const requester = await getUserDisplayName(event.user);

    // Fetch thread context if this is a follow-up reply in an existing thread
    let threadTranscript = `${requester}: ${cleanText}`;
    if (event.thread_ts) {
        const hist = await slackApi('conversations.replies', { channel, ts: event.thread_ts, limit: 20 });
        if (hist.ok && Array.isArray(hist.messages)) {
            const lines = [];
            for (const m of hist.messages) {
                const who = m.bot_id ? 'Acme SDLC Bot' : await getUserDisplayName(m.user);
                lines.push(`${who}: ${(m.text || '').replace(/<@[A-Z0-9]+>/g, '').trim()}`);
            }
            threadTranscript = lines.join('\n');
        }
    }

    const specSkill = fs.readFileSync(path.join(REPO_ROOT, '.agents/skills/spec/SKILL.md'), 'utf8');
    const specTemplate = fs.readFileSync(path.join(REPO_ROOT, '.github/ISSUE_TEMPLATE/spec.md'), 'utf8');
    const existingMetadata = listForceAppFiles(path.join(REPO_ROOT, 'force-app'));

    const spec = await generateStructuredJson({
        apiKey: GEMINI_API_KEY,
        model: GEMINI_MODEL,
        thinkingLevel: GEMINI_THINKING,
        systemInstruction: `${specSkill}\n\nUse this exact GitHub Issue template structure:\n${specTemplate}`,
        prompt: [
            `Requester: ${requester} (Slack channel ${channel}, thread ${threadTs})`,
            `Existing force-app/ metadata files (${existingMetadata.length}):`,
            existingMetadata.length ? existingMetadata.join('\n') : '(greenfield org — no custom metadata yet)',
            `\nConversation transcript:\n${threadTranscript}`,
            '\nInstructions: If the request has enough business intent to draft a concrete 1-page Salesforce Spec Issue (using standard Salesforce best practices & Permission Sets only — never Profiles), set needsClarification=false and produce the full spec. Only set needsClarification=true if critical business logic is genuinely ambiguous.',
        ].join('\n'),
        responseSchema: {
            type: 'OBJECT',
            properties: {
                needsClarification: { type: 'BOOLEAN' },
                clarifyingQuestions: { type: 'ARRAY', items: { type: 'STRING' } },
                issueTitle: { type: 'STRING' },
                issueBodyMarkdown: { type: 'STRING' },
                slackSummary: { type: 'STRING' },
            },
            required: ['needsClarification', 'clarifyingQuestions', 'issueTitle', 'issueBodyMarkdown', 'slackSummary'],
        },
    });

    if (spec.needsClarification && spec.clarifyingQuestions.length > 0) {
        const qs = spec.clarifyingQuestions.slice(0, 3).map((q, i) => `${i + 1}. ${q}`).join('\n');
        await slackApi('chat.postMessage', {
            channel,
            thread_ts: threadTs,
            text: `Before I draft the 1-page technical spec, could you clarify:\n${qs}\n\n_(Reply in this thread with \`@Acme SDLC Bot\` and I'll compile the GitHub Spec Issue right away.)_`,
        });
        return;
    }

    const title = spec.issueTitle.startsWith('[SPEC]') ? spec.issueTitle : `[SPEC] ${spec.issueTitle}`;
    const body = `${spec.issueBodyMarkdown.trim()}\n\n---\n_Source: Slack channel \`${channel}\` (thread \`${threadTs}\`), requested by ${requester}._`;

    const ghRes = await githubRequest(`/repos/${GITHUB_REPO}/issues`, {
        token: GH_TOKEN,
        method: 'POST',
        body: {
            title,
            body,
            labels: ['spec', 'needs-review'],
        },
    });

    if (!ghRes.ok) {
        throw new Error(`GitHub Issue creation failed: HTTP ${ghRes.status} ${JSON.stringify(ghRes.data)}`);
    }

    const issue = ghRes.data;
    await slackApi('reactions.add', { channel, timestamp: event.ts, name: 'white_check_mark' });
    await slackApi('chat.postMessage', {
        channel,
        thread_ts: threadTs,
        text: [
            `📝 *Drafted Spec Issue #${issue.number}:* <${issue.html_url}|${issue.title}>`,
            spec.slackSummary,
            '',
            `🚦 *Next Step (HITL Gate 1):* Delivery Lead / Architect reviews the 1-page spec in GitHub and applies the \`ready\` label to authorize autonomous build.`,
        ].join('\n'),
    });
    console.log(`OK: Created GitHub Spec Issue #${issue.number} (${issue.html_url})`);
}

const seenEvents = new Set();

async function connectSocketMode() {
    const open = await slackApi('apps.connections.open', {}, SLACK_APP_TOKEN);
    if (!open.ok || !open.url) {
        throw new Error(`Failed to open Socket Mode connection: ${open.error || 'unknown error'}`);
    }

    console.log('==> Connected to Slack Socket Mode. Listening for @Acme SDLC Bot mentions...');
    const ws = new WebSocket(open.url);

    ws.addEventListener('message', async (evt) => {
        let msg;
        try {
            msg = JSON.parse(String(evt.data));
        } catch {
            return;
        }

        if (msg.envelope_id) {
            ws.send(JSON.stringify({ envelope_id: msg.envelope_id }));
        }

        if (msg.type === 'disconnect') {
            console.log('==> Slack requested reconnect...');
            ws.close();
            return;
        }

        if (msg.type === 'events_api' && msg.payload?.event?.type === 'app_mention') {
            const eventId = msg.payload.event_id || msg.payload.event.ts;
            if (seenEvents.has(eventId)) return;
            seenEvents.add(eventId);
            handleMention(msg.payload.event).catch((err) => {
                console.error('Error handling mention:', err);
                slackApi('chat.postMessage', {
                    channel: msg.payload.event.channel,
                    thread_ts: msg.payload.event.thread_ts || msg.payload.event.ts,
                    text: `⚠️ Hit an error drafting the spec: \`${err.message}\``,
                });
            });
        }
    });

    ws.addEventListener('close', () => {
        console.log('==> Socket Mode closed. Reconnecting in 3s...');
        setTimeout(() => connectSocketMode().catch(console.error), 3000);
    });

    ws.addEventListener('error', (err) => {
        console.error('WebSocket error:', err.message || err);
    });
}

connectSocketMode().catch((err) => {
    console.error(err);
    process.exit(1);
});
