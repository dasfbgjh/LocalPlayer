import { readFileSync } from 'node:fs';

const ENTITIES = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', ldquo: '“', rdquo: '”', lsquo: '‘', rsquo: '’', middot: '·', hellip: '…' };

function decodeEntities(text) {
    return String(text).replace(/&(#x?[0-9a-zA-Z]+);/g, (m, code) => {
        if (code[0] === '#') {
            const num = code[1] === 'x' || code[1] === 'X' ? parseInt(code.slice(2), 16) : parseInt(code.slice(1), 10);
            return String.fromCodePoint(num);
        }
        return ENTITIES[code] != null ? ENTITIES[code] : m;
    });
}

globalThis.DOMParser = class {
    parseFromString(html) {
        return { body: { textContent: decodeEntities(html) } };
    }
};

function serializeBody(options) {
    if (options.form && typeof options.form === 'object') {
        return Object.keys(options.form).map(key => encodeURIComponent(key) + '=' + encodeURIComponent(options.form[key])).join('&');
    }
    if (options.body && typeof options.body === 'object') return JSON.stringify(options.body);
    if (typeof options.body === 'string') return options.body;
    return null;
}

globalThis.lx = {
    async request(url, options = {}) {
        const init = { method: (options.method || 'get').toUpperCase(), headers: options.headers || {} };
        const body = serializeBody(options);
        if (body != null && init.method !== 'GET') {
            init.body = body;
            if (!init.headers['Content-Type'] && !init.headers['content-type']) init.headers['Content-Type'] = 'application/x-www-form-urlencoded';
        }
        const resp = await fetch(url, init);
        const text = await resp.text();
        const headers = {};
        resp.headers.forEach((value, key) => {
            headers[key] = value;
        });
        let parsed = text;
        try {
            parsed = JSON.parse(text);
        } catch (e) {
        }
        return { statusCode: resp.status, statusMessage: resp.statusText, headers, bytes: text.length, raw: text, body: parsed };
    }
};

eval(readFileSync('../../assets/server/music/music_sdk.js', 'utf8'));

const sdk = globalThis.musicSdk;
console.log('sources:', sdk.sources.map(s => s.id).join(','));

for (const id of ['kw', 'kg', 'tx', 'wy', 'mg']) {
    try {
        const res = await sdk.search(id, '强军战歌', 1, 5);
        const first = res.list[0];
        console.log(`[${id}] total=${res.total} count=${res.list.length} first=${first && (first.name + ' / ' + first.singer)} mid=${first && (first.songmid || first.songId || first.hash)}`);
    } catch (e) {
        console.log(`[${id}] 失败: ${e.message}`);
    }
}