import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/services/backup_service.dart';
import 'core/services/barcode_capture.dart';
import 'core/theme/app_theme.dart';
import 'core/time/app_clock.dart';
import 'features/admin/admin_shell.dart';
import 'features/cashier/cashier_screen.dart';
import 'features/shell/app_mode.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ar');

  final container = ProviderContainer();
  // تهيئة الساعة الداخلية قبل عرض أي شاشة
  await container.read(appClockProvider).init();

  // نسخ احتياطي تلقائي عند الإقلاع (لا يعطّل الإقلاع عند الفشل)
  try {
    final clock = container.read(appClockProvider);
    await container
        .read(backupServiceProvider)
        .backupNow(egyptNow: clock.nowEgypt());
  } catch (_) {}

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const PharmaPosApp(),
    ),
  );
}

class PharmaPosApp extends ConsumerWidget {
  const PharmaPosApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);

    return MaterialApp(
      title: 'PharmaPOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: GlobalBarcodeListener(
        child: switch (mode) {
          AppMode.cashier => const CashierScreen(),
          AppMode.admin => const AdminShell(),
        },
      ),
    );
  }
}
