import kw from './lx/src/renderer/utils/musicSdk/kw/musicSearch.js';
import kwTipSearch from './lx/src/renderer/utils/musicSdk/kw/tipSearch.js';
import kwLyric from './lx/src/renderer/utils/musicSdk/kw/lyric.js';
import kwSongList from './lx/src/renderer/utils/musicSdk/kw/songList.js';
import kg from './lx/src/renderer/utils/musicSdk/kg/musicSearch.js';
import kgTipSearch from './lx/src/renderer/utils/musicSdk/kg/tipSearch.js';
import kgLyric from './lx/src/renderer/utils/musicSdk/kg/lyric.js';
import kgSongList from './lx/src/renderer/utils/musicSdk/kg/songList.js';
import mg from './lx/src/renderer/utils/musicSdk/mg/musicSearch.js';
import mgTipSearch from './lx/src/renderer/utils/musicSdk/mg/tipSearch.js';
import mgLyric from './lx/src/renderer/utils/musicSdk/mg/lyric.js';
import mgSongList from './lx/src/renderer/utils/musicSdk/mg/songList.js';
import tx from './lx/src/renderer/utils/musicSdk/tx/musicSearch.js';
import txTipSearch from './lx/src/renderer/utils/musicSdk/tx/tipSearch.js';
import txLyric from './lx/src/renderer/utils/musicSdk/tx/lyric.js';
import txSongList from './lx/src/renderer/utils/musicSdk/tx/songList.js';
import wy from './lx/src/renderer/utils/musicSdk/wy/musicSearch.js';
import wyTipSearch from './lx/src/renderer/utils/musicSdk/wy/tipSearch.js';
import wyLyric from './lx/src/renderer/utils/musicSdk/wy/lyric.js';
// 网易歌单的分类、列表、详情依赖 RSA/linuxapi 转发，浏览器环境不可用，改用适配层
import wySongList from './adapters/wy-songList.js';

// 各平台歌词模块的入参形态不一致，这里统一成 (songInfo) => requestObj
const LYRIC_APIS = {
    kw: song => kwLyric.getLyric(song),
    kg: song => kgLyric.getLyric(song),
    tx: song => txLyric.getLyric(song),
    wy: song => wyLyric(song.songmid),
    mg: song => mgLyric.getLyric(song)
};

const SOURCES = [
    { id: 'kw', name: '酷我音乐', api: kw, tipSearch: kwTipSearch },
    { id: 'kg', name: '酷狗音乐', api: kg, tipSearch: kgTipSearch },
    { id: 'tx', name: 'QQ音乐', api: tx, tipSearch: txTipSearch },
    { id: 'wy', name: '网易音乐', api: wy, tipSearch: wyTipSearch },
    { id: 'mg', name: '咪咕音乐', api: mg, tipSearch: mgTipSearch }
];

const sourceMap = {};
SOURCES.forEach(item => {
    sourceMap[item.id] = item.api;
});

// 歌单模块：各平台都暴露 sortList / getTags / getList / getListDetail / search
const SONG_LIST_APIS = {
    kw: kwSongList,
    kg: kgSongList,
    tx: txSongList,
    wy: wySongList,
    mg: mgSongList
};

function songListApi(id) {
    const api = SONG_LIST_APIS[id];
    if (!api) return Promise.reject(new Error('不支持的歌单源：' + id));
    return Promise.resolve(api);
}

// 排序方式：各平台为静态数组，直接返回拷贝，避免页面误改源码对象
function getSongListSorts(id) {
    const api = SONG_LIST_APIS[id];
    return api && Array.isArray(api.sortList) ? api.sortList.map(item => ({ name: item.name, id: item.id })) : [];
}

function getSongListTags(id) {
    return songListApi(id).then(api => api.getTags());
}

function getSongLists(id, sortId, tagId, page) {
    return songListApi(id).then(api => api.getList(sortId, tagId, page));
}

// 歌单详情分页：多数平台把 page 作为第二个入参，
// QQ 音乐的第二入参是重试次数且一次返回全部歌曲，需要单独处理
const DETAIL_PAGED = ['kw', 'kg', 'wy', 'mg'];

function getSongListDetail(id, listId, page) {
    if (!listId) return Promise.reject(new Error('缺少歌单 ID'));
    return songListApi(id).then(api => {
        const target = page > 0 ? page : 1;
        return DETAIL_PAGED.includes(id) ? api.getListDetail(listId, target) : api.getListDetail(listId);
    });
}

function searchSongLists(id, keyword, page = 1, limit = 20) {
    const text = String(keyword == null ? '' : keyword).trim();
    if (!text) return Promise.reject(new Error('搜索内容不能为空'));
    return songListApi(id).then(api => api.search(text, page, limit));
}

function search(id, keyword, page = 1, limit) {
    const api = sourceMap[id];
    if (!api) return Promise.reject(new Error('不支持的搜索源：' + id));
    const text = String(keyword == null ? '' : keyword).trim();
    if (!text) return Promise.reject(new Error('搜索内容不能为空'));
    return Promise.resolve(api.search(text, page, limit));
}

function searchAll(keyword, page = 1, limit = 25) {
    const text = String(keyword == null ? '' : keyword).trim();
    if (!text) return Promise.reject(new Error('搜索内容不能为空'));
    const tasks = SOURCES.map(item => search(item.id, text, page, limit).catch(() => null));
    return Promise.all(tasks).then(lists => lists.filter(list => list && list.list && list.list.length));
}

// 联想词：各平台 tipSearch 只保留最新一次请求，返回统一的字符串数组。
// 部分平台接口不可用（wy 依赖 RSA 公钥加密、mg 返回 HTML 页面），
// 因此按候选顺序逐个尝试，失败或为空时退到下一个可用平台。
const TIP_FALLBACKS = ['kg', 'tx'];

function normalizeTipList(list) {
    return Array.isArray(list) ? list.filter(word => typeof word === 'string' && word) : [];
}

function tipSearch(id, keyword) {
    const text = String(keyword == null ? '' : keyword).trim();
    if (!text) return Promise.resolve([]);

    const candidates = [id].concat(TIP_FALLBACKS.filter(item => item !== id));
    const attempt = index => {
        if (index >= candidates.length) return Promise.resolve([]);
        const item = SOURCES.find(source => source.id === candidates[index]);
        if (!item || !item.tipSearch) return attempt(index + 1);
        return Promise.resolve(item.tipSearch.search(text)).then(list => {
            const words = normalizeTipList(list);
            return words.length > 0 ? words : attempt(index + 1);
        }).catch(() => attempt(index + 1));
    };
    return attempt(0);
}

// 输入被清空或切换音源时中止上一次联想请求
function cancelTipSearch(id) {
    const ids = [id].concat(TIP_FALLBACKS);
    ids.forEach(item => {
        const source = SOURCES.find(target => target.id === item);
        if (source && source.tipSearch && typeof source.tipSearch.cancelTipSearch === 'function') {
            source.tipSearch.cancelTipSearch();
        }
    });
}

// 歌词：返回 { lyric, tlyric, lxlyric }，lyric 为标准 LRC 文本。
// 网易（eapi 加密）与咪咕（TEA 解密）在浏览器端不稳定，
// 因此当前平台失败时按候选顺序换平台重新搜索歌曲再取歌词。
const LYRIC_FALLBACKS = ['kg', 'tx'];
let lyricSeq = 0;
let lyricRequests = [];

function normalizeLyric(info) {
    const data = info || {};
    return {
        lyric: typeof data.lyric === 'string' ? data.lyric : '',
        tlyric: typeof data.tlyric === 'string' ? data.tlyric : '',
        lxlyric: typeof data.lxlyric === 'string' ? data.lxlyric : ''
    };
}

function requestLyric(id, song, register) {
    const api = LYRIC_APIS[id];
    if (!api) return Promise.reject(new Error('不支持的歌词源：' + id));
    const obj = api(song);
    if (!obj) return Promise.reject(new Error('歌词源未返回请求'));
    if (register && typeof obj.cancelHttp === 'function') register(obj);
    return Promise.resolve(obj.promise || obj);
}

// 跨平台取歌词时，歌曲信息必须换成目标平台的搜索结果
function findSongFor(id, keyword) {
    return search(id, keyword, 1, 5).then(result => {
        const list = result && Array.isArray(result.list) ? result.list : [];
        if (list.length === 0) return Promise.reject(new Error('未找到匹配歌曲'));
        return list[0];
    });
}

function cancelLyric() {
    lyricSeq += 1;
    const list = lyricRequests;
    lyricRequests = [];
    list.forEach(obj => {
        try {
            if (obj && typeof obj.cancelHttp === 'function') obj.cancelHttp();
        } catch (e) {
        }
    });
}

// isCancelled 用于丢弃过期回包，register 用于登记可取消的请求对象
function runLyricChain(id, songInfo, isCancelled, register) {
    const keyword = [songInfo.name, songInfo.singer].filter(Boolean).join(' ');
    const candidates = [id].concat(LYRIC_FALLBACKS.filter(item => item !== id));

    const attempt = index => {
        if (isCancelled()) return Promise.reject(new Error('歌词请求已取消'));
        if (index >= candidates.length) return Promise.reject(new Error('歌词获取失败'));
        const candidate = candidates[index];
        const songTask = index === 0 ? Promise.resolve(songInfo) : findSongFor(candidate, keyword);
        return songTask
            .then(song => {
                if (isCancelled()) return Promise.reject(new Error('歌词请求已取消'));
                return requestLyric(candidate, song, register);
            })
            .then(info => {
                const result = normalizeLyric(info);
                if (!result.lyric && !result.lxlyric) return attempt(index + 1);
                return result;
            })
            .catch(err => {
                if (isCancelled()) return Promise.reject(new Error('歌词请求已取消'));
                if (index >= candidates.length - 1) return Promise.reject(err);
                return attempt(index + 1);
            });
    };

    return attempt(0);
}

function getLyric(id, songInfo) {
    if (!songInfo) return Promise.reject(new Error('缺少歌曲信息'));
    cancelLyric();
    const token = lyricSeq;
    return runLyricChain(id, songInfo, () => token !== lyricSeq, obj => lyricRequests.push(obj));
}

// 独立取词：不打断正在进行的歌词请求，供下载等旁路任务使用
function getLyricOnce(id, songInfo) {
    if (!songInfo) return Promise.reject(new Error('缺少歌曲信息'));
    return runLyricChain(id, songInfo, () => false, null);
}

const musicSdk = {
    version: '2.12.6',
    sources: SOURCES.map(item => ({
        id: item.id,
        name: item.name,
        tipSearch: !!item.tipSearch,
        lyric: !!LYRIC_APIS[item.id],
        songList: !!SONG_LIST_APIS[item.id]
    })),
    kw,
    kg,
    tx,
    wy,
    mg,
    search,
    searchAll,
    tipSearch,
    cancelTipSearch,
    getLyric,
    getLyricOnce,
    cancelLyric,
    getSongListSorts,
    getSongListTags,
    getSongLists,
    getSongListDetail,
    searchSongLists
};

globalThis.musicSdk = musicSdk;

export default musicSdk;