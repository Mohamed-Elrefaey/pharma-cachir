import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/daos/products_dao.dart';
import '../../data/database/tables.dart';
import '../../core/time/app_clock.dart';

final productsDaoProvider = Provider<ProductsDao>((ref) {
  return ref.watch(databaseProvider).productsDao;
});

/// حالة البحث والصفحة لكل تبويب على حدة
class ProductsQuery {
  const ProductsQuery({this.text = '', this.page = 0});

  final String text;
  final int page;

  ProductsQuery copyWith({String? text, int? page}) =>
      ProductsQuery(text: text ?? this.text, page: page ?? this.page);
}

const int kProductsPageSize = 50;

final productsQueryProvider = StateProvider.family<ProductsQuery, ProductType>(
  (ref, type) => const ProductsQuery(),
);

final productsListProvider = StreamProvider.family
    .autoDispose<List<ProductWithStock>, ProductType>((ref, type) {
      final query = ref.watch(productsQueryProvider(type));
      return ref
          .watch(productsDaoProvider)
          .watchProducts(
            type: type,
            query: query.text,
            limit: kProductsPageSize,
            offset: query.page * kProductsPageSize,
          );
    });

final productsCountProvider = FutureProvider.family
    .autoDispose<int, ProductType>((ref, type) {
      final query = ref.watch(productsQueryProvider(type));
      return ref
          .watch(productsDaoProvider)
          .countProducts(type: type, query: query.text);
    });

final categoriesProvider = FutureProvider.autoDispose<List<String>>((ref) {
  return ref.watch(productsDaoProvider).distinctCategories();
});

/// بحث المنتجات للبيع/الطلبيات (كل الأنواع) — يُستخدم في حوارات الاختيار
final productsSearchForSaleProvider = StreamProvider.autoDispose
    .family<List<ProductWithStock>, String>((ref, query) {
      return ref
          .watch(productsDaoProvider)
          .watchForSale(query: query, limit: 30);
    });
