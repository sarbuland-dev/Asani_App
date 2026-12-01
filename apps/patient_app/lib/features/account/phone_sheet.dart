import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../data/providers.dart';
import '../auth/phone_field.dart';

/// Account → Mobile number (board P10, D-84): a white bottom panel with one
/// "+92" field, Save number and Cancel. Not verified; `phone-taken` when another
/// Asani account uses the number. The account's family profiles get the new number.
Future<void> showPhoneSheet(BuildContext context, WidgetRef ref, String current) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: AppColors.surface,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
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
  String? _error;
  bool _saving = false;

  bool get _valid => PhoneUtils.isValidLocal(_controller.text);

  @override
  void dispose() {
    _controller.dispose();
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

  @override
  Widget build(BuildContext context) {
    // Ten digits that cannot be a mobile number: say why Save stays off.
    final notMobile = PhoneUtils.normalizeLocal(_controller.text).length == 10 && !_valid;
    final problem = _error ?? (notMobile ? 'A mobile number starts with 3' : null);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 12, 24, bottomClearance(context, Gap.lg)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
            child: Container(width: 40, height: 5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(3))),
          ),
          const SizedBox(height: 22),
          Text('Mobile number', style: AppText.titleLarge.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Please enter your correct mobile number. Your clinic uses it to find your visits and contact you.',
              style: AppText.bodyMedium.copyWith(color: AppColors.textSecondary, height: 1.5)),
          const SizedBox(height: 20),
          PkPhoneField(
            controller: _controller,
            enabled: !_saving,
            autofocus: true,
            fill: AppColors.surface,
            error: problem != null,
            onChanged: () => setState(() => _error = null),
            onSubmitted: _save,
          ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: Gap.xs),
              child: Text(problem, style: AppText.labelSmall.copyWith(color: AppColors.danger, fontSize: 13)),
            ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.45),
              disabledForegroundColor: AppColors.onPrimary,
            ),
            onPressed: _valid && !_saving ? _save : null,
            child: _saving ? const ButtonSpinner() : const Text('Save number'),
          ),
          const SizedBox(height: Gap.xs),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary, minimumSize: const Size.fromHeight(48)),
            onPressed: _saving ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
        ]),
      ),
    );
  }
}
