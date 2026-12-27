import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/daos/sales_dao.dart';

/// سطر في السلة الحالية — لقطة السعر تُثبَّت لحظة الإضافة
class CartLine {
  const CartLine({
    required this.productId,
    required this.nameAr,
    required this.unitPriceP,
    required this.quantity,
  });

  final int productId;
  final String nameAr;
  final int unitPriceP;
  final int quantity;

  int get totalP => unitPriceP * quantity;

  CartLine copyWith({int? quantity, int? unitPriceP}) => CartLine(
    productId: productId,
    nameAr: nameAr,
    unitPriceP: unitPriceP ?? this.unitPriceP,
    quantity: quantity ?? this.quantity,
  );
}

class CartState {
  const CartState({
    this.lines = const [],
    this.discountP = 0,
    this.prescriptionNumber,
  });

  final List<CartLine> lines;
  final int discountP;
  final String? prescriptionNumber;

  bool get isEmpty => lines.isEmpty;

  int get subtotalP => lines.fold(0, (s, l) => s + l.totalP);

  /// الخصم مقيّد بقيمة الفاتورة (POS-13)
  int get effectiveDiscountP => discountP.clamp(0, subtotalP);

  int get totalP => subtotalP - effectiveDiscountP;

  int qtyOf(int productId) => lines
      .where((l) => l.productId == productId)
      .fold(0, (s, l) => s + l.quantity);

  CartState copyWith({
    List<CartLine>? lines,
    int? discountP,
    Object? prescriptionNumber = _sentinel,
  }) => CartState(
    lines: lines ?? this.lines,
    discountP: discountP ?? this.discountP,
    prescriptionNumber: prescriptionNumber == _sentinel
        ? this.prescriptionNumber
        : prescriptionNumber as String?,
  );

  static const _sentinel = Object();
}

class CartController extends Notifier<CartState> {
  @override
  CartState build() => const CartState();

  /// إضافة قطعة واحدة من المنتج — يزيد الكمية إن كان موجودًا
  void addProduct({
    required int productId,
    required String nameAr,
    required int unitPriceP,
    int quantity = 1,
  }) {
    final idx = state.lines.indexWhere((l) => l.productId == productId);
    final lines = [...state.lines];
    if (idx >= 0) {
      lines[idx] = lines[idx].copyWith(
        quantity: lines[idx].quantity + quantity,
      );
    } else {
      lines.add(
        CartLine(
          productId: productId,
          nameAr: nameAr,
          unitPriceP: unitPriceP,
          quantity: quantity,
        ),
      );
    }
    state = state.copyWith(lines: lines);
  }

  void setQuantity(int productId, int quantity) {
    if (quantity <= 0) {
      removeLine(productId);
      return;
    }
    final lines = [
      for (final l in state.lines)
        if (l.productId == productId) l.copyWith(quantity: quantity) else l,
    ];
    state = state.copyWith(lines: lines);
  }

  void removeLine(int productId) {
    state = state.copyWith(
      lines: state.lines.where((l) => l.productId != productId).toList(),
    );
  }

  void setDiscount(int discountP) =>
      state = state.copyWith(discountP: discountP < 0 ? 0 : discountP);

  void setPrescription(String? value) => state = state.copyWith(
    prescriptionNumber: value == null || value.trim().isEmpty
        ? null
        : value.trim(),
  );

  /// تحميل بنود فاتورة معلّقة مستأنَفة
  void loadFrom(List<SaleLineInput> lines) {
    state = CartState(
      lines: lines
          .map(
            (l) => CartLine(
              productId: l.productId,
              nameAr: l.productName,
              unitPriceP: l.unitPriceP,
              quantity: l.quantity,
            ),
          )
          .toList(),
    );
  }

  void clear() => state = const CartState();

  List<SaleLineInput> toSaleLines() => state.lines
      .map(
        (l) => SaleLineInput(
          productId: l.productId,
          productName: l.nameAr,
          unitPriceP: l.unitPriceP,
          quantity: l.quantity,
        ),
      )
      .toList();
}

final cartControllerProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);
