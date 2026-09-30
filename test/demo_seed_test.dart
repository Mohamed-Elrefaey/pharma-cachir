import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_pos/data/database/app_database.dart';
import 'package:pharma_pos/data/services/demo_data_seeder.dart';

void main() {
  test('demo data seeds without errors', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await DemoDataSeeder.seed(db, nowUtc: DateTime.now().toUtc());
    expect(await db.select(db.products).get(), hasLength(25));
    expect(await db.select(db.suppliers).get(), hasLength(4));
    expect(await db.select(db.shifts).get(), hasLength(13));
    expect(await db.select(db.invoices).get(), isNotEmpty);
    expect(await db.select(db.returns).get(), isNotEmpty);
    await db.close();
  });
}
