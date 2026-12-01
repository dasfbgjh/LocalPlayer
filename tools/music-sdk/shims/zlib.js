// 浏览器端的 zlib 替身：洛雪的歌词解密依赖 inflate，这里用 pako 实现。
// 返回值为 UTF-8 字符串，调用方统一用 result.toString('utf8') 读取，字符串同样兼容。
import pakoInflateModule from 'pako/dist/pako_inflate.min.js';

const { Inflate, inflate: pakoInflate, constants } = pakoInflateModule;

function toBytes(data) {
    if (data instanceof Uint8Array) return data;
    if (Array.isArray(data)) return new Uint8Array(data);
    if (typeof data === 'string') return new Uint8Array(Buffer.from(data, 'binary'));
    return new Uint8Array(Buffer.from(data));
}

function joinChunks(chunks) {
    let total = 0;
    chunks.forEach(chunk => {
        total += chunk.length;
    });
    const out = new Uint8Array(total);
    let offset = 0;
    chunks.forEach(chunk => {
        out.set(chunk, offset);
        offset += chunk.length;
    });
    return out;
}

function toText(bytes) {
    return Buffer.from(bytes).toString('utf8');
}

// 容错解压：部分歌词流尾部不完整（QRC 解密后的填充块），
// 用 Z_SYNC_FLUSH 逐段冲刷，尽量保留已解出的内容。
function inflateTolerant(bytes, raw) {
    const inf = new Inflate({ chunkSize: 1 << 16, raw: !!raw });
    const chunks = [];
    inf.onData = chunk => {
        chunks.push(chunk);
    };
    try {
        inf.push(bytes, constants.Z_SYNC_FLUSH);
    } catch (e) {
        return joinChunks(chunks);
    }
    return joinChunks(chunks);
}

function decodeInflate(data, options, raw) {
    const bytes = toBytes(data);
    try {
        return toText(pakoInflate(bytes, { raw: !!raw }));
    } catch (err) {
        const partial = inflateTolerant(bytes, raw);
        if (partial.length === 0) throw err;
        return toText(partial);
    }
}

function normalizeArgs(options, callback) {
    if (typeof options === 'function') return { options: {}, callback: options };
    return { options: options || {}, callback: callback };
}

function finish(result, callback) {
    if (typeof callback === 'function') {
        callback(null, result);
        return;
    }
    return result;
}

function fail(err, callback) {
    if (typeof callback === 'function') {
        callback(err);
        return;
    }
    throw err;
}

export function inflate(data, options, callback) {
    const args = normalizeArgs(options, callback);
    try {
        return finish(decodeInflate(data, args.options, false), args.callback);
    } catch (err) {
        return fail(err, args.callback);
    }
}

export function inflateRaw(data, options, callback) {
    const args = normalizeArgs(options, callback);
    try {
        return finish(decodeInflate(data, args.options, true), args.callback);
    } catch (err) {
        return fail(err, args.callback);
    }
}

// 压缩在页面里用不到，保持抛错以免把 pako 的压缩模块打进包体
function unsupported(name) {
    return new Error(`${name} 在浏览器环境不可用`);
}

export function deflate(data, options, callback) {
    const args = normalizeArgs(options, callback);
    return fail(unsupported('zlib.deflate'), args.callback);
}

export function deflateRaw(data, options, callback) {
    const args = normalizeArgs(options, callback);
    return fail(unsupported('zlib.deflateRaw'), args.callback);
}

export { constants };

export default {
    inflate,
    inflateRaw,
    deflate,
    deflateRaw,
    constants
};