import CryptoJS from 'crypto-js';
import { Buffer } from 'buffer';

const HASH_ALGOS = {
    md5: CryptoJS.algo.MD5,
    sha1: CryptoJS.algo.SHA1,
    sha256: CryptoJS.algo.SHA256,
    sha512: CryptoJS.algo.SHA512
};

function isWordArray(value) {
    return value != null && typeof value === 'object' && typeof value.sigBytes === 'number' && Array.isArray(value.words);
}

function toWordArray(value) {
    if (value == null) return CryptoJS.lib.WordArray.create([]);
    if (isWordArray(value)) return value;
    if (typeof value === 'string') return CryptoJS.enc.Utf8.parse(value);
    const bytes = value instanceof Uint8Array ? value : new Uint8Array(value);
    let hex = '';
    for (let i = 0; i < bytes.length; i++) {
        hex += (bytes[i] < 16 ? '0' : '') + bytes[i].toString(16);
    }
    return CryptoJS.enc.Hex.parse(hex);
}

function wordArrayToBuffer(wordArray) {
    return Buffer.from(CryptoJS.enc.Hex.stringify(wordArray), 'hex');
}

function encodeOutput(wordArray, encoding) {
    const enc = String(encoding || '').toLowerCase();
    if (enc === 'hex') return CryptoJS.enc.Hex.stringify(wordArray);
    if (enc === 'base64') return CryptoJS.enc.Base64.stringify(wordArray);
    if (enc === 'utf8' || enc === 'utf-8') return CryptoJS.enc.Utf8.stringify(wordArray);
    return wordArrayToBuffer(wordArray);
}

export function createHash(algorithm) {
    const algo = HASH_ALGOS[String(algorithm).toLowerCase()];
    if (!algo) throw new Error('不支持的哈希算法：' + algorithm);
    const hasher = algo.create();
    return {
        update(data) {
            hasher.update(toWordArray(data));
            return this;
        },
        digest(encoding) {
            return encodeOutput(hasher.finalize(), encoding);
        }
    };
}

function createCipher(mode, key, iv, decrypt) {
    const modeStr = String(mode || '').toLowerCase();
    const isEcb = modeStr.includes('ecb');
    const cfg = {
        mode: isEcb ? CryptoJS.mode.ECB : CryptoJS.mode.CBC,
        padding: CryptoJS.pad.Pkcs7
    };
    if (!isEcb) cfg.iv = toWordArray(iv == null || iv === '' ? Buffer.alloc(16) : iv);
    const keyWA = toWordArray(key);
    const chunks = [];

    const api = {
        update(data) {
            chunks.push(Buffer.from(toWordArray(data).toString(CryptoJS.enc.Hex), 'hex'));
            return Buffer.alloc(0);
        },
        final() {
            const input = Buffer.concat(chunks);
            const inputWA = toWordArray(input);
            if (decrypt) {
                const plain = CryptoJS.AES.decrypt({ ciphertext: inputWA }, keyWA, cfg);
                return wordArrayToBuffer(plain);
            }
            return wordArrayToBuffer(CryptoJS.AES.encrypt(inputWA, keyWA, cfg).ciphertext);
        }
    };
    return api;
}

export function createCipheriv(mode, key, iv) {
    return createCipher(mode, key, iv, false);
}

export function createDecipheriv(mode, key, iv) {
    return createCipher(mode, key, iv, true);
}

export function randomBytes(size) {
    const bytes = Buffer.alloc(size);
    const cryptoObj = globalThis.crypto;
    if (cryptoObj && typeof cryptoObj.getRandomValues === 'function') {
        cryptoObj.getRandomValues(bytes);
    } else {
        for (let i = 0; i < size; i++) bytes[i] = Math.floor(Math.random() * 256);
    }
    return bytes;
}

export function publicEncrypt() {
    throw new Error('RSA 公钥加密在浏览器环境不可用（weapi 接口未启用）');
}

export const constants = {
    RSA_NO_PADDING: 3
};

export default {
    createHash,
    createCipheriv,
    createDecipheriv,
    randomBytes,
    publicEncrypt,
    constants
};