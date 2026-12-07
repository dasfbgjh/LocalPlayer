import { httpFetch } from '../lx/src/renderer/utils/request';
import { formatPlayCount } from '../lx/src/renderer/utils/index';
import { eapiRequest } from '../lx/src/renderer/utils/musicSdk/wy/utils/index';
import wySongList from '../lx/src/renderer/utils/musicSdk/wy/songList';

// 网易的歌单列表、分类、热门标签走 weapi，需要 RSA 公钥加密，浏览器环境无法提供；
// 这里改用同一后端的明文 api 接口，返回字段与 weapi 完全一致
const PLAYLIST_API = 'https://music.163.com/api/playlist';
const SONG_BATCH = 200;
const HEADERS = {
    Referer: 'https://music.163.com/'
};

function getTag(tryNum = 0) {
    if (tryNum > 2) return Promise.reject(new Error('try max num'));
    return httpFetch(PLAYLIST_API + '/catalogue', { headers: HEADERS }).promise.then(({ body }) => {
        if (body.code !== wySongList.successCode) return getTag(tryNum + 1);
        return wySongList.filterTagInfo(body);
    });
}

function getHotTag(tryNum = 0) {
    if (tryNum > 2) return Promise.reject(new Error('try max num'));
    return httpFetch(PLAYLIST_API + '/hottags', { headers: HEADERS }).promise.then(({ body }) => {
        if (body.code !== wySongList.successCode) return getHotTag(tryNum + 1);
        return wySongList.filterHotTagInfo(body.tags || []);
    });
}

function getList(sortId, tagId, page, tryNum = 0) {
    if (tryNum > 2) return Promise.reject(new Error('try max num'));
    const limit = wySongList.limit_list;
    const target = page > 0 ? page : 1;
    const query = [
        'cat=' + encodeURIComponent(tagId || '全部'),
        'order=' + encodeURIComponent(sortId || 'hot'),
        'offset=' + limit * (target - 1),
        'limit=' + limit,
        'total=true'
    ];
    return httpFetch(PLAYLIST_API + '/list?' + query.join('&'), { headers: HEADERS }).promise.then(({ body }) => {
        if (body.code !== wySongList.successCode) return getList(sortId, tagId, page, tryNum + 1);
        return {
            list: wySongList.filterList(body.playlists || []),
            total: parseInt(body.total, 10) || 0,
            page: target,
            limit,
            source: 'wy'
        };
    });
}

// 歌单详情：linuxapi 转发接口在部分网络下不可用，改用 eapi（仅 AES，浏览器可算）
// 先取歌单信息与全部 trackIds，再按批取歌曲详情，最后交给原 filterListDetail 组装
function getListDetail(rawId) {
    return Promise.resolve(wySongList.getListId(rawId)).then(({ id }) => {
        return eapiRequest('/api/v3/playlist/detail', { id, n: 1000, s: 0 }).promise.then(({ body }) => {
            if (!body || body.code !== wySongList.successCode) throw new Error('获取歌单详情失败');
            const playlist = body.playlist || {};
            const trackIds = (playlist.trackIds || []).map(item => item.id);
            const tracks = [];
            const privileges = [];

            const loadBatch = index => {
                if (index >= trackIds.length) return Promise.resolve();
                const chunk = trackIds.slice(index, index + SONG_BATCH);
                return eapiRequest('/api/v3/song/detail', {
                    c: '[' + chunk.map(item => '{"id":' + item + '}').join(',') + ']',
                    ids: '[' + chunk.join(',') + ']'
                }).promise.then(({ body: songBody }) => {
                    if (!songBody || songBody.code !== wySongList.successCode) throw new Error('获取歌单歌曲失败');
                    tracks.push.apply(tracks, songBody.songs || []);
                    privileges.push.apply(privileges, songBody.privileges || []);
                    return loadBatch(index + SONG_BATCH);
                });
            };

            return loadBatch(0).then(() => {
                const list = wySongList.filterListDetail({ playlist: { tracks }, privileges });
                return {
                    list,
                    page: 1,
                    limit: list.length || 1,
                    total: list.length,
                    source: 'wy',
                    info: {
                        play_count: formatPlayCount(playlist.playCount),
                        name: playlist.name,
                        img: playlist.coverImgUrl,
                        desc: playlist.description,
                        author: playlist.creator && playlist.creator.nickname
                    }
                };
            });
        });
    });
}

const wySongListBrowser = Object.assign({}, wySongList, {
    getTag,
    getHotTag,
    getList,
    getListDetail
});

export default wySongListBrowser;