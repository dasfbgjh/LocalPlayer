(function () {
    'use strict';

    const lx = globalThis.lx;
    const lxHost = globalThis.lxHost;
    // 搜索统一由打包后的 musicSdk 完成，音源脚本只负责按 songmid 取播放地址
    const musicSdk = globalThis.musicSdk;
    // 音源脚本执行后应尽快上报 inited，超时视为无效音源
    const INIT_TIMEOUT = 8000;

    const els = {
        loading: document.getElementById('view-loading'),
        loadingText: document.getElementById('loading-text'),
        error: document.getElementById('view-error'),
        errorTitle: document.getElementById('error-title'),
        errorMessage: document.getElementById('error-message'),
        ready: document.getElementById('view-ready'),
        retry: document.getElementById('btn-retry'),
        manageError: document.getElementById('btn-manage-error'),
        searchInput: document.getElementById('search-input'),
        tipList: document.getElementById('tip-list'),
        searchBtn: document.getElementById('btn-search'),
        sourceRadios: document.getElementById('source-radios'),
        notice: document.getElementById('notice'),
        resultEmpty: document.getElementById('result-empty'),
        resultEmptyText: document.getElementById('result-empty-text'),
        resultList: document.getElementById('result-list'),
        pager: document.getElementById('pager'),
        pagerInfo: document.getElementById('pager-info'),
        prevBtn: document.getElementById('btn-prev'),
        nextBtn: document.getElementById('btn-next'),
        playerCard: document.getElementById('player-card'),
        player: document.getElementById('player'),
        nowTitle: document.getElementById('now-title'),
        nowSub: document.getElementById('now-sub'),
        cover: document.getElementById('pc-cover'),
        coverNote: document.getElementById('pc-cover-note'),
        coverImg: document.getElementById('pc-cover-img'),
        playBtn: document.getElementById('btn-play'),
        lyricBtn: document.getElementById('btn-lyric'),
        lyricPanel: document.getElementById('lyric-panel'),
        lyricList: document.getElementById('lyric-list'),
        lyricEmpty: document.getElementById('lyric-empty'),
        progress: document.getElementById('progress'),
        progressFill: document.getElementById('progress-fill'),
        timeCur: document.getElementById('time-cur'),
        timeDur: document.getElementById('time-dur'),
        qualitySheet: document.getElementById('quality-sheet'),
        qualitySong: document.getElementById('quality-song'),
        qualityOptions: document.getElementById('quality-options'),
        qualityCancel: document.getElementById('btn-quality-cancel'),
        qualityConfirm: document.getElementById('btn-quality-confirm'),
        modeSearch: document.getElementById('mode-search'),
        modePlaylist: document.getElementById('mode-playlist'),
        searchPanel: document.getElementById('search-panel'),
        playlistPanel: document.getElementById('playlist-panel'),
        detailPanel: document.getElementById('detail-panel'),
        plSorts: document.getElementById('pl-sorts'),
        plTags: document.getElementById('pl-tags'),
        plSearchInput: document.getElementById('pl-search-input'),
        plSearchBtn: document.getElementById('btn-pl-search'),
        plEmpty: document.getElementById('pl-empty'),
        plEmptyText: document.getElementById('pl-empty-text'),
        plList: document.getElementById('pl-list'),
        plPager: document.getElementById('pl-pager'),
        plPagerInfo: document.getElementById('pl-pager-info'),
        plPrev: document.getElementById('btn-pl-prev'),
        plNext: document.getElementById('btn-pl-next'),
        detailBack: document.getElementById('btn-detail-back'),
        detailHead: document.getElementById('detail-head'),
        detailCoverNote: document.getElementById('detail-cover-note'),
        detailCoverImg: document.getElementById('detail-cover-img'),
        detailName: document.getElementById('detail-name'),
        detailSub: document.getElementById('detail-sub'),
        detailDesc: document.getElementById('detail-desc'),
        detailEmpty: document.getElementById('detail-empty'),
        detailEmptyText: document.getElementById('detail-empty-text'),
        detailList: document.getElementById('detail-list'),
        detailPager: document.getElementById('detail-pager'),
        detailPagerInfo: document.getElementById('detail-pager-info'),
        detailPrev: document.getElementById('btn-detail-prev'),
        detailNext: document.getElementById('btn-detail-next')
    };

    let hostSources = [];// 宿主下发的音源：[{ id, name, code }]
    let selectedId = null;// 宿主记录的选中音源 id
    let currentSource = null;// 正在执行的音源
    let initTimer = null;// 等待音源上报 inited 的计时器
    let sourceKeys = [];// 音源脚本上报的平台标识，如 kw / tx
    let sourceMeta = {};// 平台标识 -> { name, actions, qualitys }
    let searchKeys = [];// 音源支持且 musicSdk 可搜索的平台
    let activeKey = '';// 当前搜索平台，同时作为 musicUrl 请求的 source
    let songs = [];// 当前搜索结果
    let playingIndex = -1;
    let searchToken = 0;// 丢弃过期搜索的回包
    let searchKeyword = '';// 当前搜索关键词，翻页时复用
    let page = 1;// 当前页码
    let allPage = 1;// 搜索结果总页数
    let total = 0;// 搜索结果总数
    let paging = false;// 正在加载某一页
    let playToken = 0;// 丢弃过期播放地址的回包
    let unmuteBlocked = false;// 浏览器因缺少用户手势拒绝取消静音
    let seeking = false;// 是否正在拖动进度条
    let tipTimer = null;// 联想请求的防抖计时器
    let tipToken = 0;// 丢弃过期联想请求的回包
    let tipWords = [];// 当前下拉中的联想词
    let tipIndex = -1;// 键盘高亮的下标
    let tipPressing = false;// 手指正按在联想词上，期间不允许因失焦收起下拉
    let lastTipSelectAt = 0;// 最近一次点选联想词的时间，用于拦截穿透点击
    let currentSong = null;// 正在播放/加载的歌曲，歌词面板展开时按它取词
    let lyricToken = 0;// 丢弃过期歌词请求的回包
    let lyricLines = [];// 解析后的歌词：[{ time, text }]
    let lyricNodes = [];// 歌词行对应的 DOM，避免每帧重建
    let lyricIndex = -1;// 当前高亮的歌词下标
    let lyricHoldUntil = 0;// 用户手动滚动歌词时暂停自动定位

    // ---------- 歌单 ----------
    let mode = 'search';// 当前页签：search / playlist
    let plInited = false;// 是否已加载过分类标签
    let plSorts = [];// 排序方式 [{ name, id }]
    let plSortId = '';// 当前排序 id
    let plTagId = '';// 当前分类 id，空串表示全部
    let plKeyword = '';// 非空时列表来自歌单搜索
    let plItems = [];// 当前页歌单
    let plPage = 1;
    let plAllPage = 1;
    let plTotal = 0;
    let plLoading = false;
    let plListToken = 0;// 丢弃过期歌单列表回包
    let plTagToken = 0;// 丢弃过期标签回包

    // 歌单详情
    let detailOpen = false;
    let detailId = '';
    let detailInfo = null;
    let detailSongs = [];
    let detailPage = 1;
    let detailAllPage = 1;
    let detailTotal = 0;
    let detailLoading = false;
    let detailToken = 0;

    // 当前正在展示的歌曲列表：搜索结果或歌单详情，播放/下载都按它取下标
    let listSongs = [];
    let listOffset = 0;
    let listContainer = null;

    function describe(err) {
        if (!err) return '未知错误';
        if (typeof err === 'string') return err;
        return err.message || String(err);
    }

    function post(payload) {
        try {
            window.LxHost.postMessage(JSON.stringify(payload));
        } catch (e) {
        }
    }

    function showView(name) {
        els.loading.hidden = name !== 'loading';
        els.error.hidden = name !== 'error';
        els.ready.hidden = name !== 'ready';
    }

    function isLoading() {
        return !els.loading.hidden;
    }

    function setNotice(text) {
        els.notice.textContent = text || '';
        els.notice.hidden = !text;
    }

    function showError(title, message) {
        if (initTimer) {
            clearTimeout(initTimer);
            initTimer = null;
        }
        stopPlayer();
        els.errorTitle.textContent = title;
        els.errorMessage.textContent = message || '';
        showView('error');
        console.error('' + title + (message ? '：' + message : ''));
    }

    // 封面：有专辑图就显示图片，加载失败或没有图时退回音符占位
    function resetCover() {
        els.coverImg.onload = null;
        els.coverImg.onerror = null;
        els.coverImg.removeAttribute('src');
        els.coverImg.hidden = true;
        els.coverNote.hidden = false;
    }

    function setCover(song) {
        const url = coverOf(song);
        resetCover();
        if (!url) return;

        els.coverImg.onload = function () {
            els.coverImg.hidden = false;
            els.coverNote.hidden = true;
        };
        els.coverImg.onerror = function () {
            // 图片地址失效时保持音符占位，不影响播放
            resetCover();
        };
        // 图片就绪前先留着音符，避免圆形封面出现空白
        els.coverImg.src = url;
    }

    function stopPlayer() {
        playToken += 1;
        playingIndex = -1;
        currentSong = null;
        clearLyric();
        releaseCurrentAudio();
        els.playerCard.hidden = true;
        resetPlayerUi();
        resetCover();
        markPlaying(-1);
    }

    function formatTime(seconds) {
        if (!isFinite(seconds) || seconds <= 0) return '00:00';
        const total = Math.floor(seconds);
        const m = Math.floor(total / 60);
        const s = total % 60;
        const pad = function (n) {
            return n < 10 ? '0' + n : String(n);
        };
        return pad(m) + ':' + pad(s);
    }

    // 进度条与时间文本跟随 currentTime / duration 更新
    function updateProgress() {
        const player = els.player;
        const duration = player.duration;
        const ratio = isFinite(duration) && duration > 0
            ? Math.min(1, player.currentTime / duration)
            : 0;
        els.progressFill.style.width = (ratio * 100) + '%';
        els.timeCur.textContent = formatTime(player.currentTime);
        els.timeDur.textContent = formatTime(duration);
    }

    // 播放按钮图标与封面旋转随播放状态切换
    function updatePlayState() {
        const playing = !els.player.paused;
        els.playBtn.textContent = playing ? '❚❚' : '▶';
        els.playBtn.classList.toggle('playing', playing);
        els.cover.classList.toggle('spinning', playing);
    }

    function resetPlayerUi() {
        els.progressFill.style.width = '0%';
        els.timeCur.textContent = '00:00';
        els.timeDur.textContent = '00:00';
        els.playBtn.textContent = '▶';
        els.playBtn.classList.remove('playing');
        els.cover.classList.remove('spinning');
    }

    // ---------- 歌词 ----------

    // 标准 LRC：[mm:ss.xx]文本，一行可带多个时间标签
    const LRC_TIME = /\[(\d{1,3}):(\d{1,2}(?:\.\d{1,3})?)\]/g;
    // 逐字歌词在每行文本里插入 <偏移,时长> 标注，渲染前需剔除
    const WORD_TAG = /<[^<>]*>/g;

    function parseLrc(text) {
        const lines = [];
        String(text || '').replace(WORD_TAG, '').split(/\r?\n/).forEach(function (raw) {
            LRC_TIME.lastIndex = 0;
            const tags = [];
            let match = LRC_TIME.exec(raw);
            while (match !== null) {
                tags.push(parseInt(match[1], 10) * 60 + parseFloat(match[2]));
                match = LRC_TIME.exec(raw);
            }
            if (tags.length === 0) return;
            const content = raw.replace(LRC_TIME, '').trim();
            if (!content) return;
            tags.forEach(function (time) {
                lines.push({ time: time, text: content });
            });
        });
        lines.sort(function (a, b) {
            return a.time - b.time;
        });
        return lines;
    }

    // 优先用标准歌词，缺失时退回逐字歌词（lxlyric 同样是 LRC 结构，只是多了逐字标注）
    function pickLyric(info) {
        const data = info || {};
        if (data.lyric) return data.lyric;
        if (data.lxlyric) return data.lxlyric;
        return '';
    }

    function setLyricEmpty(text) {
        els.lyricList.hidden = true;
        els.lyricEmpty.hidden = false;
        els.lyricEmpty.textContent = text || '暂无歌词';
    }

    function clearLyric() {
        lyricToken += 1;
        lyricLines = [];
        lyricNodes = [];
        lyricIndex = -1;
        els.lyricList.innerHTML = '';
        setLyricEmpty('暂无歌词');
        if (musicSdk && typeof musicSdk.cancelLyric === 'function') musicSdk.cancelLyric();
    }

    function renderLyric(lines) {
        lyricLines = lines;
        lyricNodes = [];
        lyricIndex = -1;
        els.lyricList.innerHTML = '';

        lines.forEach(function (line) {
            const node = document.createElement('div');
            node.className = 'lyric-line';
            node.textContent = line.text;
            node.addEventListener('click', function () {
                // 点击歌词行直接跳到该句，时长未就绪时忽略
                if (isFinite(els.player.duration) && els.player.duration > 0) {
                    els.player.currentTime = Math.min(line.time, els.player.duration - 0.1);
                    updateProgress();
                    syncLyric();
                }
            });
            els.lyricList.appendChild(node);
            lyricNodes.push(node);
        });

        els.lyricEmpty.hidden = true;
        els.lyricList.hidden = false;
        syncLyric(true);
    }

    // 按播放进度定位当前歌词，并滚动到面板中部
    function syncLyric(force) {
        if (lyricLines.length === 0 || els.lyricPanel.hidden) return;
        const time = els.player.currentTime || 0;
        let index = -1;
        for (let i = 0; i < lyricLines.length; i += 1) {
            if (lyricLines[i].time <= time) index = i;
            else break;
        }
        if (index === lyricIndex && !force) return;

        if (lyricIndex >= 0 && lyricNodes[lyricIndex]) {
            lyricNodes[lyricIndex].classList.remove('active');
        }
        lyricIndex = index;
        const node = lyricNodes[index];
        if (!node) return;

        node.classList.add('active');
        if (Date.now() < lyricHoldUntil) return;

        const target = Math.max(0, node.offsetTop - els.lyricPanel.clientHeight / 2 + node.offsetHeight / 2);
        if (typeof els.lyricPanel.scrollTo === 'function') {
            els.lyricPanel.scrollTo({ top: target, behavior: 'smooth' });
        } else {
            els.lyricPanel.scrollTop = target;
        }
    }

    function loadLyric(song) {
        lyricToken += 1;
        const token = lyricToken;
        lyricLines = [];
        lyricNodes = [];
        lyricIndex = -1;
        els.lyricList.innerHTML = '';

        if (!musicSdk || typeof musicSdk.getLyric !== 'function') {
            setLyricEmpty('暂无歌词');
            return;
        }

        setLyricEmpty('正在加载歌词…');
        const source = song.source || activeKey;
        console.log('获取歌词：' + song.name + ' / ' + source);

        musicSdk.getLyric(source, song).then(function (info) {
            if (token !== lyricToken) return;
            const lines = parseLrc(pickLyric(info));
            if (lines.length === 0) {
                setLyricEmpty('暂无歌词');
                return;
            }
            renderLyric(lines);
            console.log('歌词就绪：' + lines.length + ' 行');
        }).catch(function (err) {
            if (token !== lyricToken) return;
            setLyricEmpty('暂无歌词');
            console.warn('歌词获取失败：' + describe(err));
        });
    }

    function setLyricPanel(open) {
        els.lyricPanel.hidden = !open;
        els.lyricBtn.classList.toggle('active', open);
        if (!open) return;

        if (lyricLines.length > 0) {
            syncLyric(true);
            return;
        }
        if (currentSong) loadLyric(currentSong);
    }

    function seekTo(clientX) {
        const player = els.player;
        const duration = player.duration;
        if (!isFinite(duration) || duration <= 0) return;
        const rect = els.progress.getBoundingClientRect();
        if (rect.width <= 0) return;
        const ratio = Math.min(1, Math.max(0, (clientX - rect.left) / rect.width));
        player.currentTime = duration * ratio;
        updateProgress();
    }

    function findSource(id) {
        for (let i = 0; i < hostSources.length; i += 1) {
            if (hostSources[i].id === id) return hostSources[i];
        }
        return null;
    }

    function runScript(code) {
        const script = document.createElement('script');
        script.textContent = '(function () {\n' + code + '\n}).call(globalThis);';
        document.body.appendChild(script);
        document.body.removeChild(script);
    }

    // 从脚本头部注释里读取 @name / @version 等元信息，脚本会通过 lx.currentScriptInfo 读取
    function parseScriptMeta(code) {
        const meta = {};
        const block = /\/\*[\s\S]*?\*\//.exec(String(code || '').slice(0, 4096));
        if (!block) return meta;

        block[0].split(/\r?\n/).forEach(function (line) {
            const found = /@(\w+)\s+([^@*]*)/.exec(line);
            if (!found) return;
            const value = found[2].trim();
            if (value) meta[found[1].toLowerCase()] = value;
        });
        return meta;
    }

    // 执行当前选中的音源脚本，等待其上报 inited
    function execute() {
        if (initTimer) {
            clearTimeout(initTimer);
            initTimer = null;
        }
        sourceKeys = [];
        sourceMeta = {};
        searchKeys = [];
        activeKey = '';
        songs = [];
        searchToken += 1;
        stopPlayer();
        setNotice('');
        cancelTips();
        els.resultList.innerHTML = '';
        showEmpty('');
        els.sourceRadios.innerHTML = '';
        resetPlaylistState();
        lxHost.resetSource();

        currentSource = findSource(selectedId);
        if (!currentSource) {
            showError('未选择音源', '请点击「管理音源」选中一个音源');
            return;
        }

        showView('loading');
        els.loadingText.textContent = '正在加载音源：' + currentSource.name;
        console.log('执行音源：' + currentSource.name);

        // 部分音源会校验 rawScript 的 md5 或读取 version 作为请求头
        const meta = parseScriptMeta(currentSource.code);
        lxHost.setScriptInfo({
            name: meta.name || currentSource.name,
            description: meta.description || '',
            version: meta.version || '',
            author: meta.author || '',
            homepage: meta.homepage || '',
            rawScript: currentSource.code
        });

        initTimer = setTimeout(function () {
            initTimer = null;
            showError('音源初始化超时', '音源脚本未上报初始化结果，可能不是有效的自定义源脚本');
        }, INIT_TIMEOUT);

        try {
            runScript(currentSource.code);
        } catch (e) {
            showError('音源执行失败', describe(e));
        }
    }

    // 音源初始化结果
    lxHost.onInited(function (data) {
        // 超时后到达的 inited 不再处理
        if (initTimer === null) return;
        clearTimeout(initTimer);
        initTimer = null;

        if (!data || typeof data !== 'object') {
            showError('音源初始化失败', '音源未上报有效的初始化信息');
            return;
        }
        // 洛雪音乐的 inited 不强制要求 status 字段，只有显式失败才报错
        if (data.status === false) {
            showError('音源初始化失败', data.message || '音源上报了失败状态');
            return;
        }

        const list = data.sources || {};
        const keys = Object.keys(list);
        const usable = [];

        keys.forEach(function (key) {
            const item = list[key] || {};
            const actions = Array.isArray(item.actions) ? item.actions : ['musicUrl'];
            if (actions.indexOf('musicUrl') < 0) return;
            usable.push(key);
            sourceMeta[key] = {
                name: item.name || key,
                actions: actions,
                qualitys: Array.isArray(item.qualitys) ? item.qualitys : []
            };
        });

        if (usable.length === 0) {
            showError('音源不可用', '音源未上报支持 musicUrl 的平台，无法获取播放地址');
            return;
        }
        if (!musicSdk || typeof musicSdk.search !== 'function') {
            showError('搜索模块未加载', 'music_sdk.js 未正确执行，请检查页面资源');
            return;
        }

        sourceKeys = usable;
        // 只有音源声明支持、且 musicSdk 能搜索的平台才能用于搜索并回取播放地址
        const sdkIds = musicSdk.sources.map(function (item) {
            return item.id;
        });
        searchKeys = usable.filter(function (key) {
            return sdkIds.indexOf(key) >= 0;
        });
        if (searchKeys.length === 0) {
            showError('音源不可用', '音源支持的平台（' + usable.join('、') + '）不在内置搜索源范围内');
            return;
        }

        activeKey = searchKeys[0];
        renderSearchSources();
        showView('ready');
        // 音源切换后歌单分类与列表都已失效，停留在歌单页时重新拉取
        if (mode === 'playlist') ensurePlaylist();
        console.log('音源就绪：' + usable.map(function (key) {
            return sourceMeta[key].name + '(' + key + ')';
        }).join('、'));
    });

    lxHost.onUpdateAlert(function (data) {
        console.warn('音源提示：' + JSON.stringify(data));
    });

    // 搜索源单选框：只列出音源声明支持且 musicSdk 可搜索的平台
    function renderSearchSources() {
        els.sourceRadios.innerHTML = '';
        searchKeys.forEach(function (key) {
            const label = document.createElement('label');
            label.className = 'source-radio';

            const radio = document.createElement('input');
            radio.type = 'radio';
            radio.name = 'search-source';
            radio.value = key;
            radio.checked = key === activeKey;

            const text = document.createElement('span');
            text.textContent = sourceMeta[key] ? sourceMeta[key].name : key;

            label.appendChild(radio);
            label.appendChild(text);
            els.sourceRadios.appendChild(label);
        });
        syncPlaylistTab();
    }

    // 歌单页签只在当前音源内置了歌单能力时可用，不支持时退回搜索页
    function syncPlaylistTab() {
        const meta = musicSdk.sources.find(function (item) {
            return item.id === activeKey;
        });
        const supported = !!(meta && meta.songList) && typeof musicSdk.getSongListTags === 'function';
        els.modePlaylist.disabled = !supported;
        if (!supported && mode === 'playlist') setMode('search');
    }

    // 音质高低顺序，用于把可用音质排序后取最低一档
    const QUALITY_RANK = {
        '128k': 0,
        '320k': 1,
        'flac': 2,
        'flac24bit': 3,
        'hires': 4,
        'atmos': 5,
        'atmos_plus': 6,
        'master': 7
    };

    function rankOf(quality) {
        const rank = QUALITY_RANK[quality];
        return typeof rank === 'number' ? rank : 99;
    }

    // 音源声明的音质不一定覆盖歌曲实际可用的音质，按歌曲的 _types 收敛后取最低一档
    function qualityForSong(song) {
        const available = song && song._types ? Object.keys(song._types) : [];
        if (available.length > 0) {
            return available.slice().sort(function (a, b) {
                return rankOf(a) - rankOf(b);
            })[0];
        }

        const declared = sourceMeta[activeKey] ? sourceMeta[activeKey].qualitys : [];
        if (declared.length === 0) return '128k';
        return declared.slice().sort(function (a, b) {
            return rankOf(a) - rankOf(b);
        })[0];
    }

    // 宿主下发音源列表后的入口
    window.__lxSources = function (payload) {
        const data = payload || {};
        hostSources = Array.isArray(data.sources) ? data.sources : [];
        selectedId = data.selectedId || null;

        if (hostSources.length === 0) {
            showError('还没有音源', '点击「管理音源」添加自定义源脚本后再试');
            return;
        }
        if (!selectedId) {
            showError('未选择音源', '请点击「管理音源」选中一个音源');
            return;
        }
        execute();
    };

    // 音源脚本内的异常不会进入 try/catch，统一在全局捕获
    window.addEventListener('error', function (event) {
        const message = event && event.message ? event.message : '未知错误';
        if (isLoading()) showError('音源执行失败', message);
        else console.error('脚本异常：' + message);
    });

    window.addEventListener('unhandledrejection', function (event) {
        console.warn('未处理的异步异常：' + describe(event && event.reason));
    });

    els.retry.addEventListener('click', execute);

    els.manageError.addEventListener('click', function () {
        post({ type: 'openSourceManager' });
    });

    // 空列表时展示占位提示，列表有内容时隐藏占位并显示结果
    function showEmpty(text) {
        els.resultEmptyText.textContent = text || '输入关键词，搜索歌曲、歌手';
        els.resultEmpty.hidden = false;
        els.resultList.hidden = true;
    }

    function hideEmpty() {
        els.resultEmpty.hidden = true;
        els.resultList.hidden = false;
    }

    function setSearching(busy) {
        els.searchBtn.disabled = busy;
        els.searchInput.disabled = busy;
    }

    // 联想词下拉：与洛雪一致，输入停顿后请求，切词/清空时丢弃过期回包
    function hideTips() {
        els.tipList.hidden = true;
        els.tipList.innerHTML = '';
        tipWords = [];
        tipIndex = -1;
        tipPressing = false;
    }

    function highlightTip(index) {
        const items = els.tipList.children;
        for (let i = 0; i < items.length; i += 1) {
            items[i].className = i === index ? 'tip-item active' : 'tip-item';
        }
        tipIndex = index;
    }

    function chooseTip(word) {
        lastTipSelectAt = Date.now();
        els.searchInput.value = word;
        hideTips();
        doSearch();
    }

    function renderTips(list) {
        els.tipList.innerHTML = '';
        tipWords = list;
        tipIndex = -1;
        if (list.length === 0) {
            hideTips();
            return;
        }

        list.forEach(function (word) {
            const item = document.createElement('li');
            item.className = 'tip-item';
            item.textContent = word;
            // 按下阶段只做记录，先不收起下拉。
            // 下拉一旦在按下时就消失，手指抬起后浏览器补发的 click
            // 会落到原本被下拉盖住的音源单选框上，导致误选音源。
            item.addEventListener('pointerdown', function (event) {
                event.preventDefault();
                tipPressing = true;
            });
            // 下拉仍停在原位，click 必然落在这一项上，此时才选中并收起
            item.addEventListener('click', function (event) {
                event.preventDefault();
                event.stopPropagation();
                tipPressing = false;
                chooseTip(word);
            });
            els.tipList.appendChild(item);
        });
        els.tipList.hidden = false;
    }

    function requestTips() {
        if (!musicSdk || typeof musicSdk.tipSearch !== 'function') return;
        const text = els.searchInput.value.trim();
        if (!text) {
            hideTips();
            return;
        }

        const source = activeKey;
        tipToken += 1;
        const token = tipToken;
        musicSdk.tipSearch(source, text).then(function (list) {
            if (token !== tipToken) return;
            if (els.searchInput.value.trim() !== text) return;
            renderTips(list);
        }).catch(function (err) {
            if (token !== tipToken) return;
            // 联想失败不影响正常搜索，安静收起即可
            hideTips();
            console.warn('联想词获取失败：' + describe(err));
        });
    }

    function scheduleTips() {
        if (tipTimer) clearTimeout(tipTimer);
        tipTimer = setTimeout(function () {
            tipTimer = null;
            requestTips();
        }, 100);
    }

    function cancelTips() {
        if (tipTimer) {
            clearTimeout(tipTimer);
            tipTimer = null;
        }
        tipToken += 1;
        if (musicSdk && typeof musicSdk.cancelTipSearch === 'function' && activeKey) {
            musicSdk.cancelTipSearch(activeKey);
        }
        hideTips();
    }

    const PAGE_SIZE = 30;// 每页条数，与 musicSdk.search 的 limit 对应

    // 翻页栏：仅在有结果且多于一行时出现，加载中禁用按钮避免连点
    function updatePager() {
        const visible = songs.length > 0 && allPage > 1;
        els.pager.hidden = !visible;
        if (!visible) return;
        if (paging) {
            els.pagerInfo.textContent = '加载中…';
        } else {
            els.pagerInfo.textContent = total > 0
                ? '第 ' + page + ' / ' + allPage + ' 页 · 共 ' + total + ' 首'
                : '第 ' + page + ' / ' + allPage + ' 页';
        }
        els.prevBtn.disabled = paging || page <= 1;
        els.nextBtn.disabled = paging || page >= allPage;
    }

    function resetPager() {
        page = 1;
        allPage = 1;
        total = 0;
        paging = false;
        els.pager.hidden = true;
    }

    // 各平台回包字段不完全一致，缺 allPage / total 时按当前页条数推断
    function normalizePageInfo(result, targetPage, count) {
        const data = result || {};
        const allPageValue = Number(data.allPage);
        const totalValue = Number(data.total);
        const pages = allPageValue > 0 && isFinite(allPageValue)
            ? Math.floor(allPageValue)
            : (count < PAGE_SIZE ? targetPage : targetPage + 1);
        return {
            allPage: Math.max(1, pages),
            total: totalValue > 0 && isFinite(totalValue) ? Math.floor(totalValue) : 0
        };
    }

    // 拉取指定页并渲染；token 与当前 searchToken 不一致说明已有新搜索，丢弃本次回包
    function loadPage(targetPage, token) {
        const source = activeKey;
        const keyword = searchKeyword;
        paging = true;
        updatePager();
        setNotice('');

        musicSdk.search(source, keyword, targetPage, PAGE_SIZE).then(function (result) {
            if (token !== searchToken) return;
            // musicSdk 返回的歌曲已带有 source / songmid / types，可直接交给音源取地址
            songs = result && Array.isArray(result.list) ? result.list : [];
            page = targetPage;
            const info = normalizePageInfo(result, targetPage, songs.length);
            allPage = info.allPage;
            total = info.total;

            listSongs = songs;
            listOffset = (page - 1) * PAGE_SIZE;
            listContainer = els.resultList;
            renderSongs(els.resultList, listSongs, listOffset);
            // 翻页后列表已换，按当前播放歌曲重新定位高亮行
            playingIndex = currentSong ? listSongs.indexOf(currentSong) : -1;
            markPlaying(playingIndex);
            if (songs.length === 0) showEmpty('没有找到相关歌曲');
            else hideEmpty();
            if (targetPage > 1) els.resultList.scrollTop = 0;
            updatePager();
            console.log('搜索完成：第 ' + page + ' / ' + allPage + ' 页，' + songs.length + ' 首');
        }).catch(function (err) {
            if (token !== searchToken) return;
            if (targetPage > 1) setNotice('翻页失败：' + describe(err));
            else showEmpty('搜索失败：' + describe(err));
            console.error('搜索失败：' + describe(err));
        }).then(function () {
            if (token !== searchToken) return;
            paging = false;
            setSearching(false);
            updatePager();
        });
    }

    function doSearch() {
        const keyword = els.searchInput.value.trim();
        if (!keyword) {
            showEmpty('请输入要搜索的内容');
            resetPager();
            return;
        }
        hideTips();
        if (!musicSdk || typeof musicSdk.search !== 'function') {
            showEmpty('搜索模块未加载');
            return;
        }

        searchToken += 1;
        const token = searchToken;
        searchKeyword = keyword;
        songs = [];
        playingIndex = -1;
        els.resultList.innerHTML = '';
        showEmpty('正在搜索…');
        setSearching(true);
        resetPager();
        console.log('搜索：' + keyword + ' @ ' + activeKey);

        loadPage(1, token);
    }

    // 歌曲行渲染：搜索结果与歌单详情共用，offset 决定序号起点
    function renderSongs(container, list, offset) {
        container.innerHTML = '';
        list.forEach(function (song, index) {
            const row = document.createElement('div');
            row.className = 'song';

            const idx = document.createElement('div');
            idx.className = 'idx';
            // 序号跨页连续，翻页后接着上一页往下编号
            idx.textContent = String(offset + index + 1);

            const meta = document.createElement('div');
            meta.className = 'meta';

            const name = document.createElement('div');
            name.className = 'name';
            name.textContent = song.name || '未知歌曲';

            const sub = document.createElement('div');
            sub.className = 'sub';
            sub.textContent = [song.singer, song.albumName].filter(Boolean).join(' · ');

            meta.appendChild(name);
            meta.appendChild(sub);

            const dur = document.createElement('div');
            dur.className = 'dur';
            dur.textContent = song.interval || '--/--';

            const dl = document.createElement('button');
            dl.className = 'dl';
            dl.dataset.state = 'idle';
            dl.textContent = '↓';
            dl.title = '下载歌曲和歌词';
            dl.addEventListener('click', function (event) {
                event.stopPropagation();
                openQualitySheet(index, dl);
            });

            row.appendChild(idx);
            row.appendChild(meta);
            row.appendChild(dur);
            row.appendChild(dl);
            row.addEventListener('click', function () {
                playSong(index);
            });

            container.appendChild(row);
        });
    }

    function markPlaying(index) {
        if (!listContainer) return;
        const rows = listContainer.children;
        for (let i = 0; i < rows.length; i += 1) {
            rows[i].className = i === index ? 'song active' : 'song';
        }
    }

    // ---------- 歌单 ----------

    // 平台返回的 total 不一定可靠（咪咕列表固定返回 99999），过大时退回按本页条数推断下一页
    function computeAllPage(total, limit, count, targetPage) {
        // 本页没装满说明已经到底，total 再大也不再往下翻
        if (limit > 0 && count < limit) return targetPage;
        if (total > 0 && limit > 0 && total <= 10000) {
            return Math.max(targetPage, Math.ceil(total / limit));
        }
        if (limit > 0 && count >= limit) return targetPage + 1;
        return targetPage;
    }

    function formatCount(value) {
        if (value === undefined || value === null || value === '') return '';
        const num = Number(value);
        // 部分平台已把播放量格式化成“3.5万”这类文本，直接沿用
        if (!isFinite(num) || num <= 0) return typeof value === 'string' ? value : '';
        if (num >= 100000000) return (num / 100000000).toFixed(1) + '亿';
        if (num >= 10000) return (num / 10000).toFixed(1) + '万';
        return String(num);
    }

    function makeChip(text, active, onClick) {
        const chip = document.createElement('button');
        chip.type = 'button';
        chip.className = active ? 'chip active' : 'chip';
        chip.textContent = text;
        chip.addEventListener('click', onClick);
        return chip;
    }

    function showPlEmpty(text) {
        els.plEmpty.hidden = false;
        els.plEmptyText.textContent = text || '';
    }

    function hidePlEmpty() {
        els.plEmpty.hidden = true;
    }

    function showDetailEmpty(text) {
        els.detailEmpty.hidden = false;
        els.detailEmptyText.textContent = text || '';
    }

    function hideDetailEmpty() {
        els.detailEmpty.hidden = true;
    }

    function updatePlPager() {
        els.plPager.hidden = plItems.length === 0;
        els.plPrev.disabled = plLoading || plPage <= 1;
        els.plNext.disabled = plLoading || plPage >= plAllPage;
        els.plPagerInfo.textContent = '第 ' + plPage + ' / ' + plAllPage + ' 页';
    }

    function updateDetailPager() {
        els.detailPager.hidden = detailSongs.length === 0;
        els.detailPrev.disabled = detailLoading || detailPage <= 1;
        els.detailNext.disabled = detailLoading || detailPage >= detailAllPage;
        els.detailPagerInfo.textContent = '第 ' + detailPage + ' / ' + detailAllPage + ' 页';
    }

    function renderSortChips() {
        els.plSorts.innerHTML = '';
        plSorts.forEach(function (sort) {
            els.plSorts.appendChild(makeChip(sort.name, String(sort.id) === String(plSortId), function () {
                if (String(sort.id) === String(plSortId)) return;
                plSortId = sort.id;
                // 选排序即退出搜索态，回到常规分类列表
                plKeyword = '';
                els.plSearchInput.value = '';
                renderSortChips();
                loadSongLists(1);
            }));
        });
    }

    // 热门标签和各分类的标签合并到一行横向滚动，热门的排在前面
    function renderTagChips(data) {
        els.plTags.innerHTML = '';
        const tags = [{ id: '', name: '全部' }];
        const seen = {};
        function collect(list) {
            (list || []).forEach(function (tag) {
                if (!tag || tag.id === undefined || tag.id === null) return;
                const key = String(tag.id);
                if (seen[key]) return;
                seen[key] = true;
                tags.push(tag);
            });
        }
        // 各平台的热门标签有的直接给数组，有的包在 list 里，两种都兼容
        if (data && data.hotTag) collect(Array.isArray(data.hotTag) ? data.hotTag : data.hotTag.list);
        if (data && Array.isArray(data.tags)) {
            data.tags.forEach(function (group) { collect(group.list); });
        }

        tags.forEach(function (tag) {
            els.plTags.appendChild(makeChip(tag.name, String(tag.id) === String(plTagId), function () {
                if (String(tag.id) === String(plTagId)) return;
                plTagId = tag.id;
                plKeyword = '';
                els.plSearchInput.value = '';
                renderTagChips(data);
                loadSongLists(1);
            }));
        });
    }

    function loadSongListTags() {
        const source = activeKey;
        const token = ++plTagToken;
        if (typeof musicSdk.getSongListTags !== 'function') {
            showPlEmpty('当前音源不支持歌单');
            return;
        }
        showPlEmpty('正在加载歌单分类…');
        Promise.resolve(musicSdk.getSongListTags(source)).then(function (data) {
            if (token !== plTagToken) return;
            const sorts = typeof musicSdk.getSongListSorts === 'function' ? musicSdk.getSongListSorts(source) : null;
            plSorts = Array.isArray(sorts) && sorts.length > 0 ? sorts : [{ name: '默认', id: '' }];
            plSortId = plSorts[0].id;
            plTagId = '';
            renderSortChips();
            renderTagChips(data);
            loadSongLists(1);
        }).catch(function (err) {
            if (token !== plTagToken) return;
            // 分类接口失败时仍按默认排序拉一次列表，避免整页不可用
            plSorts = [{ name: '默认', id: '' }];
            plSortId = '';
            plTagId = '';
            renderSortChips();
            renderTagChips(null);
            console.warn('歌单分类加载失败：' + describe(err));
            loadSongLists(1);
        });
    }

    function loadSongLists(targetPage) {
        if (!activeKey) return;
        const keyword = plKeyword;
        const needSearch = keyword && typeof musicSdk.searchSongLists === 'function';
        if (!needSearch && typeof musicSdk.getSongLists !== 'function') {
            showPlEmpty('当前音源不支持歌单');
            return;
        }
        const token = ++plListToken;
        plLoading = true;
        hidePlEmpty();
        updatePlPager();

        const task = needSearch
            ? musicSdk.searchSongLists(activeKey, keyword, targetPage, 30)
            : musicSdk.getSongLists(activeKey, plSortId, plTagId, targetPage);

        Promise.resolve(task).then(function (result) {
            if (token !== plListToken) return;
            plItems = result && Array.isArray(result.list) ? result.list : [];
            // 部分平台一次返回全部数据，以平台回报的页码为准，避免页码虚增
            plPage = result && result.page > 0 ? result.page : targetPage;
            const limit = result && result.limit > 0 ? result.limit : (plItems.length || 1);
            plTotal = result && result.total > 0 ? result.total : 0;
            plAllPage = computeAllPage(plTotal, limit, plItems.length, plPage);
            plLoading = false;

            renderPlItems();
            if (plItems.length === 0) showPlEmpty('没有找到歌单');
            updatePlPager();
            if (targetPage > 1) els.plList.scrollTop = 0;
        }).catch(function (err) {
            if (token !== plListToken) return;
            plLoading = false;
            plItems = [];
            els.plList.innerHTML = '';
            els.plPager.hidden = true;
            showPlEmpty('歌单加载失败：' + describe(err));
        });
    }

    function renderPlItems() {
        els.plList.innerHTML = '';
        plItems.forEach(function (item) {
            const row = document.createElement('div');
            row.className = 'pl-item';

            const cover = document.createElement('div');
            cover.className = 'pl-cover';
            cover.textContent = '♫';
            if (item.img) {
                const img = document.createElement('img');
                img.className = 'pl-cover-img';
                img.alt = '';
                img.src = item.img;
                img.addEventListener('error', function () {
                    if (img.parentNode === cover) cover.removeChild(img);
                    cover.textContent = '♫';
                });
                cover.textContent = '';
                cover.appendChild(img);
            }

            const meta = document.createElement('div');
            meta.className = 'pl-meta';

            const name = document.createElement('div');
            name.className = 'pl-name';
            name.textContent = item.name || '未命名歌单';

            const sub = document.createElement('div');
            sub.className = 'pl-sub';
            sub.textContent = [item.author, formatCount(item.play_count), item.total ? item.total + ' 首' : '']
                .filter(Boolean).join(' · ');

            meta.appendChild(name);
            meta.appendChild(sub);

            row.appendChild(cover);
            row.appendChild(meta);
            row.addEventListener('click', function () { openSongList(item); });
            els.plList.appendChild(row);
        });
    }

    function renderDetailHead(info) {
        if (!info) {
            els.detailHead.hidden = true;
            return;
        }
        els.detailHead.hidden = false;
        els.detailName.textContent = info.name || '歌单';
        els.detailSub.textContent = [info.author, formatCount(info.play_count), info.total ? '共 ' + info.total + ' 首' : '']
            .filter(Boolean).join(' · ');
        els.detailDesc.textContent = info.desc || '';
        els.detailDesc.hidden = !info.desc;

        els.detailCoverImg.hidden = true;
        els.detailCoverImg.removeAttribute('src');
        els.detailCoverNote.hidden = false;
        if (info.img) {
            els.detailCoverImg.onerror = function () {
                els.detailCoverImg.hidden = true;
                els.detailCoverNote.hidden = false;
            };
            els.detailCoverImg.src = info.img;
            els.detailCoverImg.hidden = false;
            els.detailCoverNote.hidden = true;
        }
    }

    function loadDetailPage(targetPage) {
        if (!detailId || !activeKey) return;
        if (typeof musicSdk.getSongListDetail !== 'function') {
            showDetailEmpty('当前音源不支持歌单详情');
            return;
        }
        const token = ++detailToken;
        detailLoading = true;
        hideDetailEmpty();
        updateDetailPager();

        Promise.resolve(musicSdk.getSongListDetail(activeKey, detailId, targetPage)).then(function (result) {
            if (token !== detailToken) return;
            detailSongs = result && Array.isArray(result.list) ? result.list : [];
            detailPage = result && result.page > 0 ? result.page : targetPage;
            if (result && result.info) {
                detailInfo = Object.assign({}, detailInfo || {}, result.info);
                renderDetailHead(detailInfo);
            }
            const limit = result && result.limit > 0 ? result.limit : (detailSongs.length || 1);
            detailTotal = result && result.total > 0 ? result.total : ((detailInfo && detailInfo.total) || 0);
            detailAllPage = computeAllPage(detailTotal, limit, detailSongs.length, detailPage);
            detailLoading = false;

            // 歌单详情直接复用搜索结果的歌曲行与播放、下载逻辑
            listSongs = detailSongs;
            listOffset = (detailPage - 1) * limit;
            listContainer = els.detailList;
            renderSongs(els.detailList, detailSongs, listOffset);
            playingIndex = currentSong ? listSongs.indexOf(currentSong) : -1;
            markPlaying(playingIndex);

            if (detailSongs.length === 0) showDetailEmpty('该歌单暂无歌曲');
            updateDetailPager();
            if (targetPage > 1) els.detailList.scrollTop = 0;
        }).catch(function (err) {
            if (token !== detailToken) return;
            detailLoading = false;
            detailSongs = [];
            els.detailList.innerHTML = '';
            els.detailPager.hidden = true;
            showDetailEmpty('歌单详情加载失败：' + describe(err));
        });
    }

    function openSongList(item) {
        if (!item || item.id === undefined || item.id === null) return;
        detailId = String(item.id);
        detailInfo = item;
        detailSongs = [];
        detailPage = 1;
        detailAllPage = 1;
        detailTotal = 0;
        detailLoading = false;
        detailToken += 1;

        detailOpen = true;
        els.playlistPanel.hidden = true;
        els.detailPanel.hidden = false;
        els.detailList.innerHTML = '';
        els.detailPager.hidden = true;
        renderDetailHead(item);
        showDetailEmpty('正在加载歌曲…');
        loadDetailPage(1);
    }

    function closeDetail() {
        detailOpen = false;
        detailId = '';
        detailToken += 1;
        detailLoading = false;
        els.detailPanel.hidden = true;
        els.detailList.innerHTML = '';
        els.detailPager.hidden = true;
        els.detailHead.hidden = true;
        if (mode === 'playlist') els.playlistPanel.hidden = false;
    }

    function doPlaylistSearch() {
        if (!activeKey) return;
        const keyword = els.plSearchInput.value.trim();
        if (keyword && typeof musicSdk.searchSongLists !== 'function') {
            showPlEmpty('当前音源不支持歌单搜索');
            return;
        }
        plKeyword = keyword;
        loadSongLists(1);
    }

    function resetPlaylistState() {
        plInited = false;
        plSorts = [];
        plSortId = '';
        plTagId = '';
        plKeyword = '';
        plItems = [];
        plPage = 1;
        plAllPage = 1;
        plTotal = 0;
        plLoading = false;
        plListToken += 1;
        plTagToken += 1;
        els.plSorts.innerHTML = '';
        els.plTags.innerHTML = '';
        els.plList.innerHTML = '';
        els.plSearchInput.value = '';
        els.plPager.hidden = true;
        showPlEmpty('正在加载歌单…');
        closeDetail();
    }

    function ensurePlaylist() {
        if (plInited) return;
        plInited = true;
        loadSongListTags();
    }

    function setMode(next) {
        if (mode === next) {
            if (next === 'playlist' && detailOpen) closeDetail();
            return;
        }
        mode = next;
        els.modeSearch.className = next === 'search' ? 'mode-tab active' : 'mode-tab';
        els.modePlaylist.className = next === 'playlist' ? 'mode-tab active' : 'mode-tab';
        els.searchPanel.hidden = next !== 'search';
        els.playlistPanel.hidden = next !== 'playlist';

        if (next === 'search') {
            closeDetail();
            // 回到搜索页时把播放上下文切回搜索结果
            if (songs.length > 0) {
                listSongs = songs;
                listOffset = (page - 1) * PAGE_SIZE;
                listContainer = els.resultList;
                playingIndex = currentSong ? listSongs.indexOf(currentSong) : -1;
                markPlaying(playingIndex);
            }
        } else {
            closeDetail();
            ensurePlaylist();
        }
    }

    // 取地址要等一次网络往返，点击时的手势已经失效，play() 可能被自动播放策略拒绝。
    // 此时先静音起播（策略允许静音播放），成功后再尝试取消静音；其余错误说明地址本身不可播。
    function startPlayback() {
        const player = els.player;
        player.muted = false;
        const playing = player.play();
        if (!playing || typeof playing.catch !== 'function') return;

        playing.catch(function (err) {
            const name = err && err.name ? err.name : '';
            if (name !== 'NotAllowedError') {
                // 切歌时 src 被替换会中断上一次播放，属于正常流程
                if (name === 'AbortError') return;
                els.nowSub.textContent = '播放失败：' + (name || describe(err));
                console.error('播放失败：' + name + ' / ' + describe(err));
                return;
            }

            player.muted = true;
            const muted = player.play();
            if (!muted || typeof muted.catch !== 'function') return;

            muted.then(function () {
                if (unmuteBlocked) return;
                player.muted = false;
                // 取消静音被拒绝时浏览器会强制暂停，恢复静音播放并等用户手动操作
                if (!player.paused) return;
                unmuteBlocked = true;
                player.muted = true;
                const retry = player.play();
                if (retry && retry.catch) retry.catch(function () { });
                els.nowSub.textContent = '已静音播放，点击播放按钮可恢复声音';
                console.warn('取消静音被拒绝，已保持静音播放');
            }).catch(function (e) {
                els.nowSub.textContent = '播放失败：' + (e && e.name ? e.name : describe(e));
                console.error('静音起播失败：' + describe(e));
            });
        });
    }

    // 搜索结果里的专辑图，不同平台分别放在 img 或 meta.picUrl
    function coverOf(song) {
        const data = song || {};
        return data.img || (data.meta && data.meta.picUrl) || '';
    }

    // 酷狗歌单等来源不带专辑图，用一次搜索把封面补上，找不到就留空
    function resolveCover(song) {
        const direct = coverOf(song);
        if (direct) return Promise.resolve(direct);
        if (!song || !song.name || typeof musicSdk.search !== 'function') {
            return Promise.resolve('');
        }
        const source = song.source || activeKey;
        if (!source) return Promise.resolve('');
        const keyword = [song.name, song.singer].filter(Boolean).join(' ');
        return Promise.resolve(musicSdk.search(source, keyword, 1, 5)).then(function (result) {
            const list = result && Array.isArray(result.list) ? result.list : [];
            let fallback = '';
            for (const item of list) {
                const cover = coverOf(item);
                if (!cover) continue;
                if (item.name === song.name) return cover;
                if (!fallback) fallback = cover;
            }
            return fallback;
        }).catch(function () {
            return '';
        });
    }

    // 立即停止当前音频并释放旧音源，用于切歌时先静音再等新地址
    function releaseCurrentAudio() {
        const player = els.player;
        player.pause();
        player.removeAttribute('src');
        // 触发 emptied 让浏览器彻底卸载旧音频，避免残留缓冲继续出声
        player.load();
    }

    function playSong(index) {
        const song = listSongs[index];
        if (!song) return;
        if (!activeKey) {
            console.warn('音源未就绪，无法获取播放地址');
            return;
        }

        playToken += 1;
        const token = playToken;
        playingIndex = index;
        markPlaying(index);

        currentSong = song;
        // 换歌后旧歌词立即作废，面板展开时再拉取新歌词
        clearLyric();
        if (!els.lyricPanel.hidden) loadLyric(song);

        const quality = qualityForSong(song);
        // 搜索结果自带平台标识，播放请求必须用歌曲自己的 source，音源才会走对应平台的处理逻辑
        const source = song.source || activeKey;
        els.nowTitle.textContent = song.name || '未知歌曲';
        els.nowSub.textContent = '正在获取播放地址…';
        els.playerCard.hidden = false;
        resetPlayerUi();
        setCover(song);
        // 取播放地址要等一次网络往返，先停掉上一首，
        // 否则这段时间里旧歌仍在出声，听起来像点了新歌却没反应
        releaseCurrentAudio();
        console.log('获取播放地址：' + song.name + ' / ' + source + ' / ' + quality);

        lx.send(lx.EVENT_NAMES.request, {
            source: source,
            action: 'musicUrl',
            info: {
                type: quality,
                musicInfo: song
            }
        }).then(function (result) {
            if (token !== playToken) return;
            const url = typeof result === 'string' ? result : (result && result.url);
            if (typeof url !== 'string' || !/^https?:/.test(url)) {
                throw new Error('音源未返回有效的播放地址');
            }

            els.nowSub.textContent = [song.singer, song.albumName, quality].filter(Boolean).join(' · ');
            els.player.src = url;
            startPlayback();
            console.log('开始播放：' + song.name);
        }).catch(function (err) {
            if (token !== playToken) return;
            playingIndex = -1;
            markPlaying(-1);
            els.nowSub.textContent = '获取播放地址失败';
            console.error('播放失败：' + describe(err));
        });
    }

    // ---------- 下载 ----------

    let downloadSeq = 0;
    let pendingDownload = null;// 等待用户在音质弹窗里确认的下载请求

    function stampOf(seconds) {
        const value = Math.max(0, seconds || 0);
        const minutes = Math.floor(value / 60);
        const secs = Math.floor(value % 60);
        const millis = Math.floor((value - Math.floor(value)) * 1000);
        return (minutes < 10 ? '0' + minutes : String(minutes)) + ':' +
            (secs < 10 ? '0' + secs : String(secs)) + '.' +
            (millis < 100 ? '0' : '') + (millis < 10 ? '0' : '') + millis;
    }

    // 下载时把取到的歌词整理成标准 LRC，随歌曲一起落盘
    function buildLrcText(song, info) {
        const data = info || {};
        const lines = parseLrc(data.lyric || data.lxlyric || '');
        if (lines.length === 0) return '';
        const header = [
            '[ti:' + (song.name || '') + ']',
            '[ar:' + (song.singer || '') + ']',
            '[al:' + (song.albumName || '') + ']'
        ];
        const body = lines.map(function (line) {
            return '[' + stampOf(line.time) + ']' + line.text;
        });
        return header.concat(body).join('\n');
    }

    function resetDownloadButton(button) {
        if (!button) return;
        button.dataset.state = 'idle';
        button.textContent = '↓';
    }

    // 弹窗里可选音质：优先取歌曲自身支持的音质，其次回退到音源声明
    function qualityOptionsFor(song) {
        const available = song && song._types ? Object.keys(song._types) : [];
        const declared = sourceMeta[activeKey] ? sourceMeta[activeKey].qualitys : [];
        const options = available.length > 0 ? available : declared;
        if (options.length === 0) return ['128k'];
        // 按音质高低排序，弹窗里从低到高排列
        return options.slice().sort(function (a, b) {
            return rankOf(a) - rankOf(b);
        });
    }

    function setQualitySheet(open) {
        els.qualitySheet.hidden = !open;
        if (!open) pendingDownload = null;
    }

    function openQualitySheet(index, button) {
        const song = listSongs[index];
        if (!song || !button) return;
        if (button.dataset.state === 'busy') return;
        if (!activeKey) {
            console.warn('音源未就绪，无法下载');
            return;
        }

        const options = qualityOptionsFor(song);
        const current = qualityForSong(song);
        pendingDownload = { index: index, song: song, button: button };

        els.qualitySong.textContent = [song.name, song.singer].filter(Boolean).join(' · ');
        els.qualityOptions.innerHTML = '';
        options.forEach(function (quality) {
            const row = document.createElement('label');
            row.className = 'quality-option';

            const radio = document.createElement('input');
            radio.type = 'radio';
            radio.name = 'download-quality';
            radio.value = quality;
            radio.checked = quality === current;
            row.classList.toggle('checked', quality === current);

            const text = document.createElement('span');
            text.textContent = quality;

            row.appendChild(radio);
            row.appendChild(text);
            els.qualityOptions.appendChild(row);
        });
        setQualitySheet(true);
    }

    // 用户在弹窗里确认后才真正开始准备下载
    function submitDownload() {
        const pending = pendingDownload;
        setQualitySheet(false);
        if (!pending) return;
        const song = pending.song;
        const button = pending.button;
        if (!song || !button) return;

        const checked = els.qualityOptions.querySelector('input[name="download-quality"]:checked');
        const quality = checked ? checked.value : qualityForSong(song);
        const source = song.source || activeKey;
        downloadSeq += 1;
        const id = 'dl-' + downloadSeq;

        button.dataset.state = 'busy';
        button.textContent = '…';

        // 歌词只是附加内容，取词失败或超时都不影响歌曲下载
        const lyricTask = Promise.race([
            (typeof musicSdk.getLyricOnce === 'function'
                ? musicSdk.getLyricOnce(source, song)
                : musicSdk.getLyric(source, song)
            ).then(function (info) {
                return buildLrcText(song, info);
            }),
            new Promise(function (resolve) {
                setTimeout(function () {
                    resolve('');
                }, 3000);
            })
        ]).catch(function () {
            return '';
        });

        const songPayload = {
            name: song.name || '未知歌曲',
            singer: song.singer || '',
            album: song.albumName || '',
            source: source,
            quality: quality,
            // 搜索结果里带的专辑图，供宿主下载后嵌入音频标签
            cover: coverOf(song)
        };

        // 歌单等来源没有专辑图时，下载前补一次搜索，避免下载的文件缺少封面
        const coverTask = resolveCover(song).then(function (cover) {
            songPayload.cover = cover;
        });

        lx.send(lx.EVENT_NAMES.request, {
            source: source,
            action: 'musicUrl',
            info: {
                type: quality,
                musicInfo: song
            }
        }).then(function (result) {
            const url = typeof result === 'string' ? result : (result && result.url);
            if (typeof url !== 'string' || !/^https?:/.test(url)) {
                throw new Error('音源未返回有效的下载地址');
            }
            return Promise.all([lyricTask, coverTask]).then(function (values) {
                post({
                    type: 'download',
                    id: id,
                    song: songPayload,
                    url: url,
                    lyric: values[0]
                });
                resetDownloadButton(button);
                console.log('已加入下载：' + songPayload.name + ' / ' + quality);
            });
        }).catch(function (err) {
            // 失败也交给宿主的下载列表页展示，页面内不再弹提示
            post({
                type: 'downloadFailed',
                id: id,
                song: songPayload,
                error: describe(err)
            });
            resetDownloadButton(button);
            console.error('下载准备失败：' + describe(err));
        });
    }

    // 播放状态与进度同步
    els.player.addEventListener('play', updatePlayState);
    els.player.addEventListener('pause', updatePlayState);
    els.player.addEventListener('ended', function () {
        updatePlayState();
        updateProgress();
        // 页内顺序播放：从当前歌曲一直播到本页最后一首，播完本页即停止
        if (playingIndex >= 0 && playingIndex < listSongs.length - 1) {
            playSong(playingIndex + 1);
        }
    });
    els.player.addEventListener('timeupdate', function () {
        if (!seeking) updateProgress();
        syncLyric();
    });
    els.player.addEventListener('loadedmetadata', updateProgress);
    els.player.addEventListener('durationchange', updateProgress);
    els.player.addEventListener('emptied', resetPlayerUi);

    // 歌词面板展开/收起，展开时按当前歌曲拉取歌词
    els.lyricBtn.addEventListener('click', function () {
        setLyricPanel(els.lyricPanel.hidden);
    });

    // 音质弹窗：取消直接关闭，确认后提交下载
    els.qualityCancel.addEventListener('click', function () {
        setQualitySheet(false);
    });
    els.qualityConfirm.addEventListener('click', submitDownload);
    els.qualityOptions.addEventListener('change', function () {
        const rows = els.qualityOptions.querySelectorAll('.quality-option');
        Array.prototype.forEach.call(rows, function (row) {
            const radio = row.querySelector('input');
            row.classList.toggle('checked', !!(radio && radio.checked));
        });
    });
    els.qualitySheet.addEventListener('click', function (event) {
        if (event.target === els.qualitySheet) setQualitySheet(false);
    });

    // 用户手动滚动歌词后短暂停止自动定位，避免与滚动操作抢焦点
    ['pointerdown', 'touchstart', 'wheel'].forEach(function (name) {
        els.lyricPanel.addEventListener(name, function () {
            lyricHoldUntil = Date.now() + 3000;
        }, { passive: true });
    });

    // 点击播放按钮时用户已提供手势，可同时解除静音
    els.playBtn.addEventListener('click', function () {
        const player = els.player;
        if (!player.src) return;
        unmuteBlocked = false;
        if (player.muted) player.muted = false;

        if (player.paused) {
            const playing = player.play();
            if (playing && typeof playing.catch === 'function') {
                playing.catch(function (err) {
                    els.nowSub.textContent = '播放失败：' + (err && err.name ? err.name : describe(err));
                    console.error('播放失败：' + describe(err));
                });
            }
        } else {
            player.pause();
        }
    });

    // 进度条支持点击与拖动定位
    els.progress.addEventListener('pointerdown', function (event) {
        if (!isFinite(els.player.duration) || els.player.duration <= 0) return;
        seeking = true;
        if (els.progress.setPointerCapture) els.progress.setPointerCapture(event.pointerId);
        seekTo(event.clientX);
    });

    els.progress.addEventListener('pointermove', function (event) {
        if (seeking) seekTo(event.clientX);
    });

    ['pointerup', 'pointercancel'].forEach(function (name) {
        els.progress.addEventListener(name, function () {
            seeking = false;
        });
    });

    els.searchBtn.addEventListener('click', doSearch);

    // 翻页：复用当前关键词，页码越界或正在加载时忽略
    els.prevBtn.addEventListener('click', function () {
        if (paging || page <= 1) return;
        loadPage(page - 1, searchToken);
    });

    els.nextBtn.addEventListener('click', function () {
        if (paging || page >= allPage) return;
        loadPage(page + 1, searchToken);
    });

    // 搜索 / 歌单页签
    els.modeSearch.addEventListener('click', function () { setMode('search'); });
    els.modePlaylist.addEventListener('click', function () { setMode('playlist'); });

    // 歌单搜索
    els.plSearchBtn.addEventListener('click', doPlaylistSearch);

    els.plSearchInput.addEventListener('keydown', function (event) {
        if (event.key !== 'Enter') return;
        event.preventDefault();
        doPlaylistSearch();
    });

    // 歌单列表翻页
    els.plPrev.addEventListener('click', function () {
        if (plLoading || plPage <= 1) return;
        loadSongLists(plPage - 1);
    });

    els.plNext.addEventListener('click', function () {
        if (plLoading || plPage >= plAllPage) return;
        loadSongLists(plPage + 1);
    });

    // 歌单详情翻页与返回
    els.detailBack.addEventListener('click', closeDetail);

    els.detailPrev.addEventListener('click', function () {
        if (detailLoading || detailPage <= 1) return;
        loadDetailPage(detailPage - 1);
    });

    els.detailNext.addEventListener('click', function () {
        if (detailLoading || detailPage >= detailAllPage) return;
        loadDetailPage(detailPage + 1);
    });

    els.searchInput.addEventListener('input', function () {
        if (!els.searchInput.value.trim()) {
            cancelTips();
            return;
        }
        scheduleTips();
    });

    // 重新聚焦且已有内容时补一次联想，方便点掉列表后再次输入
    els.searchInput.addEventListener('focus', function () {
        if (els.searchInput.value.trim() && !els.searchInput.disabled) scheduleTips();
    });

    // 下拉项在 click 阶段选中，这里延迟收起，且手指仍按在联想词上时不收起，
    // 否则下拉会在 click 派发前消失，导致点击穿透到下方的音源单选框
    els.searchInput.addEventListener('blur', function () {
        setTimeout(function () {
            if (tipPressing) return;
            hideTips();
        }, 150);
    });

    // 手势结束后等 click 派发完再复位按下标记
    ['pointerup', 'pointercancel'].forEach(function (name) {
        window.addEventListener(name, function () {
            setTimeout(function () {
                tipPressing = false;
            }, 0);
        }, true);
    });

    els.searchInput.addEventListener('keydown', function (event) {
        const open = !els.tipList.hidden && tipWords.length > 0;

        if (event.key === 'ArrowDown' && open) {
            event.preventDefault();
            highlightTip(Math.min(tipWords.length - 1, tipIndex + 1));
            return;
        }
        if (event.key === 'ArrowUp' && open) {
            event.preventDefault();
            highlightTip(Math.max(-1, tipIndex - 1));
            return;
        }
        if (event.key === 'Escape') {
            hideTips();
            return;
        }
        if (event.key === 'Enter') {
            if (open && tipIndex >= 0) {
                event.preventDefault();
                chooseTip(tipWords[tipIndex]);
                return;
            }
            doSearch();
        }
    });

    // 切换搜索平台后，旧结果对应的歌曲平台已不同，清空结果并按需重新搜索
    els.sourceRadios.addEventListener('change', function (event) {
        const target = event.target;
        if (!target || target.type !== 'radio') return;
        // 点选联想词后极短时间内出现的 change 属于同一次点击的穿透，
        // 直接恢复原选中项，避免下拉位置正好压在音源选项时误切音源
        if (Date.now() - lastTipSelectAt < 400) {
            renderSearchSources();
            return;
        }
        const value = target.value;
        if (!value || value === activeKey) return;

        activeKey = value;
        searchToken += 1;
        songs = [];
        els.resultList.innerHTML = '';
        showEmpty('');
        stopPlayer();
        setNotice('');
        cancelTips();
        resetPager();
        searchKeyword = '';
        resetPlaylistState();
        if (mode === 'playlist') ensurePlaylist();
        if (els.searchInput.value.trim()) doSearch();
    });

    // 页面加载即向宿主索要音源列表，由宿主回推 window.__lxSources 并执行选中音源
    showView('loading');
    els.loadingText.textContent = '正在读取音源…';
    post({ type: 'getSources' });
    console.log('页面就绪，等待音源列表');
})();