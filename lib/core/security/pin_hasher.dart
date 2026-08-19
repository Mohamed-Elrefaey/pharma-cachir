import 'dart:convert';

import 'package:crypto/crypto.dart';

abstract final class PinHasher {
  /// SHA-256 hex للـ PIN — متطلب الأمان في الـ BRD
  static String hash(String pin) => sha256.convert(utf8.encode(pin)).toString();
}
