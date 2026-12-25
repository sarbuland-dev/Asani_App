import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/launch.dart';
import '../../core/widgets/age.dart';
import '../../core/widgets/line_rows.dart';
import '../auth/phone_field.dart';
import '../../core/widgets/line_sheet.dart';

/// "Mother · 55 · Female"
String patientSubtitle(Patient p, {bool shortGender = false}) => [
      p.relation.label,
      if (p.age() != null) '${p.age()}',
      if (!(p.isSelf && p.birthYear == null)) shortGender ? p.gender.short : p.gender.label,
    ].join(' · ');

/// The same for a page about the person: "You · 34 · Male".
String personLine(Patient p) => p.isSelf ? patientSubtitle(p).replaceFirst(p.relation.label, 'You') : patientSubtitle(p);

enum PersonField { name, relation, age, gender, phone, terms }

/// What is typed about a person: the first sign-up, a new family member, or an edit.
class PersonDraft extends ChangeNotifier {
  PersonDraft.me()
      : existing = null,
        fields = const [PersonField.name, PersonField.age, PersonField.gender, PersonField.phone, PersonField.terms],
        me = true {
    _listen();
  }

  PersonDraft.member({this.existing, Relation? relation})
      : me = false,
        fields = existing?.isSelf ?? false
            ? const [PersonField.name, PersonField.age, PersonField.gender]
            : const [PersonField.name, PersonField.relation, PersonField.age, PersonField.gender, PersonField.phone] {
    final p = existing;
    _relation = relation ?? p?.relation;
    if (p != null) {
      name.text = p.name;
      age.text = p.age()?.toString() ?? '';
      if (p.patientPhone != null) phone.text = PhoneUtils.formatLocal(p.patientPhone!.substring(3));
      _gender = p.gender == Gender.other && p.birthYear == null ? null : p.gender;
    }
    _listen();
    _first = _all;
  }

  static const maxName = 60;
  final Patient? existing;
  final bool me;
  final List<PersonField> fields;
  final name = TextEditingController(), age = TextEditingController(), phone = TextEditingController();
  Gender? _gender;
  Relation? _relation;
  bool _agreed = false;
  String? _phoneError;
  String _first = '';

  void _listen() {
    for (final c in [name, age]) {
      c.addListener(notifyListeners);
    }
    phone.addListener(() {
      if (_phoneError != null && phone.text != _refused) _phoneError = null;
      notifyListeners();
    });
  }

  Gender? get gender => _gender;
  set gender(Gender? v) {
    _gender = v;
    notifyListeners();
  }

  Relation? get relation => _relation;
  set relation(Relation? v) {
    _relation = v;
    notifyListeners();
  }

  bool get agreed => _agreed;
  set agreed(bool v) {
    _agreed = v;
    notifyListeners();
  }

  /// The server refused this number (it belongs to another account); goes away when the number is changed.
  String _refused = '';
  String? get phoneError => _phoneError;
  set phoneError(String? v) {
    _phoneError = v;
    _refused = phone.text;
    notifyListeners();
  }

  String get cleanName => name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  int? get ageValue => parseAge(age.text);
  String? get phoneE164 => phone.text.trim().isEmpty ? null : PhoneUtils.toE164(phone.text);

  bool ticked(PersonField f) => switch (f) {
        PersonField.name => cleanName.length >= 2 && cleanName.length <= maxName,
        PersonField.relation => _relation != null,
        PersonField.age => ageValue != null,
        PersonField.gender => _gender != null,
        PersonField.phone => PhoneUtils.isValidLocal(phone.text) && _phoneError == null,
        PersonField.terms => _agreed,
      };

  /// A family member's phone may stay empty.
  bool get valid => fields.every((f) => ticked(f) || (f == PersonField.phone && !me && phone.text.trim().isEmpty));

  String get _all => [cleanName, _relation?.name, age.text.trim(), _gender?.name, phone.text.trim()].join('|');
  bool get changed => _all != _first;

  @override
  void dispose() {
    name.dispose();
    age.dispose();
    phone.dispose();
    super.dispose();
  }
}

/// The fields of a person on the line (board P17): each circle gets its tick when the field is right, and the line runs on
/// to the next one.
class PersonFields extends StatefulWidget {
  const PersonFields({super.key, required this.draft, this.enabled = true, this.underName, this.after, this.run});
  final PersonDraft draft;
  final bool enabled;

  /// A note under the name (a person with this name is already there).
  final Widget? underName;

  /// Below the fields, without a circle.
  final Widget? after;
  final Animation<double>? run;

  @override
  State<PersonFields> createState() => _PersonFieldsState();
}

class _PersonFieldsState extends State<PersonFields> {
  late final _terms = TapGestureRecognizer()..onTap = () => openUrl(context, AppLinks.terms);
  late final _privacy = TapGestureRecognizer()..onTap = () => openUrl(context, AppLinks.privacy);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.draft,
        builder: (context, _) {
          final d = widget.draft;
          final open = d.fields.indexWhere((f) => !d.ticked(f));
          return LineRows(
            reached: open < 0 ? d.fields.length - 1 : open,
            gap: MediaQuery.sizeOf(context).height < 700 ? 14 : 28,
            run: widget.run,
            rows: [
              for (final f in d.fields)
                LineRow(
                  _field(f),
                  node: d.ticked(f) ? LineNode.done : LineNode.open,
                  onCircle: f == PersonField.terms && widget.enabled ? () => d.agreed = !d.agreed : null,
                ),
              if (widget.after != null) LineRow(widget.after!),
            ],
          );
        },
      );

  Widget _field(PersonField f) {
    final d = widget.draft;
    return switch (f) {
      PersonField.name => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LineField(
            label: 'Full name',
            hint: d.me ? 'Ali Khan' : 'Shazia Begum',
            controller: d.name,
            enabled: widget.enabled,
            capitalization: TextCapitalization.words,
            action: TextInputAction.next,
            autofill: d.me ? const [AutofillHints.name] : null,
            formatters: [LengthLimitingTextInputFormatter(PersonDraft.maxName)],
          ),
          ?widget.underName,
        ]),
      PersonField.relation => _RelationField(value: d.relation, onTap: widget.enabled ? _pickRelation : null),
      PersonField.age => LineField(
          label: 'Age',
          hint: 'In years',
          controller: d.age,
          enabled: widget.enabled,
          keyboard: TextInputType.number,
          action: TextInputAction.done,
          formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
          error: d.age.text.isNotEmpty && d.ageValue == null ? 'Age must be 0 to $maxAge.' : null,
        ),
      PersonField.gender => Row(children: [
          for (final g in Gender.values) ...[
            Expanded(child: _Choice(label: g.label, on: d.gender == g, onTap: widget.enabled ? () => d.gender = g : null)),
            if (g != Gender.values.last) const SizedBox(width: 7),
          ],
        ]),
      PersonField.phone => LineField(
          label: d.me ? 'Mobile number' : 'Phone (optional)',
          hint: '3XX XXXXXXX',
          prefix: '+92 ',
          controller: d.phone,
          enabled: widget.enabled,
          keyboard: TextInputType.phone,
          action: TextInputAction.done,
          autofill: d.me ? const [AutofillHints.telephoneNumberNational] : null,
          formatters: [PkPhoneFormatter()],
          error: d.phoneError ?? (PhoneUtils.digits(d.phone.text).length == 10 && !PhoneUtils.isValidLocal(d.phone.text) ? 'Enter 10 digits starting with 3.' : null),
          note: d.me ? 'Your clinic uses it to find your visits and contact you.' : null,
        ),
      PersonField.terms => _termsRow(d),
    };
  }

  Widget _termsRow(PersonDraft d) {
    final link = AppText.bodyLarge.copyWith(
        fontSize: 14.5, color: AppColors.accent, fontWeight: FontWeight.w700, decoration: TextDecoration.underline, decorationColor: AppColors.accent);
    void flip() => d.agreed = !d.agreed;
    // Screen readers get one named checkbox; the links stay separate. The circle on the line is the box.
    return Semantics(
      container: true,
      checked: d.agreed,
      label: 'Accept the Terms and Privacy Policy',
      onTap: widget.enabled ? flip : null,
      child: InkWell(
        excludeFromSemantics: true,
        onTap: widget.enabled ? flip : null,
        borderRadius: BorderRadius.circular(Radii.button),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text.rich(TextSpan(style: AppText.bodyLarge.copyWith(fontSize: 14.5), children: [
              const TextSpan(text: 'I agree to the '),
              TextSpan(text: 'Terms', style: link, recognizer: _terms),
              const TextSpan(text: ' and '),
              TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
            ])),
          ),
        ),
      ),
    );
  }

  static const _relations = [
    Relation.mother,
    Relation.father,
    Relation.spouse,
    Relation.son,
    Relation.daughter,
    Relation.brother,
    Relation.sister,
    Relation.other,
  ];

  Future<void> _pickRelation() async {
    FocusScope.of(context).unfocus();
    final r = await showLineSheet<Relation>(
      context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Relation', style: AppText.titleLarge),
            const SizedBox(height: Gap.lg),
            for (var i = 0; i < _relations.length; i += 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  for (final r in _relations.sublist(i, i + 2)) ...[
                    Expanded(child: _Choice(label: r.label, on: widget.draft.relation == r, onTap: () => Navigator.pop(ctx, r))),
                    if (r == _relations[i]) const SizedBox(width: 10),
                  ],
                ]),
              ),
          ]),
        ),
      ),
    );
    if (r != null) widget.draft.relation = r;
  }
}

/// A cream field with its small label inside.
class LineField extends StatefulWidget {
  const LineField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.enabled = true,
    this.keyboard,
    this.action,
    this.capitalization = TextCapitalization.none,
    this.formatters,
    this.autofill,
    this.prefix,
    this.error,
    this.note,
  });
  final String label, hint;
  final String? prefix, error, note;
  final TextEditingController controller;
  final bool enabled;
  final TextInputType? keyboard;
  final TextInputAction? action;
  final TextCapitalization capitalization;
  final List<TextInputFormatter>? formatters;
  final List<String>? autofill;

  @override
  State<LineField> createState() => _LineFieldState();
}

class _LineFieldState extends State<LineField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, value = AppText.titleMedium.copyWith(fontSize: 17.5, fontWeight: FontWeight.w700);
    final bad = w.error != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: w.enabled ? _focus.requestFocus : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsets.fromLTRB(18, 0, 14, 0),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.raised,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: bad ? AppColors.danger : (_focus.hasFocus ? AppColors.accent : AppColors.raised), width: 2),
          ),
          child: TextField(
            controller: w.controller,
            focusNode: _focus,
            enabled: w.enabled,
            keyboardType: w.keyboard,
            textInputAction: w.action,
            textCapitalization: w.capitalization,
            inputFormatters: w.formatters,
            autofillHints: w.autofill,
            style: value,
            decoration: InputDecoration(
              labelText: w.label,
              floatingLabelBehavior: FloatingLabelBehavior.always,
              // The label shrinks to three quarters when it floats.
              labelStyle: AppText.labelSmall.copyWith(fontSize: 12.5 / 0.75, color: AppColors.textSecondary),
              floatingLabelStyle: AppText.labelSmall.copyWith(fontSize: 12.5 / 0.75, color: AppColors.textSecondary),
              hintText: w.hint,
              hintStyle: value.copyWith(fontWeight: FontWeight.w500, color: AppColors.textMuted),
              prefixText: w.prefix,
              prefixStyle: value,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
            ),
          ),
        ),
      ),
      if (bad)
        Padding(
          padding: const EdgeInsets.only(top: Gap.xs, left: Gap.xs),
          child: Semantics(liveRegion: true, child: Text(w.error!, style: AppText.labelSmall.copyWith(fontSize: 12.5, color: AppColors.dangerText))),
        )
      else if (w.note != null)
        Padding(
          padding: const EdgeInsets.only(top: Gap.xs, left: Gap.xs),
          child: Text(w.note!, style: AppText.labelSmall.copyWith(fontSize: 12.5, color: AppColors.textSecondary)),
        ),
    ]);
  }
}

class _RelationField extends StatelessWidget {
  const _RelationField({required this.value, required this.onTap});
  final Relation? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Relation${value == null ? '' : ', ${value!.label}'}',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: AppColors.raised,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 70),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 14, 8),
                child: Row(children: [
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Relation', style: AppText.labelSmall.copyWith(fontSize: 12.5, color: AppColors.textSecondary)),
                      Text(value?.label ?? 'Choose',
                          style: AppText.titleMedium.copyWith(
                              fontSize: 17.5, fontWeight: value == null ? FontWeight.w500 : FontWeight.w700, color: value == null ? AppColors.textMuted : AppColors.textPrimary)),
                    ]),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// One of a few answers: solid when chosen, cream otherwise.
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.reduced(context) ? Duration.zero : Motion.fast,
          height: 54,
          decoration: BoxDecoration(color: on ? AppColors.fill : AppColors.raised, borderRadius: BorderRadius.circular(16)),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: AppText.labelMedium.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? AppColors.onFill : AppColors.textPrimary)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
