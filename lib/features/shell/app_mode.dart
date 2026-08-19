import 'package:flutter_riverpod/flutter_riverpod.dart';

/// النظام يبدأ دائمًا في وضع الكاشير؛ لوحة الإدارة خلف PIN المدير.
enum AppMode { cashier, admin }

final appModeProvider = StateProvider<AppMode>((ref) => AppMode.cashier);
