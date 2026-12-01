// 与 lx-music 的 request.js 一致，所有请求默认带上浏览器 UA
const DEFAULT_HEADERS = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/69.0.3497.100 Safari/537.36'
};

// 延迟读取 lx，避免打包产物执行顺序受 lx_host.js 影响
function bridge(url, options) {
    const lx = globalThis.lx;
    if (!lx || typeof lx.request !== 'function') {
        return Promise.reject(new Error('lx 桥接不可用，需在洛雪宿主环境或自定义源页面中运行'));
    }
    const opts = Object.assign({}, options || {});
    opts.headers = Object.assign({}, DEFAULT_HEADERS, opts.headers || {});
    return lx.request(url, opts);
}

export const httpFetch = (url, options = {}) => {
    const obj = {
        isCancelled: false,
        cancelHttp: () => {
            obj.isCancelled = true;
        }
    };
    obj.promise = bridge(url, options);
    return obj;
};

export const http = (url, options, cb) => {
    if (typeof options === 'function') {
        cb = options;
        options = {};
    }
    const p = bridge(url, options);
    if (typeof cb === 'function') p.then(resp => cb(null, resp, resp.body), err => cb(err));
    return p;
};

export const httpGet = (url, options, cb) => {
    if (typeof options === 'function') {
        cb = options;
        options = {};
    }
    return http(url, Object.assign({ method: 'get' }, options), cb);
};

export const httpPost = (url, options, cb) => {
    if (typeof options === 'function') {
        cb = options;
        options = {};
    }
    return http(url, Object.assign({ method: 'post' }, options), cb);
};

export const cancelHttp = () => {
};

export default function request(url, options, callback) {
    return bridge(url, options).then(
        resp => callback && callback(null, resp, resp.body),
        err => callback && callback(err)
    );
}