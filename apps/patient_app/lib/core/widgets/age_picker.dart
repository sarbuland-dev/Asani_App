import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The oldest age the app and the database accept (create_profile, patients).
const maxAge = 120;

/// The typed age, or null when it is empty or outside 0–120.
int? parseAge(String text) {
  final age = int.tryParse(text.trim());
  return age == null || age < 0 || age > maxAge ? null : age;
}

/// Age (boards P2, P6, P10; D-84): a cream box with the number (tap it to type)
/// beside a ruler to slide. The ruler stops at 0 and 120.
class AgePicker extends StatefulWidget {
  const AgePicker({super.key, required this.controller, required this.onChanged, this.enabled = true});

  final TextEditingController controller;
  final VoidCallback onChanged;
  final bool enabled;

  @override
  State<AgePicker> createState() => _AgePickerState();
}

class _AgePickerState extends State<AgePicker> {
  /// Where the ruler rests while no age has been chosen.
  static const _restingAge = 25;
  static const _step = 11.0; // dp per year (board)

  final _focus = FocusNode();
  int _dragFrom = _restingAge;
  double _dragged = 0;

  int get _shown => (int.tryParse(widget.controller.text) ?? _restingAge).clamp(0, maxAge);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _choose(int age) {
    final text = '${age.clamp(0, maxAge)}';
    if (text == widget.controller.text) return;
    widget.controller.text = text;
    HapticFeedback.selectionClick();
    widget.onChanged();
  }

  void _slideStart(DragStartDetails d) {
    _focus.unfocus();
    _dragFrom = _shown;
    _dragged = 0;
  }

  void _slide(DragUpdateDetails d) {
    _dragged += d.delta.dx;
    // The ruler moves with the finger: pulling it left brings higher ages to the mark.
    _choose(_dragFrom - (_dragged / _step).round());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final text = widget.controller.text;
          final age = parseAge(text);
          final wrong = text.isNotEmpty && age == null;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: 72,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: wrong ? AppColors.danger : AppColors.border), boxShadow: AppColors.cardShadow),
              child: Row(children: [
                _numberBox(),
                const SizedBox(width: Gap.sm),
                Expanded(child: _ruler(age)),
              ]),
            ),
            if (wrong)
              Padding(
                padding: const EdgeInsets.only(top: Gap.xs, left: Gap.xs),
                child: Text('Age must be 0 to $maxAge.', style: AppText.labelSmall.copyWith(color: AppColors.danger)),
              ),
          ]);
        },
      );

  Widget _numberBox() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true, // the field inside is the control
        onTap: widget.enabled ? _focus.requestFocus : null,
        child: SizedBox(
          width: 74,
          height: 56,
          child: DecoratedBox(
            decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(12)),
            // The box is already large print, so it does not grow with the text size.
            child: MediaQuery.withNoTextScaling(
              // The field fills the box, so the whole box is its 56 dp tap target.
              child: Stack(fit: StackFit.expand, children: [
                Semantics(
                  label: 'Age in years',
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    enabled: widget.enabled,
                    expands: true,
                    maxLines: null,
                    textAlign: TextAlign.center,
                    textAlignVertical: TextAlignVertical.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
                    style: AppText.titleLarge.copyWith(fontSize: 26, height: 1.1, fontWeight: FontWeight.w800, color: AppColors.accent),
                    decoration: const InputDecoration(
                      hintText: '–',
                      filled: false,
                      isDense: true,
                      // Room under the number for "years".
                      contentPadding: EdgeInsets.only(bottom: 14),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                    ),
                    onChanged: (_) => widget.onChanged(),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 6,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Text('years',
                          textAlign: TextAlign.center,
                          style: AppText.labelSmall.copyWith(fontSize: 11, height: 1.1, color: AppColors.textSecondary)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _ruler(int? age) {
    final enabled = widget.enabled;
    return LayoutBuilder(
      builder: (context, box) => Semantics(
        slider: true,
        label: 'Slide to choose the age',
        value: age == null ? 'not chosen' : '$age years',
        increasedValue: '${(_shown + 1).clamp(0, maxAge)} years',
        decreasedValue: '${(_shown - 1).clamp(0, maxAge)} years',
        onIncrease: enabled ? () => _choose(_shown + 1) : null,
        onDecrease: enabled ? () => _choose(_shown - 1) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onHorizontalDragStart: enabled ? _slideStart : null,
          onHorizontalDragUpdate: enabled ? _slide : null,
          // A tap brings the tapped year to the mark.
          onTapUp: enabled
              ? (d) {
                  _focus.unfocus();
                  _choose(_shown + ((d.localPosition.dx - box.maxWidth / 2) / _step).round());
                }
              : null,
          child: SizedBox(height: 52, child: CustomPaint(painter: _RulerPainter(_shown), size: Size.infinite)),
        ),
      ),
    );
  }
}

/// One tick per year, a taller one with its number every five; the mark in the
/// middle points at [age].
class _RulerPainter extends CustomPainter {
  _RulerPainter(this.age);
  final int age;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    final tick = Paint()
      ..color = AppColors.borderStrong
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final reach = (middle / _AgePickerState._step).floor();
    for (var year = age - reach; year <= age + reach; year++) {
      if (year < 0 || year > maxAge) continue;
      final x = middle + (year - age) * _AgePickerState._step;
      final five = year % 5 == 0;
      canvas.drawLine(Offset(x, five ? 6 : 11), Offset(x, five ? 30 : 25), tick);
      // A number right at an edge would be cut.
      if (five && x > 7 && x < size.width - 7) {
        final label = TextPainter(
          text: TextSpan(text: '$year', style: AppText.labelSmall.copyWith(fontSize: 10, color: AppColors.textSecondary)),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(canvas, Offset(x - label.width / 2, 37));
      }
    }
    canvas.drawLine(
      Offset(middle, 3),
      Offset(middle, 33),
      Paint()
        ..color = AppColors.accent
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.age != age;
}
