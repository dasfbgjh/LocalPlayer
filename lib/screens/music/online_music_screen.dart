import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../services/lx_source_service.dart';
import '../../services/music_download_manager.dart';
import '../../services/online_music_service.dart';
import '../../widgets/lp_style.dart';
import '../../widgets/lp_toast.dart';
import 'lx_sources_screen.dart';
import 'music_downloads_screen.dart';

// 在线音乐：WebView 承载在线音乐页，页面通过 globalThis.lx 驱动自定义音源脚本，
// 音源脚本内的网络请求统一由 Dart 侧代理执行；音源脚本的增删与选中由宿主管理。
class OnlineMusicScreen extends StatefulWidget {
  const OnlineMusicScreen({super.key});

  @override
  State<OnlineMusicScreen> createState() => _OnlineMusicScreenState();
}

class _OnlineMusicScreenState extends State<OnlineMusicScreen> {
  // 离开页面只销毁 Widget，原生 WebView 仍挂在控制器上，
  // 下次进入直接复用同一份实例，搜索结果、播放状态都保持原样。
  static WebViewController? _sharedController;
  static bool _pageLoaded = false;
  // 上次退出时未要求保留内容，下次进入需要重新加载页面
  static bool _needReload = false;
  // 页面回调固定委托给当前活跃的 State，复用控制器时仍能正常回包
  static _OnlineMusicScreenState? _active;

  LxSourceStore _store = const LxSourceStore();
  Future<LxSourceStore>? _storeFuture;
  bool _loading = true;
  String? _error;
  // 仅右上角按钮走「保留内容」退出，左侧返回与系统返回都会重置页面
  bool _keepOnExit = false;
  // 已同步给页面的深浅模式，避免依赖变化时重复下发
  Brightness? _syncedBrightness;

  WebViewController get _controller => _sharedController!;

  @override
  void initState() {
    super.initState();
    _active = this;
    unawaited(_ensureStore());

    final controller = _sharedController;
    if (controller != null) {
      if (_needReload) {
        // 上次是普通返回，复用原生 WebView 但重新加载页面，内容回到初始状态
        _needReload = false;
        _loading = true;
        unawaited(_prepare(controller));
      } else {
        // 复用上次留下的页面，搜索结果与播放状态都还在
        _loading = !_pageLoaded;
        unawaited(_resumeIfNeeded());
      }
      return;
    }

    final created = _createController();
    _sharedController = created;
    unawaited(_prepare(created));
  }

  // 应用主题变化（含跟随系统时的系统切换）时把深浅模式同步给页面
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (_syncedBrightness == brightness) return;
    _syncedBrightness = brightness;
    unawaited(_syncTheme(brightness));
  }

  // 页面自己也会跟随系统，但应用内可能强制了深浅，这里以应用为准
  Future<void> _syncTheme(Brightness brightness) async {
    final controller = _sharedController;
    if (controller == null) return;
    final mode = brightness == Brightness.dark ? 'dark' : 'light';
    try {
      await controller.runJavaScript(
        "window.__lxSetTheme && window.__lxSetTheme('$mode');",
      );
    } catch (_) {
      // 页面尚未就绪时下发失败，加载完成后会再次下发
    }
  }

  // 响应页面启动时的主题查询
  Future<void> _pushTheme() async {
    if (!mounted) return;
    final brightness = Theme.of(context).brightness;
    _syncedBrightness = brightness;
    await _syncTheme(brightness);
  }

  @override
  void dispose() {
    // 仅解除当前 State 的委托，控制器与原生 WebView 继续保留
    if (identical(_active, this)) _active = null;

    if (!_keepOnExit) {
      // 普通返回不保留：标记下次重载，并立刻停止页面里的播放
      _needReload = true;
      _pageLoaded = false;
      unawaited(_stopPageAudio());
    }
    super.dispose();
  }

  // 右上角按钮：标记本次退出需要保留页面内容
  void _backKeepingContent() {
    _keepOnExit = true;
    Navigator.of(context).pop();
    LpToast.show(context, '保留内容返回');
  }

  // 页面离开后仍在后台出声，普通返回时先静音
  Future<void> _stopPageAudio() async {
    final controller = _sharedController;
    if (controller == null) return;
    try {
      await controller.runJavaScript(
        "(function(){var p=document.getElementById('player');"
        'if(!p)return;p.pause();p.removeAttribute("src");p.load();})();',
      );
    } catch (_) {
      // 页面已销毁时忽略
    }
  }

  WebViewController _createController() {
    return WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // 页面背景透明，透出应用自身的渐变背景
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        OnlineMusicService.hostChannel,
        onMessageReceived: (message) => _active?._onHostMessage(message),
      )
      ..addJavaScriptChannel(
        OnlineMusicService.styleChannel,
        onMessageReceived: (message) => _active?._onStyleRequest(message),
      )
      ..addJavaScriptChannel(
        OnlineMusicService.scriptChannel,
        onMessageReceived: (message) => _active?._onScriptRequest(message),
      )
      ..setOnConsoleMessage((message) => _active?._onConsoleMessage(message))
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) =>
              _active?._onNavigationRequest(request) ??
              NavigationDecision.prevent,
          onPageFinished: (_) {
            _pageLoaded = true;
            _active?._handlePageFinished();
          },
        ),
      );
  }

  void _handlePageFinished() {
    if (!mounted) return;
    // 页面刚加载完成时可能还没收到主题，补发一次
    final brightness = Theme.of(context).brightness;
    _syncedBrightness = brightness;
    unawaited(_syncTheme(brightness));
    setState(() => _loading = false);
  }

  // 音源列表按需读一次，供页面索要或音源管理页返回后重新下发
  Future<LxSourceStore> _ensureStore() {
    final cached = _storeFuture;
    if (cached != null) return cached;

    final future = LxSourceService.load().then((store) {
      _store = store;
      return store;
    });
    _storeFuture = future;
    return future;
  }

  Future<void> _prepare(WebViewController controller) async {
    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      // 播放由脚本异步触发，缺少用户手势时需放开自动播放限制
      await platform.setMediaPlaybackRequiresUserGesture(false);
    }

    try {
      final page = await OnlineMusicService.buildPage();
      await controller.loadHtmlString(
        page,
        baseUrl: OnlineMusicService.pageBaseUrl,
      );
      _pageLoaded = true;
      _handlePageFinished();
    } catch (_) {
      // 加载失败不保留半成品控制器，下次进入重新创建
      _sharedController = null;
      _pageLoaded = false;
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '在线音乐页加载失败';
      });
    }
  }

  // 复用页面时确认它是否停在「等待音源」视图，是则补发一次音源列表
  Future<void> _resumeIfNeeded() async {
    if (!_pageLoaded) return;

    String state;
    try {
      final result = await _controller.runJavaScriptReturningResult(
        "(function(){var v=document.getElementById('view-ready');"
        "if(!v)return 'missing';return v.hidden?'waiting':'ready';})()",
      );
      state = result.toString().replaceAll('"', '');
    } catch (_) {
      return;
    }

    // 页面已就绪说明音源早已下发，再推一次会重启音源脚本并打断播放
    if (state == 'waiting') await _pushSources();
  }

  // 只允许页面内常规导航，拦截 intent:// 等会触发 WebView 错误的跳转
  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    final url = request.url;
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('about:') ||
        url.startsWith('data:')) {
      return NavigationDecision.navigate;
    }
    return NavigationDecision.prevent;
  }

  void _onHostMessage(JavaScriptMessage message) {
    Map<String, dynamic> payload;
    try {
      final decoded = json.decode(message.message);
      if (decoded is! Map<String, dynamic>) return;
      payload = decoded;
    } catch (_) {
      return;
    }

    switch (payload['type']) {
      case 'request':
        unawaited(_handleProxyRequest(payload));
        break;
      case 'getSources':
        // 页面加载后主动索要音源列表
        unawaited(_pushSources());
        break;
      case 'getTheme':
        // 页面启动时查询当前深浅模式，宿主回推 __lxSetTheme
        unawaited(_pushTheme());
        break;
      case 'selectSource':
        unawaited(_selectSource(payload['id']?.toString()));
        break;
      case 'openSourceManager':
        // 页面内的「管理音源」入口，回到音源管理页
        unawaited(_openSourceManager());
        break;
      case 'download':
        _handleDownload(payload);
        break;
      case 'downloadFailed':
        _handleDownloadFailed(payload);
        break;
    }
  }

  // 页面内 console 输出（含未捕获异常）经 WebView 回调转发到宿主日志
  void _onConsoleMessage(JavaScriptConsoleMessage message) {
    debugPrint('[在线音乐][${message.level.name}] ${message.message}');
  }

  // 页面启动阶段向宿主请求 index.css 源码字符串
  void _onStyleRequest(JavaScriptMessage message) {
    unawaited(_handleAssetRequest(message.message));
  }

  // 页面按顺序请求 lx_host.js 与 index.js 源码字符串
  void _onScriptRequest(JavaScriptMessage message) {
    unawaited(_handleAssetRequest(message.message));
  }

  // 按请求 id 回包源码字符串，页面拿到后自行注入 style 或执行脚本
  Future<void> _handleAssetRequest(String raw) async {
    Map<String, dynamic> request;
    try {
      final decoded = json.decode(raw);
      if (decoded is! Map<String, dynamic> || decoded['id'] == null) return;
      request = decoded;
    } catch (_) {
      return;
    }

    final id = request['id'];
    final name = request['name']?.toString();
    Map<String, dynamic> payload;
    try {
      payload = <String, dynamic>{
        'name': name,
        'content': await OnlineMusicService.loadAsset(name),
      };
    } catch (e) {
      payload = <String, dynamic>{'name': name, 'error': _describeError(e)};
    }

    // 页面在离开期间依然存活，请求必须照常回包，否则下次进入会一直卡住
    final controller = _sharedController;
    if (controller == null) return;
    try {
      await controller.runJavaScript(
        'window.__lxAssetResponse && '
        'window.__lxAssetResponse(${_encodeForJs(id)}, ${_encodeForJs(payload)});',
      );
    } catch (_) {
      // 页面已销毁时回包失败，无需处理
    }
  }

  Future<void> _handleProxyRequest(Map<String, dynamic> payload) async {
    final id = payload['id'];
    Map<String, dynamic> result;
    try {
      result = await OnlineMusicService.proxyRequest(payload);
    } catch (e) {
      result = <String, dynamic>{'error': _describeError(e)};
    }

    final controller = _sharedController;
    if (controller == null) return;
    try {
      await controller.runJavaScript(
        'window.__lxNativeResponse && '
        'window.__lxNativeResponse(${_encodeForJs(id)}, ${_encodeForJs(result)});',
      );
    } catch (_) {
      // 页面已销毁时回包失败，无需处理
    }
  }

  // 页面请求下载：宿主登记下载任务，进度与结果统一在下载管理页展示
  void _handleDownload(Map<String, dynamic> payload) {
    final url = payload['url']?.toString() ?? '';
    if (url.isEmpty) return;

    final song = (payload['song'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};

    MusicDownloadManager.instance.enqueue(
      url: url,
      name: song['name']?.toString() ?? '未命名歌曲',
      singer: song['singer']?.toString() ?? '',
      album: song['album']?.toString() ?? '',
      source: song['source']?.toString() ?? '',
      quality: song['quality']?.toString() ?? '',
      lyric: payload['lyric']?.toString() ?? '',
      cover: song['cover']?.toString() ?? '',
    );
  }

  // 页面取地址失败时也落一条失败记录，用户能在下载管理页看到原因
  void _handleDownloadFailed(Map<String, dynamic> payload) {
    final song = (payload['song'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};

    MusicDownloadManager.instance.addFailure(
      error: payload['error']?.toString() ?? '下载失败',
      name: song['name']?.toString() ?? '未命名歌曲',
      singer: song['singer']?.toString() ?? '',
      album: song['album']?.toString() ?? '',
      source: song['source']?.toString() ?? '',
      quality: song['quality']?.toString() ?? '',
    );
  }

  // 把音源列表下发给页面，由页面执行当前选中的脚本
  Future<void> _pushSources() async {
    final store = await _ensureStore();
    final controller = _sharedController;
    if (controller == null) return;
    try {
      await controller.runJavaScript(
        'window.__lxSources && window.__lxSources(${_encodeForJs(_sourcesPayload(store))});',
      );
    } catch (_) {
      // 页面尚未就绪时下发失败，页面会再次索要
    }
  }

  Map<String, dynamic> _sourcesPayload(LxSourceStore store) => {
        'sources': store.sources
            .map((source) => source.toJson())
            .toList(growable: false),
        'selectedId': store.selectedId,
      };

  Future<void> _selectSource(String? id) async {
    final store = await _ensureStore();
    if (id == null || store.selectedId == id) return;
    _store = store.copyWith(selectedId: id);
    _storeFuture = Future.value(_store);
    await LxSourceService.save(_store);
  }

  // jsonEncode 不转义 U+2028/U+2029，旧版 WebView 会当作换行导致脚本中断
  String _encodeForJs(Object? value) => jsonEncode(value)
      .replaceAll('\u2028', '\\u2028')
      .replaceAll('\u2029', '\\u2029');

  String _describeError(Object error) {
    if (error is HttpException) return error.message;
    if (error is TimeoutException) return '请求超时';
    if (error is SocketException) return '网络连接失败';
    if (error is FormatException) return '地址格式错误';
    return error.toString();
  }

  Future<void> _openSourceManager() async {
    final before = await _ensureStore();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LxSourcesScreen()),
    );
    if (!mounted) return;

    // 音源管理页内的改动已直接落盘，返回后重新读取
    _store = await LxSourceService.load();
    _storeFuture = Future.value(_store);
    // 无变化时不重下发，避免重启音源打断正在播放的音频
    if (_sameStore(before, _store)) return;
    await _pushSources();
  }

  bool _sameStore(LxSourceStore a, LxSourceStore b) {
    if (a.selectedId != b.selectedId) return false;
    if (a.sources.length != b.sources.length) return false;
    for (var i = 0; i < a.sources.length; i += 1) {
      final x = a.sources[i];
      final y = b.sources[i];
      if (x.id != y.id || x.code != y.code) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return LpScaffold(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LpPageHeader(
              title: '在线音乐',
              onBack: () => Navigator.of(context).pop(),
              actions: [
                LpIconButton(
                  icon: Icons.keyboard_arrow_down,
                  onPressed: _backKeepingContent,
                ),
                _DownloadEntry(onTap: _openDownloads),
                LpIconButton(
                  icon: Icons.tune,
                  onPressed: _openSourceManager,
                ),
              ],
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  // 右上角入口：打开独立的下载任务列表页
  Future<void> _openDownloads() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MusicDownloadsScreen()),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return Center(
        child: Text(
          _error!,
          style: const TextStyle(color: LpPalette.onMediaSecondary),
        ),
      );
    }

    return Stack(
      children: [
        WebViewWidget(controller: _controller),
        if (_loading)
          const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
      ],
    );
  }
}

// 下载列表入口：有进行中的任务时在图标右上角显示数量
class _DownloadEntry extends StatelessWidget {
  final VoidCallback onTap;

  const _DownloadEntry({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = LpPalette.of(context);
    final manager = MusicDownloadManager.instance;

    return ListenableBuilder(
      listenable: manager,
      builder: (context, child) {
        final active = manager.activeCount;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            LpIconButton(
              icon: Icons.download_outlined,
              onPressed: onTap,
            ),
            if (active > 0)
              Positioned(
                right: 5,
                top: 4,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: palette.accentFill,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    active > 99 ? '99+' : '$active',
                    style: const TextStyle(
                      fontSize: 9,
                      height: 1.2,
                      color: LpPalette.onAccent,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
