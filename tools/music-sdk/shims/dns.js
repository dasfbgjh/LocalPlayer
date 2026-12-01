export function lookup(hostname, options, callback) {
    const cb = typeof options === 'function' ? options : callback;
    if (typeof cb === 'function') cb(new Error('dns.lookup 在浏览器环境不可用'));
}

export default {
    lookup
};