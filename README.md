# 本地播放器 LocalPlayer

一个基于 Flutter 的本地多媒体播放器，面向 Android 平台，集成本地音乐、视频、图片浏览、电视直播与在线音乐搜索下载。界面采用统一的玻璃拟态风格，支持主题换肤与自定义背景。

- 应用名：本地播放器（Flutter 包名 `local_player`，Android 包名 `com.example.lp`）
- 主要平台：Android（核心能力依赖原生 Kotlin 通道，`ios/` 目录未提供）

## 功能特性

### 音乐

- 本地音乐扫描：支持自定义扫描目录、排除目录、隐藏目录过滤、短视频/`amr`/`mid` 过滤、黑名单
- 列表浏览：全部歌曲、歌手、专辑、文件夹、收藏、自建歌单
- 排序与检索：按标题/歌手/专辑/文件名/添加时间排序并记忆升降序，拼音首字母索引，关键词搜索
- 播放控制：顺序播放、列表循环、单曲循环、随机播放；上一首/下一首、进度拖动、定时关闭
- 歌词：自动读取同名 `.lrc` / `.txt`，支持歌词字号（12–28）与当前行/其它行配色
- 均衡器：5 段（60Hz / 230Hz / 910Hz / 3.6kHz / 14kHz）原生 AudioFx 均衡，内置流行、摇滚、爵士等预设并支持自定义增益
- 音频频谱：通过原生 `Visualizer` 采集 FFT 数据绘制实时频谱
- 后台播放：基于 `audio_service` 的通知栏/锁屏/耳机线控控制；部分 ROM 不支持 MediaBrowserService 时自动回退为纯本地播放
- 播放现场恢复：队列、当前曲目与播放进度持久化，重启后继续上次播放

### 在线音乐

- WebView 承载在线音乐页，页面通过 `globalThis.lx` 驱动洛雪音乐（LX Music）自定义音源脚本
- 内置酷我、酷狗、QQ、网易、咪咕五个平台的搜索/联想/歌词能力（打包为 `assets/server/music/music_sdk.js`）
- 支持导入、删除、切换自定义音源脚本（`.js`）
- 页面内网络请求统一转发给 Dart 侧 `HttpClient` 执行，规避 WebView 跨域限制
- 在线试听与下载：下载任务排队（最多 2 个并发），音频保存到公共 `Music/LocalPlayer` 目录，权限不足时回退到应用专属目录；支持歌词、封面写入，`mp3` / `flac` 自动嵌入 ID3v2 / FLAC PICTURE 标签

### 视频

- 本地视频扫描与文件夹浏览，支持 `content://`（SAF）与文件路径，缩略图抽帧缓存
- 播放页：上下布局（播放器 + 同目录视频列表），进度/音量/亮度手势，倍速 0.5–2.0 与长按 3 倍速，横竖屏全屏，播放区高度可调并记忆
- 退出页面后继续后台播放，音乐与视频互斥，共用底部 mini 播放器

### 电视直播

- 内置多组直播频道分类（央视、卫视、地方台、少儿、影视等，位于 `assets/channels/*.json`）
- 通过 WebView + `hls.js` 播放 `m3u8` 流或包装直链视频；页面 origin 取自直播源，使请求同源以规避跨域
- 支持频道切换、全屏、音量记忆、播放状态轮询兜底

### 图片

- 本地图片扫描（`jpg/png/webp/heic/avif` 等），按文件夹浏览
- 网格浏览与全屏查看：左右翻页、双指缩放（1–4 倍）

### 外观与体验

- 15 种主题色，浅色/深色/跟随系统三种模式
- 自定义背景图片（铺满页面并叠加遮罩保证可读性）
- 全局简体中文本地化（Material/Cupertino/Widgets delegate）
- 统一的 `Lp*` 组件库（玻璃卡片、下划线 Tab、Toast、歌曲列表、字母索引等）

## 技术栈

| 分类 | 方案 |
| --- | --- |
| 框架 | Flutter（Dart SDK `>=3.3.4 <4.0.0`） |
| 状态管理 | `provider` + `ChangeNotifier` |
| 本地存储 | `shared_preferences`（设置、缓存、播放现场、歌单等） |
| 音频播放 | `just_audio` + `audio_service` |
| 音频查询 | `on_audio_query` |
| 视频播放 | `video_player` |
| 网页能力 | `webview_flutter` / `webview_flutter_android` |
| 权限 | `permission_handler` |
| 文件选择 | `file_picker` |
| 拼音 | `lpinyin` |
| 原生能力 | Kotlin `MethodChannel` / `EventChannel`（频谱、均衡器、媒体元数据、缩略图、亮度/音量） |

## 目录结构

```text
lib/
├── main.dart                 # 入口：音频服务初始化、Provider 装配、MaterialApp
├── models/                   # 数据模型（歌曲、视频、图片、歌单、歌词、直播频道、下载任务等）
├── providers/                # 状态管理（音乐/视频/图片库、播放器、歌单、主题、均衡器等）
├── screens/
│   ├── home_screen.dart      # 首页（音乐/视频/图片三个 Tab + mini 播放器）
│   ├── settings_screen.dart  # 主题设置
│   ├── music/                # 音乐各页面（歌曲、歌手、专辑、文件夹、歌单、播放页、均衡器、在线音乐等）
│   ├── video/                # 视频与直播页面
│   └── photo/                # 图片浏览页面
├── services/                 # 业务服务（扫描、播放、歌词、下载、直播、WebView 桥接、持久化等）
├── utils/                    # 文件存在性、拼音工具
└── widgets/                  # 公共组件（Lp 样式、歌曲列表、歌词视图、mini 播放器等）

assets/
├── channels/                 # 直播频道分类 JSON
├── images/                   # 应用图标等图片
└── server/
    ├── music/                # 在线音乐页（index.html/css/js、lx_host.js、music_sdk.js）
    └── video/                # 直播/视频 WebView 页（m3u8.html、video.html、hls.js、inject.js）

android/app/src/main/kotlin/com/example/lp/MainActivity.kt  # 原生能力通道实现
tools/music-sdk/              # 在线音乐 SDK 打包工程（esbuild 打包 lx-music musicSdk）
```

## 环境要求

- Flutter SDK 3.22 及以上（Dart `>=3.3.4`）
- Android SDK（使用 Flutter 默认的 `compileSdk` / `minSdk`）
- Android 设备或模拟器（Android 13+ 需授予媒体/通知权限）
- 可选：Node.js 18+，仅在重新打包在线音乐 SDK 时需要

## 快速开始

```bash
flutter pub get
flutter run
```

常用命令：

```bash
flutter analyze          # 静态检查
flutter build apk --release
flutter build appbundle --release
```

> 发布说明：`android/app/build.gradle` 中 release 构建默认使用 debug 签名，正式分发前请配置自己的签名信息，并将 `applicationId`（当前为 `com.example.lp`）改为唯一包名。

## 重新打包在线音乐 SDK（可选）

在线音乐页使用的 `assets/server/music/music_sdk.js` 由 `tools/music-sdk` 打包生成：

```bash
cd tools/music-sdk
npm install
npm run build     # 输出到 assets/server/music/music_sdk.js
node verify.mjs   # 校验各平台搜索接口是否可用
```

## 权限说明

| 权限 | 用途 |
| --- | --- |
| `READ_EXTERNAL_STORAGE`（≤ Android 12） | 读取本地媒体文件 |
| `READ_MEDIA_AUDIO` / `READ_MEDIA_VIDEO`（Android 13+） | 读取音频/视频 |
| `MANAGE_EXTERNAL_STORAGE` | 按自定义目录全盘扫描 |
| `WRITE_EXTERNAL_STORAGE`（≤ Android 9） | 旧版本写入下载文件 |
| `RECORD_AUDIO` | 音频频谱采集（`Visualizer`） |
| `MODIFY_AUDIO_SETTINGS` | 均衡器/音量控制 |
| `INTERNET` | 在线音乐、直播播放 |
| `WAKE_LOCK` / `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_MEDIA_PLAYBACK` | 后台播放与媒体前台服务 |
| `POST_NOTIFICATIONS` | 媒体控制通知 |

## 架构与实现要点

- **统一状态层**：各 `Provider` 持有 UI 状态，业务逻辑集中在 `services/`；`AudioPlayerService` 为单例，`MusicDownloadManager` 为全局下载任务表。
- **音乐与视频互斥**：`PlaybackCoordinator` 协调两者，保证同一时刻只有一种媒体在播放，并驱动底部共享的 mini 播放器。
- **WebView 桥接**：
  - 在线音乐：页面 → `LxHost` 通道 → `OnlineMusicService.proxyRequest` → Dart `HttpClient`，返回结果再回传页面；
  - 直播/视频：`hls.js` 内联进本地页面，注入 `TvHost` 桥接与 `inject.js`，由 Flutter 控制层操作页面 `<video>`。
- **原生通道**（`MainActivity.kt`）：
  - `com.example.lp/audio_spectrum/*`：FFT 频谱数据流；
  - `com.example.lp/media/methods`：音频标签、封面、视频元数据/缩略图、图片尺寸；
  - `com.example.lp/player/methods`：亮度、音量、音频服务可绑定探测、退到后台；
  - `com.example.lp/equalizer/methods`：原生均衡器增益下发（先写增益再启用，避免开头音量突变）。
- **本地持久化**：`shared_preferences` 保存主题、歌词样式、均衡器、扫描路径/排除目录/黑名单、媒体库缓存、歌单与收藏、播放队列与进度、自定义音源等；媒体库采用缓存优先、按需刷新。

## 已知限制与免责声明

- 项目主要面向 Android，其他平台目录（`web`、`windows`）为 Flutter 默认脚手架，扫描、原生音频效果等能力不可用。
- 在线音乐、电视直播依赖第三方接口与页面，其可用性随上游变化；请遵守相关平台的服务条款与版权规定，仅用于个人学习与合法用途。
- 仓库目前未包含单元/集成测试，修改后建议至少执行 `flutter analyze` 与真机验证。