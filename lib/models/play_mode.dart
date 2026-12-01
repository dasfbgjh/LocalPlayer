enum PlayMode {
  sequential,
  loop,
  repeatOne,
  shuffle,
}

extension PlayModeExtension on PlayMode {
  String get displayName {
    switch (this) {
      case PlayMode.sequential:
        return '顺序播放';
      case PlayMode.loop:
        return '列表循环';
      case PlayMode.repeatOne:
        return '单曲循环';
      case PlayMode.shuffle:
        return '随机播放';
    }
  }

  PlayMode get next {
    switch (this) {
      case PlayMode.sequential:
        return PlayMode.loop;
      case PlayMode.loop:
        return PlayMode.repeatOne;
      case PlayMode.repeatOne:
        return PlayMode.shuffle;
      case PlayMode.shuffle:
        return PlayMode.sequential;
    }
  }
}
