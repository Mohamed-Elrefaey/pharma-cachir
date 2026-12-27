// Renders every screen to PNG for design review.
// Run: SCREENSHOT_DIR=<dir> flutter test test/ui_screenshots_test.dart
// Uses a throwaway SQLite file in a temp directory, never the real database.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' hide Column;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pharma_pos/core/theme/app_theme.dart';
import 'package:pharma_pos/core/time/app_clock.dart';
import 'package:pharma_pos/core/time/egypt_time.dart';
import 'package:pharma_pos/data/database/app_database.dart';
import 'package:pharma_pos/data/database/tables.dart';
import 'package:pharma_pos/data/services/demo_data_seeder.dart';
import 'package:pharma_pos/features/admin/admin_shell.dart';
import 'package:pharma_pos/features/cashier/cashier_screen.dart';

final _outDir = Platform.environment['SCREENSHOT_DIR'];
final _boundary = GlobalKey();

Future<void> _loadFonts() async {
  // Widgets without an explicit family fall back to the test font (boxes);
  // map the fallbacks to the app font too.
  for (final family in [
    'IBMPlexSansArabic',
    'FlutterTest',
    'Roboto',
    'Segoe UI',
    'monospace',
  ]) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/IBMPlexSansArabic-$w.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await loader.load();
  }
  final root =
      Platform.environment['FLUTTER_ROOT'] ?? r'C:\flutter\src\flutter';
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
      .load();
}

/// Lets real I/O (SQLite, streams) complete, then renders the result.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _show(
  WidgetTester tester,
  ProviderContainer c,
  Widget screen,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: RepaintBoundary(
        key: _boundary,
        child: MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark(),
          locale: const Locale('ar', 'EG'),
          supportedLocales: const [Locale('ar', 'EG')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: screen,
        ),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await _settle(tester);
  final bytes = await tester.runAsync(() async {
    final ro =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await ro.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  File('$_outDir/$name.png').writeAsBytesSync(bytes!);
}

Future<void> _tapIfPresent(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) return;
  await tester.tap(f.first, warnIfMissed: false);
  await _settle(tester);
}

void main() {
  testWidgets('ui screenshots', (tester) async {
    Directory(_outDir!).createSync(recursive: true);
    final errors = <String>[];
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      final where =
          RegExp(
            r'lib[/\\][^:\s]+\.dart:\d+',
          ).firstMatch(d.toString())?.group(0) ??
          '?';
      errors.add('${d.exceptionAsString().split('\n').first} @ $where');
    };
    debugDisableShadows = false;

    await tester.runAsync(_loadFonts);
    await tester.runAsync(() => initializeDateFormatting('ar'));
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final tmp = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('pharma_ui_'),
    ))!;
    final db = AppDatabase.forTesting(
      NativeDatabase(File('${tmp.path}/ui.sqlite')),
    );
    final c = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    // Settings shows the DB folder via path_provider; answer with the temp dir.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => tmp.path,
    );

    // ── Sample data (the app's own seeder + edge cases) ─────────────────────
    await tester.runAsync(() async {
      final now = DateTime.now().toUtc();
      await DemoDataSeeder.seed(db, nowUtc: now);
      await db.productsDao.createProduct(
        ProductsCompanion.insert(
          nameAr:
              'أوميبرازول 20 مجم كبسولات ممتدة المفعول عبوة اقتصادية 28 كبسولة',
          barcode: '6221000123456',
          productType: ProductType.withBarcode,
          category: const Value('جهاز هضمي'),
          salePriceP: 123450,
          createdAt: now,
          updatedAt: now,
        ),
        initialQty: 3,
        now: now,
      );
      await c.read(appClockProvider).init();
      if (await db.shiftsDao.currentOpenShift() == null) {
        await db.shiftsDao.openShift(
          cashierName: 'د. عبد الرحمن',
          openingCashP: 50000,
          nowUtc: now,
          egyptNow: EgyptTime.fromUtc(now),
        );
      }
    });

    // ── Cashier ──────────────────────────────────────────────────────────
    await _show(tester, c, const CashierScreen());
    // The shift opened above looks 'left open' to the recovery check: resume it.
    await _shot(tester, '00a_shift_recovery_dialog');
    await _tapIfPresent(tester, find.text('استئناف'));
    await _shot(tester, '00_cashier_empty');
    for (final name in [
      'بانادول أدفانس 500 مجم',
      'أوجمنتين 1 جم',
      'أوميبرازول 20 مجم',
    ]) {
      await _tapIfPresent(tester, find.textContaining(name));
    }
    await _tapIfPresent(tester, find.textContaining('بانادول أدفانس 500 مجم'));
    await _shot(tester, '01_cashier_cart');

    // ── Admin ────────────────────────────────────────────────────────────
    await _show(tester, c, const AdminShell());
    const sections = [
      'الرئيسية',
      'المنتجات',
      'المخزون',
      'الموردون',
      'طلبيات الشراء',
      'التقارير',
      'الإعدادات',
    ];
    for (final (i, s) in sections.indexed) {
      await _tapIfPresent(tester, find.text(s));
      await _shot(tester, 'admin_${i}_$s');
      if (s == 'المنتجات') {
        await _tapIfPresent(tester, find.widgetWithText(Tab, 'بدون باركود'));
        await _shot(tester, 'admin_${i}b_products_no_barcode');
      }
    }

    await tester.pumpWidget(const SizedBox());
    c.dispose();
    var closed = false;
    db.close().then((_) => closed = true);
    for (var i = 0; i < 100 && !closed; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.runAsync(() async {
      try {
        await tmp.delete(recursive: true);
      } on FileSystemException {
        // Windows may still hold the file briefly; it is in the temp dir anyway.
      }
    });
    FlutterError.onError = original;
    debugDisableShadows = true;
    File('$_outDir/_errors.txt').writeAsStringSync(errors.join('\n'));
    debugPrint('errors: ${errors.length}\n${errors.join('\n')}');
    expect(errors, isEmpty, reason: errors.join('\n'));
  }, skip: Platform.environment['SCREENSHOT_DIR'] == null);
}
