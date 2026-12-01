(function () {
    'use strict';

    const CHANNEL = 'LxHost';// 宿主桥接的 JS 通道名，需与 Dart 侧 addJavaScriptChannel 保持一致
    const DEFAULT_TIMEOUT = 15000;

    // 事件名，与洛雪音乐自定义源脚本的约定一致
    const EVENT_NAMES = {
        request: 'request',// 宿主 -> 脚本：获取音乐链接等操作
        inited: 'inited',// 脚本 -> 宿主：音源初始化结果
        updateAlert: 'updateAlert'// 脚本 -> 宿主：音源更新提示
    };

    let requestHandler = null;// 脚本通过 on(EVENT_NAMES.request) 注册的处理器
    const initedListeners = [];// 页面侧监听音源初始化结果
    const alertListeners = [];// 页面侧监听音源更新提示
    const pendingCallbacks = new Map();// 已转发给 Dart、等待回包的请求
    let requestSeq = 0;

    function post(payload) {
        try {
            window[CHANNEL].postMessage(JSON.stringify(payload));
        } catch (e) {
        }
    }

    function emit(listeners, data) {
        listeners.forEach(function (fn) {
            try {
                fn(data);
            } catch (e) {
            }
        });
    }

    function on(name, handler) {
        if (name === EVENT_NAMES.request && typeof handler === 'function') {
            requestHandler = handler;
        }
    }

    function send(name, data) {
        // 宿主发起请求：交给脚本注册的处理器，返回 Promise
        if (name === EVENT_NAMES.request) {
            if (!requestHandler) return Promise.reject(new Error('音源未注册 request 处理器'));
            try {
                return Promise.resolve(requestHandler(data));
            } catch (e) {
                return Promise.reject(e);
            }
        }
        // 脚本上报初始化结果
        if (name === EVENT_NAMES.inited) {
            emit(initedListeners, data);
            return;
        }
        if (name === EVENT_NAMES.updateAlert) {
            emit(alertListeners, data);
        }
    }

    // 请求体兼容字符串、表单与对象三种写法
    function serializeBody(options) {
        if (options.form && typeof options.form === 'object') {
            return Object.keys(options.form).map(function (key) {
                return encodeURIComponent(key) + '=' + encodeURIComponent(options.form[key]);
            }).join('&');
        }
        if (options.body && typeof options.body === 'object') return JSON.stringify(options.body);
        if (typeof options.body === 'string') return options.body;
        return null;
    }

    // needle 按请求体类型自动补 Content-Type，这里保持一致：
    // 表单对象用 urlencoded（网易 eapi/weapi 接口缺这个头会直接报错），普通对象用 JSON
    function contentTypeOf(options) {
        if (options.form && typeof options.form === 'object') {
            return 'application/x-www-form-urlencoded';
        }
        if (options.body && typeof options.body === 'object') return 'application/json';
        return null;
    }

    function hasHeader(headers, name) {
        return Object.keys(headers).some(function (key) {
            return key.toLowerCase() === name;
        });
    }

    // 请求统一转发给 Dart 侧执行，绕开 WebView 的跨域限制与证书校验差异
    function request(url, options, callback) {
        const opts = options || {};
        const id = ++requestSeq;
        const hasCallback = typeof callback === 'function';
        let promise = null;
        let resolveFn = null;
        let rejectFn = null;

        if (!hasCallback) {
            promise = new Promise(function (resolve, reject) {
                resolveFn = resolve;
                rejectFn = reject;
            });
        }

        pendingCallbacks.set(id, function (err, resp, body) {
            if (hasCallback) {
                callback(err, resp, body);
                return;
            }
            if (err) rejectFn(err);
            else resolveFn(resp);
        });

        const headers = Object.assign({}, opts.headers || {});
        const contentType = contentTypeOf(opts);
        if (contentType && !hasHeader(headers, 'content-type')) {
            headers['Content-Type'] = contentType;
        }

        post({
            type: 'request',
            id: id,
            url: url,
            options: {
                method: opts.method || 'get',
                headers: headers,
                body: serializeBody(opts),
                timeout: opts.timeout || DEFAULT_TIMEOUT
            }
        });

        return promise;
    }

    // 响应头统一小写，与洛雪音乐（needle）返回的结构保持一致
    function lowerHeaders(source) {
        const out = {};
        if (!source || typeof source !== 'object') return out;
        Object.keys(source).forEach(function (key) {
            out[String(key).toLowerCase()] = source[key];
        });
        return out;
    }

    // 洛雪音乐会把响应体尝试按 JSON 解析，音源脚本普遍依赖 resp.body 为对象
    function parseBody(raw) {
        if (typeof raw !== 'string') return raw;
        try {
            return JSON.parse(raw);
        } catch (e) {
            return raw;
        }
    }

    // Dart 侧回包入口
    window.__lxNativeResponse = function (id, payload) {
        const callback = pendingCallbacks.get(id);
        if (!callback) return;
        pendingCallbacks.delete(id);
        if (!payload || payload.error) {
            callback(new Error((payload && payload.error) || '请求失败'));
            return;
        }

        const rawText = payload.body == null ? '' : payload.body;
        const rawBytes = typeof payload.rawBase64 === 'string' && payload.rawBase64.length > 0
            ? bufferFrom(payload.rawBase64, 'base64')
            : null;
        const body = parseBody(rawText);
        callback(null, {
            statusCode: payload.statusCode,
            statusMessage: payload.statusMessage || '',
            headers: lowerHeaders(payload.headers),
            bytes: rawBytes ? rawBytes.length : (typeof rawText === 'string' ? rawText.length : 0),
            // 歌词接口返回二进制内容，raw 必须是字节流才能正确解密
            raw: rawBytes || rawText,
            body: body
        }, body);
    };

    // 精简版 md5：输入按 UTF-8 编码，输出 32 位小写十六进制，满足音源对 lx.utils.crypto.md5 的依赖
    function md5(value) {
        function safeAdd(x, y) {
            const lsw = (x & 0xffff) + (y & 0xffff);
            const msw = (x >> 16) + (y >> 16) + (lsw >> 16);
            return (msw << 16) | (lsw & 0xffff);
        }

        function rol(num, cnt) {
            return (num << cnt) | (num >>> (32 - cnt));
        }

        function cmn(q, a, b, x, s, t) {
            return safeAdd(rol(safeAdd(safeAdd(a, q), safeAdd(x, t)), s), b);
        }

        function ff(a, b, c, d, x, s, t) { return cmn((b & c) | (~b & d), a, b, x, s, t); }
        function gg(a, b, c, d, x, s, t) { return cmn((b & d) | (c & ~d), a, b, x, s, t); }
        function hh(a, b, c, d, x, s, t) { return cmn(b ^ c ^ d, a, b, x, s, t); }
        function ii(a, b, c, d, x, s, t) { return cmn(c ^ (b | ~d), a, b, x, s, t); }

        function rstr2binl(input) {
            const output = [];
            output[(input.length >> 2) - 1] = undefined;
            for (let i = 0; i < output.length; i += 1) output[i] = 0;
            for (let i = 0; i < input.length * 8; i += 8) {
                output[i >> 5] |= (input.charCodeAt(i / 8) & 0xff) << (i % 32);
            }
            return output;
        }

        function binl2rstr(input) {
            let output = '';
            for (let i = 0; i < input.length * 32; i += 8) {
                output += String.fromCharCode((input[i >> 5] >>> (i % 32)) & 0xff);
            }
            return output;
        }

        function rstr2hex(input) {
            let output = '';
            for (let i = 0; i < input.length; i += 1) {
                const hex = input.charCodeAt(i);
                output += (hex >>> 4).toString(16) + (hex & 0xf).toString(16);
            }
            return output;
        }

        function binlMD5(x, len) {
            x[len >> 5] |= 0x80 << (len % 32);
            x[(((len + 64) >>> 9) << 4) + 14] = len;

            let a = 1732584193;
            let b = -271733879;
            let c = -1732584194;
            let d = 271733878;
            let olda;
            let oldb;
            let oldc;
            let oldd;

            for (let i = 0; i < x.length; i += 16) {
                olda = a; oldb = b; oldc = c; oldd = d;

                a = ff(a, b, c, d, x[i], 7, -680876936);
                d = ff(d, a, b, c, x[i + 1], 12, -389564586);
                c = ff(c, d, a, b, x[i + 2], 17, 606105819);
                b = ff(b, c, d, a, x[i + 3], 22, -1044525330);
                a = ff(a, b, c, d, x[i + 4], 7, -176418897);
                d = ff(d, a, b, c, x[i + 5], 12, 1200080426);
                c = ff(c, d, a, b, x[i + 6], 17, -1473231341);
                b = ff(b, c, d, a, x[i + 7], 22, -45705983);
                a = ff(a, b, c, d, x[i + 8], 7, 1770035416);
                d = ff(d, a, b, c, x[i + 9], 12, -1958414417);
                c = ff(c, d, a, b, x[i + 10], 17, -42063);
                b = ff(b, c, d, a, x[i + 11], 22, -1990404162);
                a = ff(a, b, c, d, x[i + 12], 7, 1804603682);
                d = ff(d, a, b, c, x[i + 13], 12, -40341101);
                c = ff(c, d, a, b, x[i + 14], 17, -1502002290);
                b = ff(b, c, d, a, x[i + 15], 22, 1236535329);

                a = gg(a, b, c, d, x[i + 1], 5, -165796510);
                d = gg(d, a, b, c, x[i + 6], 9, -1069501632);
                c = gg(c, d, a, b, x[i + 11], 14, 643717713);
                b = gg(b, c, d, a, x[i], 20, -373897302);
                a = gg(a, b, c, d, x[i + 5], 5, -701558691);
                d = gg(d, a, b, c, x[i + 10], 9, 38016083);
                c = gg(c, d, a, b, x[i + 15], 14, -660478335);
                b = gg(b, c, d, a, x[i + 4], 20, -405537848);
                a = gg(a, b, c, d, x[i + 9], 5, 568446438);
                d = gg(d, a, b, c, x[i + 14], 9, -1019803690);
                c = gg(c, d, a, b, x[i + 3], 14, -187363961);
                b = gg(b, c, d, a, x[i + 8], 20, 1163531501);
                a = gg(a, b, c, d, x[i + 13], 5, -1444681467);
                d = gg(d, a, b, c, x[i + 2], 9, -51403784);
                c = gg(c, d, a, b, x[i + 7], 14, 1735328473);
                b = gg(b, c, d, a, x[i + 12], 20, -1926607734);

                a = hh(a, b, c, d, x[i + 5], 4, -378558);
                d = hh(d, a, b, c, x[i + 8], 11, -2022574463);
                c = hh(c, d, a, b, x[i + 11], 16, 1839030562);
                b = hh(b, c, d, a, x[i + 14], 23, -35309556);
                a = hh(a, b, c, d, x[i + 1], 4, -1530992060);
                d = hh(d, a, b, c, x[i + 4], 11, 1272893353);
                c = hh(c, d, a, b, x[i + 7], 16, -155497632);
                b = hh(b, c, d, a, x[i + 10], 23, -1094730640);
                a = hh(a, b, c, d, x[i + 13], 4, 681279174);
                d = hh(d, a, b, c, x[i], 11, -358537222);
                c = hh(c, d, a, b, x[i + 3], 16, -722521979);
                b = hh(b, c, d, a, x[i + 6], 23, 76029189);
                a = hh(a, b, c, d, x[i + 9], 4, -640364487);
                d = hh(d, a, b, c, x[i + 12], 11, -421815835);
                c = hh(c, d, a, b, x[i + 15], 16, 530742520);
                b = hh(b, c, d, a, x[i + 2], 23, -995338651);

                a = ii(a, b, c, d, x[i], 6, -198630844);
                d = ii(d, a, b, c, x[i + 7], 10, 1126891415);
                c = ii(c, d, a, b, x[i + 14], 15, -1416354905);
                b = ii(b, c, d, a, x[i + 5], 21, -57434055);
                a = ii(a, b, c, d, x[i + 12], 6, 1700485571);
                d = ii(d, a, b, c, x[i + 3], 10, -1894986606);
                c = ii(c, d, a, b, x[i + 10], 15, -1051523);
                b = ii(b, c, d, a, x[i + 1], 21, -2054922799);
                a = ii(a, b, c, d, x[i + 8], 6, 1873313359);
                d = ii(d, a, b, c, x[i + 15], 10, -30611744);
                c = ii(c, d, a, b, x[i + 6], 15, -1560198380);
                b = ii(b, c, d, a, x[i + 13], 21, 1309151649);
                a = ii(a, b, c, d, x[i + 4], 6, -145523070);
                d = ii(d, a, b, c, x[i + 11], 10, -1120210379);
                c = ii(c, d, a, b, x[i + 2], 15, 718787259);
                b = ii(b, c, d, a, x[i + 9], 21, -343485551);

                a = safeAdd(a, olda);
                b = safeAdd(b, oldb);
                c = safeAdd(c, oldc);
                d = safeAdd(d, oldd);
            }

            return [a, b, c, d];
        }

        const input = toBinaryString(value);
        return rstr2hex(binl2rstr(binlMD5(rstr2binl(input), input.length * 8)));
    }

    // 把文本或字节数组统一转换成「二进制字符串」，供 md5 与 buffer 复用
    function toBinaryString(value) {
        if (value instanceof Uint8Array) {
            let out = '';
            for (let i = 0; i < value.length; i += 1) {
                out += String.fromCharCode(value[i] & 0xff);
            }
            return out;
        }
        if (typeof ArrayBuffer !== 'undefined' && value instanceof ArrayBuffer) {
            return toBinaryString(new Uint8Array(value));
        }
        return unescape(encodeURIComponent(String(value)));
    }

    function bytesOf(value) {
        const text = toBinaryString(value);
        const bytes = new Uint8Array(text.length);
        for (let i = 0; i < text.length; i += 1) bytes[i] = text.charCodeAt(i) & 0xff;
        return bytes;
    }

    // 兼容音源脚本对 lx.utils.buffer 的调用（Node Buffer 的常用子集）
    function bufferFrom(value, type) {
        const encoding = (typeof type === 'string' ? type : 'utf8').toLowerCase();
        if (typeof value === 'string') {
            if (encoding === 'hex') {
                const bytes = new Uint8Array(Math.floor(value.length / 2));
                for (let i = 0; i < bytes.length; i += 1) {
                    bytes[i] = parseInt(value.substr(i * 2, 2), 16) || 0;
                }
                return bytes;
            }
            // base64 解码结果必须按字节原样映射，不能再走 UTF-8 转码
            if (encoding === 'base64') return binaryStringToBytes(atob(value));
            return bytesOf(value);
        }
        if (value instanceof Uint8Array) return new Uint8Array(value);
        if (typeof ArrayBuffer !== 'undefined' && value instanceof ArrayBuffer) {
            return new Uint8Array(value);
        }
        if (Array.isArray(value)) return new Uint8Array(value);
        return new Uint8Array(0);
    }

    function binaryStringToBytes(text) {
        const bytes = new Uint8Array(text.length);
        for (let i = 0; i < text.length; i += 1) bytes[i] = text.charCodeAt(i) & 0xff;
        return bytes;
    }

    function bufToString(value, format) {
        const bytes = value instanceof Uint8Array ? value : bufferFrom(value);
        const encoding = (typeof format === 'string' ? format : 'utf8').toLowerCase();
        let binary = '';
        for (let i = 0; i < bytes.length; i += 1) binary += String.fromCharCode(bytes[i]);

        if (encoding === 'hex') {
            let out = '';
            for (let i = 0; i < bytes.length; i += 1) {
                out += (bytes[i] < 16 ? '0' : '') + bytes[i].toString(16);
            }
            return out;
        }
        if (encoding === 'base64') return btoa(binary);
        return decodeURIComponent(escape(binary));
    }

    function randomBytes(size) {
        const length = typeof size === 'number' && size > 0 ? size : 0;
        const bytes = new Uint8Array(length);
        const source = globalThis.crypto;
        if (source && typeof source.getRandomValues === 'function') {
            source.getRandomValues(bytes);
            return bytes;
        }
        for (let i = 0; i < length; i += 1) bytes[i] = Math.floor(Math.random() * 256);
        return bytes;
    }

    // 同步加解密在 WebView 内无法实现，明确抛错便于定位依赖它的音源
    function unsupported(name) {
        return function () {
            throw new Error(name + ' 在当前环境不可用');
        };
    }

    function unsupportedAsync(name) {
        return function () {
            return Promise.reject(new Error(name + ' 在当前环境不可用'));
        };
    }

    globalThis.lx = {
        // 洛雪音乐自定义源 API 版本，音源脚本会把它作为请求头 ver 发送
        version: '2.0.0',
        env: 'desktop',
        // 当前音源脚本的元信息，页面执行脚本前通过 lxHost.setScriptInfo 写入
        currentScriptInfo: {
            name: '',
            description: '',
            version: '',
            author: '',
            homepage: '',
            rawScript: ''
        },
        EVENT_NAMES: EVENT_NAMES,
        on: on,
        send: send,
        request: request,
        utils: {
            crypto: {
                md5: md5,
                randomBytes: randomBytes,
                aesEncrypt: unsupported('AES 加密'),
                rsaEncrypt: unsupported('RSA 加密')
            },
            buffer: {
                from: bufferFrom,
                bufToString: bufToString
            },
            zlib: {
                inflate: unsupportedAsync('zlib.inflate'),
                deflate: unsupportedAsync('zlib.deflate')
            }
        }
    };

    // 供在线音乐页使用的能力，不属于自定义源规范
    globalThis.lxHost = {
        onInited: function (fn) {
            if (typeof fn === 'function') initedListeners.push(fn);
        },
        onUpdateAlert: function (fn) {
            if (typeof fn === 'function') alertListeners.push(fn);
        },
        // 切换音源前清除旧音源的处理器，避免旧音源继续响应请求
        resetSource: function () {
            requestHandler = null;
        },
        // 执行音源脚本前写入元信息，脚本通过 lx.currentScriptInfo 读取
        setScriptInfo: function (info) {
            const data = info || {};
            globalThis.lx.currentScriptInfo = {
                name: data.name || '',
                description: data.description || '',
                version: data.version || '',
                author: data.author || '',
                homepage: data.homepage || '',
                rawScript: data.rawScript || ''
            };
        }
    };
})();