// Zero-dependency Gemini REST client using Node 22 native fetch()
// Supports system instructions, structured JSON schemas, and transient retry backoff.

const API_BASE = 'https://generativelanguage.googleapis.com/v1beta/models';

export async function generateStructuredJson({
    apiKey,
    model = 'gemini-4-neon',
    systemInstruction,
    prompt,
    responseSchema,
    thinkingLevel = 'medium',
    temperature = 0.1,
}) {
    const url = `${API_BASE}/${encodeURIComponent(model)}:generateContent`;
    const payload = {
        systemInstruction: systemInstruction
            ? { parts: [{ text: systemInstruction }] }
            : undefined,
        contents: [{ role: 'user', parts: [{ text: prompt }] }],
        generationConfig: {
            temperature,
            responseMimeType: 'application/json',
            responseSchema,
            ...(thinkingLevel ? { thinkingConfig: { thinkingLevel } } : {}),
        },
    };

    const maxAttempts = 3;
    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
        const res = await fetch(url, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey,
            },
            body: JSON.stringify(payload),
        });

        if (res.ok) {
            const data = await res.json();
            const text = data?.candidates?.[0]?.content?.parts
                ?.map((p) => p.text || '')
                .join('')
                .trim();
            if (!text) {
                throw new Error(`Gemini returned empty content (${JSON.stringify(data)})`);
            }
            return JSON.parse(text);
        }

        const errText = await res.text();
        if ((res.status === 429 || res.status >= 500) && attempt < maxAttempts) {
            const delayMs = attempt * 3000;
            console.warn(`Gemini HTTP ${res.status} (attempt ${attempt}/${maxAttempts}); retrying in ${delayMs}ms...`);
            await new Promise((r) => setTimeout(r, delayMs));
            continue;
        }
        throw new Error(`Gemini API HTTP ${res.status}: ${errText}`);
    }
    throw new Error('Exhausted Gemini retry attempts');
}

export async function githubRequest(path, { token, method = 'GET', body } = {}) {
    const res = await fetch(`https://api.github.com${path}`, {
        method,
        headers: {
            Accept: 'application/vnd.github+json',
            Authorization: `Bearer ${token}`,
            'X-GitHub-Api-Version': '2022-11-28',
            ...(body ? { 'Content-Type': 'application/json' } : {}),
        },
        body: body ? JSON.stringify(body) : undefined,
    });
    const text = await res.text();
    let json = null;
    try {
        json = text ? JSON.parse(text) : null;
    } catch {
        json = { raw: text };
    }
    return { ok: res.ok, status: res.status, data: json };
}
