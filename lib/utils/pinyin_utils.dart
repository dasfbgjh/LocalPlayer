import 'package:lpinyin/lpinyin.dart';

class PinyinUtils {
  static const int _cacheLimit = 3000;
  static final Map<String, String> _fullCache = {};
  static final Map<String, String> _initialCache = {};

  static String full(String text) {
    if (text.isEmpty) {
      return '';
    }
    final cached = _fullCache[text];
    if (cached != null) {
      return cached;
    }
    String result;
    try {
      result = PinyinHelper.getPinyin(text, separator: '').toLowerCase();
    } catch (_) {
      result = text.toLowerCase();
    }
    _store(_fullCache, text, result);
    return result;
  }

  static String initials(String text) {
    if (text.isEmpty) {
      return '';
    }
    final cached = _initialCache[text];
    if (cached != null) {
      return cached;
    }
    String result;
    try {
      result = PinyinHelper.getShortPinyin(text).toLowerCase();
    } catch (_) {
      result = text.toLowerCase();
    }
    _store(_initialCache, text, result);
    return result;
  }

  static String indexLetter(String text) {
    if (text.isEmpty) {
      return '#';
    }
    final head = text.substring(0, 1).toUpperCase();
    final code = head.codeUnitAt(0);
    if (code >= 0x41 && code <= 0x5A) {
      return head;
    }
    final short = initials(text);
    if (short.isEmpty) {
      return '#';
    }
    final letter = short.substring(0, 1).toUpperCase();
    final letterCode = letter.codeUnitAt(0);
    if (letterCode >= 0x41 && letterCode <= 0x5A) {
      return letter;
    }
    return '#';
  }

  static bool matches(String text, String lowerQuery) {
    if (text.isEmpty || lowerQuery.isEmpty) {
      return false;
    }
    if (text.toLowerCase().contains(lowerQuery)) {
      return true;
    }
    if (full(text).contains(lowerQuery)) {
      return true;
    }
    return initials(text).contains(lowerQuery);
  }

  static int compare(String a, String b) {
    final result = full(a).compareTo(full(b));
    if (result != 0) {
      return result;
    }
    return a.compareTo(b);
  }

  static void _store(Map<String, String> cache, String key, String value) {
    if (cache.length >= _cacheLimit) {
      cache.clear();
    }
    cache[key] = value;
  }
}
