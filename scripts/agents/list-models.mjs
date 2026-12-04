#!/usr/bin/env node
// Lists all Gemini models currently enabled for GEMINI_API_KEY that support generateContent.

const apiKey = process.env.GEMINI_API_KEY;
if (!apiKey) {
    console.error('Missing GEMINI_API_KEY');
    process.exit(1);
}

const res = await fetch('https://generativelanguage.googleapis.com/v1beta/models?pageSize=100', {
    headers: { 'x-goog-api-key': apiKey },
});

if (!res.ok) {
    console.error(`HTTP ${res.status}: ${await res.text()}`);
    process.exit(1);
}

const data = await res.json();
const models = (data.models || [])
    .filter((m) => (m.supportedGenerationMethods || []).includes('generateContent'))
    .filter((m) => m.name.includes('gemini'))
    .map((m) => ({
        id: m.name.replace(/^models\//, ''),
        displayName: m.displayName || '',
        inputTokenLimit: m.inputTokenLimit,
    }));

for (const m of models) {
    console.log(`${m.id.padEnd(38)} | ${m.displayName}`);
}
