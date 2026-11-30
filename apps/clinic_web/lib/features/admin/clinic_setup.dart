import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/widgets/clinic_kit.dart';
import '../../data/clinic_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_kit.dart';

/// D-31 / BW-12: the map location every clinic needs. Null when [text] is fine.
String? clinicLocationError(String? text) {
  final point = parseLatLng(text ?? '');
  if (point == null) return 'Paste a Google Maps link or type "lat, lng"';
  if (!inPakistan(point)) return 'This location is not in Pakistan. Check the numbers.';
  return null;
}

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// D-76: on a clinic that is not open yet. Shows how far its login is, and
/// "Create clinic", which works only once the clinic has set its password.
class ClinicSetupPanel extends ConsumerStatefulWidget {
  const ClinicSetupPanel(this.clinic, {super.key});
  final ClinicAccount clinic;

  @override
  ConsumerState<ClinicSetupPanel> createState() => _ClinicSetupPanelState();
}

class _ClinicSetupPanelState extends ConsumerState<ClinicSetupPanel> {
  ClinicSetup? _setup;
  String? _error;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didUpdateWidget(ClinicSetupPanel old) {
    super.didUpdateWidget(old);
    if (old.clinic.email != widget.clinic.email) _check();
  }

  Future<void> _check() async {
    if (!mounted || _checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final setup = await ref.read(repositoryProvider).clinicSetup(widget.clinic.id);
      if (mounted) setState(() => _setup = setup);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.messageOf(e));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _create() async {
    await runAction(
      context,
      () => ref.read(repositoryProvider).activateClinic(widget.clinic.id),
      success: '${widget.clinic.clinic.name} is created and open.',
    );
    // Refused: show what is still missing.
    await _check();
  }

  Widget _line(bool done, String done_, String waiting) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
              size: 20, color: done ? AppColors.successText : AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(child: Text(done ? done_ : waiting, style: ClinicText.body)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = widget.clinic;
    final setup = _setup;
    final email = setup?.email ?? c.email;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Finish setting up this clinic', style: ClinicText.cardTitle.copyWith(fontSize: 16)),
        const SizedBox(height: 4),
        Text('Patients cannot see it yet. Press Create clinic after the clinic has set its password.', style: ClinicText.small),
        const SizedBox(height: 14),
        _line(true, 'Invite link sent to $email', ''),
        _line(setup?.linkOpened ?? false, 'The clinic opened the link', 'Waiting for the clinic to open the link'),
        _line(setup?.passwordSet ?? false, 'The clinic set its password', 'Waiting for the clinic to set its password'),
        if (_error != null) ...[const SizedBox(height: 4), NoteBox.error(_error!)],
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(
            onPressed: _checking ? null : _check,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(_checking ? 'Checking…' : 'Check again'),
          ),
          OutlinedButton(
            onPressed: () => runAction(context, () => ref.read(repositoryProvider).resendClinicInvite(c.id), success: 'Link sent again to $email.'),
            child: const Text('Send link again'),
          ),
          OutlinedButton(onPressed: () => showEditClinicDialog(context, ref, c), child: const Text('Edit details')),
          FilledButton.icon(onPressed: _create, icon: const Icon(Icons.check_rounded, size: 18), label: const Text('Create clinic')),
        ]),
      ]),
    );
  }
}

/// D-76: correct a clinic's details. A new login email invites that address and
/// stops the old one.
Future<void> showEditClinicDialog(BuildContext context, WidgetRef ref, ClinicAccount c) async {
  final change = await showDialog<(NewClinicDraft, String)>(context: context, builder: (_) => ClinicThemed(child: _EditClinicDialog(c)));
  if (change == null || !context.mounted) return;
  final (details, email) = change;
  final newEmail = email != c.email.trim().toLowerCase();
  if (newEmail) {
    final ok = await confirmDialog(context,
        title: 'Change the clinic login?',
        message: 'A new invite goes to $email. ${c.email} can no longer log in, and the clinic sets a new password.',
        confirmLabel: 'Change email');
    if (!ok || !context.mounted) return;
  }
  final repo = ref.read(repositoryProvider);
  await runAction(
    context,
    () async {
      await repo.updateClinicDetails(c.id, details);
      if (newEmail) await repo.changeClinicEmail(c.id, email);
    },
    success: newEmail ? 'Saved. A new invite was sent to $email.' : 'Clinic details saved.',
  );
}

class _EditClinicDialog extends StatefulWidget {
  const _EditClinicDialog(this.c);
  final ClinicAccount c;

  @override
  State<_EditClinicDialog> createState() => _EditClinicDialogState();
}

class _EditClinicDialogState extends State<_EditClinicDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.c.clinic.name);
  late final _city = TextEditingController(text: widget.c.clinic.city);
  late final _area = TextEditingController(text: widget.c.clinic.area);
  late final _address = TextEditingController(text: widget.c.clinic.address);
  late final _phone = TextEditingController(text: widget.c.clinic.phone);
  late final _location =
      TextEditingController(text: widget.c.clinic.location == null ? '' : formatLatLng(widget.c.clinic.location!));
  late final _owner = TextEditingController(text: widget.c.ownerName);
  late final _ownerPhone = TextEditingController(text: PhoneUtils.normalizeLocal(widget.c.ownerPhone));
  late final _email = TextEditingController(text: widget.c.email);
  late PrintFormat _print = widget.c.printFormat;
  late int _billingDay = widget.c.billingDay;

  List<TextEditingController> get _all => [_name, _city, _area, _address, _phone, _location, _owner, _ownerPhone, _email];

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(String label, TextEditingController c, {FormFieldValidator<String>? validator, String? prefix, String? help}) => LabeledField(
        label,
        help: help,
        child: TextFormField(
          controller: c,
          decoration: InputDecoration(prefixText: prefix),
          validator: validator ?? (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
        ),
      );

  Widget _two(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)]);

  void _save() {
    if (!(_form.currentState?.validate() ?? false)) return;
    final details = NewClinicDraft()
      ..name = _name.text
      ..city = _city.text
      ..area = _area.text
      ..address = _address.text
      ..phone = _phone.text
      ..location = parseLatLng(_location.text)
      ..printFormat = _print
      ..ownerName = _owner.text
      ..ownerPhone = PhoneUtils.toE164(_ownerPhone.text)
      ..billingDay = _billingDay;
    Navigator.pop(context, (details, _email.text.trim().toLowerCase()));
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return AppDialog(
      title: 'Edit clinic details',
      subtitle: 'Plan and monthly fee have their own button.',
      width: 640,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save changes')),
      ],
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _field('Clinic name', _name),
          gap,
          _two(_field('City', _city), _field('Area', _area)),
          gap,
          _two(
            _field('Address', _address),
            _field('Clinic phone', _phone,
                validator: (v) => (v ?? '').replaceAll(RegExp(r'[^0-9]'), '').length < 9 ? 'Enter a valid phone' : null),
          ),
          gap,
          _field('Location (Google Maps link or "lat, lng")', _location, validator: clinicLocationError),
          gap,
          LabeledField(
            'Print format',
            child: Align(
              alignment: Alignment.centerLeft,
              child: AdminTabs<PrintFormat>(
                values: PrintFormat.values,
                selected: _print,
                label: (f) => f == PrintFormat.none ? 'None' : f.label,
                onChanged: (f) => setState(() => _print = f),
              ),
            ),
          ),
          gap,
          _two(
            _field('Manager / senior doctor name', _owner),
            _field('Manager mobile', _ownerPhone,
                prefix: '+92  ', validator: (v) => PhoneUtils.isValidLocal(v ?? '') ? null : 'Enter a valid mobile number'),
          ),
          gap,
          LabeledField(
            'Billing day',
            child: DropdownButtonFormField<int>(
              initialValue: _billingDay,
              items: [for (var i = 1; i <= 28; i++) DropdownMenuItem(value: i, child: Text('$i of each month'))],
              onChanged: (v) => _billingDay = v ?? _billingDay,
            ),
          ),
          gap,
          _field('Clinic login email', _email,
              help: 'Changing it sends a new invite to the new address.',
              validator: (v) => _emailPattern.hasMatch((v ?? '').trim()) ? null : 'Enter a valid email'),
        ]),
      ),
    );
  }
}
