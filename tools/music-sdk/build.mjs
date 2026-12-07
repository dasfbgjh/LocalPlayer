import path from 'node:path';
import { fileURLToPath } from 'node:url';
import esbuild from 'esbuild';

const here = path.dirname(fileURLToPath(import.meta.url));
const shimDir = path.join(here, 'shims');
const outfile = path.resolve(here, '../../assets/server/music/music_sdk.js');

const shim = name => ({ path: path.join(shimDir, name) });

const shimPlugin = {
    name: 'lx-music-sdk-shims',
    setup(build) {
        build.onResolve({ filter: /.*/ }, args => {
            const p = args.path;
            if (/^(node:)?crypto$/.test(p)) return shim('crypto.js');
            if (/^(node:)?zlib$/.test(p)) return shim('zlib.js');
            if (/^(node:)?dns$/.test(p)) return shim('dns.js');
            if (p === '@renderer/utils') return shim('renderer-utils.js');
            if (/^(\.\.\/)+index(\.ts|\.js)?$/.test(p)) return shim('renderer-utils.js');
            if (/^(\.\.\/)+request(\.js)?$/.test(p)) return shim('request.js');
            // 适配层从 lx 目录外部引用这两个模块，按完整路径再兜底一次
            if (/\/renderer\/utils\/index(\.ts|\.js)?$/.test(p)) return shim('renderer-utils.js');
            if (/\/renderer\/utils\/request(\.js)?$/.test(p)) return shim('request.js');
            return null;
        });
    }
};

await esbuild.build({
    entryPoints: [path.join(here, 'entry.js')],
    bundle: true,
    format: 'iife',
    platform: 'browser',
    target: ['es2017'],
    charset: 'utf8',
    legalComments: 'none',
    inject: [path.join(here, 'inject-buffer.js')],
    define: { global: 'globalThis' },
    outfile,
    plugins: [shimPlugin],
    logLevel: 'info'
});

console.log('已输出：' + outfile);