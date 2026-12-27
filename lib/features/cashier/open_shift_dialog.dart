import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import 'cashier_providers.dart';

/// فتح وردية باسم الكاشير ورأس مال افتتاحي
Future<bool> showOpenShiftDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _OpenShiftDialog(),
  );
  return result ?? false;
}

class _OpenShiftDialog extends ConsumerStatefulWidget {
  const _OpenShiftDialog();

  @override
  ConsumerState<_OpenShiftDialog> createState() => _OpenShiftDialogState();
}

class _OpenShiftDialogState extends ConsumerState<_OpenShiftDialog> {
  final _name = TextEditingController();
  final _cash = TextEditingController(text: '0');
  final _nameFocus = FocusNode();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _nameFocus.requestFocus(),
    );
  }

  Future<void> _open() async {
    if (_name.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final clock = ref.read(appClockProvider);
    await ref
        .read(shiftsDaoProvider)
        .openShift(
          cashierName: _name.text.trim(),
          openingCashP: Money.parseToPiasters(_cash.text) ?? 0,
          nowUtc: clock.nowUtc(),
          egyptNow: clock.nowEgypt(),
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: AppColors.glow(AppColors.primary, opacity: .3),
                ),
                child: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'فتح وردية جديدة',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _name,
                focusNode: _nameFocus,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'اسم الكاشير',
                  prefixIcon: Icon(Icons.person_rounded),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _cash,
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _open(),
                decoration: const InputDecoration(
                  labelText: 'رأس المال الافتتاحي (ج.م)',
                  prefixIcon: Icon(Icons.account_balance_wallet_rounded),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _saving ? null : _open,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('بدء الوردية'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _cash.dispose();
    _nameFocus.dispose();
    super.dispose();
  }
}
