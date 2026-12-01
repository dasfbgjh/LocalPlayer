import 'package:flutter/services.dart';

// 播放页手势调节亮度与音量的原生桥接，取值统一为 0.0 ~ 1.0
class PlayerSystemService {
  static const MethodChannel _channel =
      MethodChannel('com.example.lp/player/methods');

  static Future<double?> getBrightness() async {
    try {
      final value = await _channel.invokeMethod<double>('getBrightness');
      return value;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> setBrightness(double value) async {
    try {
      await _channel.invokeMethod<void>('setBrightness', {
        'value': value.clamp(0.0, 1.0),
      });
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  static Future<double?> getVolume() async {
    try {
      final value = await _channel.invokeMethod<double>('getVolume');
      return value;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> setVolume(double value) async {
    try {
      await _channel.invokeMethod<void>('setVolume', {
        'value': value.clamp(0.0, 1.0),
      });
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  // 探测当前设备是否允许绑定 audio_service 的 MediaBrowserService。
  // 部分 ROM 会直接拒绝该 action 的绑定，此时系统媒体控制不可用，
  // 必须跳过 just_audio_background 初始化，否则播放会卡住。
  static Future<bool> canBindAudioService() async {
    try {
      final value = await _channel.invokeMethod<bool>('canBindAudioService');
      return value ?? true;
    } on PlatformException {
      return true;
    } on MissingPluginException {
      return true;
    }
  }

  // 把整个任务移到后台（等同回到桌面），不结束 Activity，播放得以继续
  static Future<void> moveToBackground() async {
    try {
      await _channel.invokeMethod<void>('moveToBackground');
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  // 视频播放期间保持屏幕常亮，暂停或退出页面时关闭，避免系统超时自动息屏
  static Future<void> setKeepScreenOn(bool enabled) async {
    try {
      await _channel
          .invokeMethod<void>('setKeepScreenOn', {'enabled': enabled});
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }
}
