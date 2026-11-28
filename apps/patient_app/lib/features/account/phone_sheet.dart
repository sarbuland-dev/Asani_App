import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../data/providers.dart';
import '../auth/phone_field.dart';

/// Account → Mobile number (board P10, D-52, D-70): a green bottom panel with
/// one box per digit. Not verified; `phone-taken` when another Asani account
/// uses the number. The account's family profiles get the new number.
Future<void> showPhoneSheet(BuildContext context, WidgetRef ref, String current) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: AppColors.primary,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.header))),
    builder: (_) => _PhoneSheet(current: current),
  );
  if (saved == true && context.mounted) showSnack(context, 'Mobile number updated.');
}

class _PhoneSheet extends ConsumerStatefulWidget {
  const _PhoneSheet({required this.current});
  final String current;

  @override
  ConsumerState<_PhoneSheet> createState() => _PhoneSheetState();
}

class _PhoneSheetState extends ConsumerState<_PhoneSheet> {
  late final _controller = TextEditingController(text: PhoneUtils.formatLocal(PhoneUtils.normalizeLocal(widget.current)));
  final _focus = FocusNode();
  String? _error;
  bool _saving = false;

  String get _digits => PhoneUtils.normalizeLocal(_controller.text);
  bool get _valid => PhoneUtils.isValidLocal(_controller.text);

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).updatePhone(_controller.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.messageOf(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// One box per digit: filled cream, the next one outlined, the rest empty.
  Widget _box(int i, String digits) {
    final filled = i < digits.length;
    final next = i == digits.length;
    return Container(
      width: 22,
      height: 48,
      margin: EdgeInsets.only(left: i == 0 ? 0 : (i == 3 ? 8 : 3)),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? AppColors.cream : AppColors.primaryMid,
        borderRadius: BorderRadius.circular(9),
        border: next ? Border.all(color: AppColors.primarySoft, width: 2) : null,
      ),
      child: Text(filled ? digits[i] : '',
          textScaler: TextScaler.noScaling, style: AppText.titleMedium.copyWith(color: AppColors.primary, fontWeight: FontWeight.w800)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final digits = _digits;
    final left = 10 - digits.length;
    final count = left > 0
        ? '${digits.length} of 10 · $left more ${left == 1 ? 'digit' : 'digits'}'
        : (_valid ? '10 of 10' : 'A mobile number starts with 3');

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, bottomClearance(context, Gap.lg)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
            child: Container(
                width: 40, height: 5, decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(3))),
          ),
          const SizedBox(height: Gap.lg),
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.primaryMid, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.phone_outlined, color: AppColors.primarySoft),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Mobile number',
                    style: AppText.titleMedium.copyWith(color: AppColors.onPrimary, fontSize: 20, fontWeight: FontWeight.w800)),
                Text('Type your 10 digits', style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted, fontSize: 13)),
              ]),
            ),
          ]),
          const SizedBox(height: 20),
          // The boxes only show the number; the real text field lies unseen on top and takes the typing.
          Stack(children: [
            ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.primaryMid, borderRadius: BorderRadius.circular(12)),
                    child: Text('+92',
                        textScaler: TextScaler.noScaling,
                        style: AppText.labelLarge.copyWith(color: AppColors.primarySoft, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                  for (var i = 0; i < 10; i++) _box(i, digits),
                ]),
              ),
            ),
            Positioned.fill(
              child: Semantics(
                label: 'Mobile number, 10 digits after +92',
                child: Opacity(
                  opacity: 0,
                  alwaysIncludeSemantics: true,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    autofocus: true,
                    enabled: !_saving,
                    expands: true,
                    maxLines: null,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.telephoneNumberNational],
                    inputFormatters: [PkPhoneFormatter()],
                    showCursor: false,
                    onChanged: (_) => setState(() => _error = null),
                    onSubmitted: (_) => _save(),
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Text(count,
              textAlign: TextAlign.center,
              style: AppText.labelSmall.copyWith(color: AppColors.primarySoft, fontSize: 13, fontWeight: FontWeight.w600)),
          if (_error != null) ...[
            const SizedBox(height: Gap.md),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(color: AppColors.dangerContainer, borderRadius: BorderRadius.circular(14)),
              child: Text(_error!, style: AppText.labelSmall.copyWith(color: AppColors.dangerText, fontSize: 13)),
            ),
          ],
          const SizedBox(height: Gap.lg),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(color: AppColors.primaryMid, borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.info_outline_rounded, size: 18, color: AppColors.noteOnDark),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Please enter your correct mobile number. Your clinic uses it to find your visits and contact you.',
                    style: AppText.labelSmall.copyWith(color: AppColors.noteOnDark, fontSize: 13, height: 1.45)),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: AppColors.cream,
              foregroundColor: AppColors.primary,
              disabledBackgroundColor: AppColors.primaryMid,
              disabledForegroundColor: AppColors.primarySoft,
            ),
            onPressed: _valid && !_saving ? _save : null,
            child: _saving ? const ButtonSpinner() : const Text('Save number'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.onPrimaryMuted, minimumSize: const Size.fromHeight(48)),
            onPressed: _saving ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
        ]),
      ),
    );
  }
}
