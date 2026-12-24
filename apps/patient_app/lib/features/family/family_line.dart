import 'dart:async';
import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/ring_flight.dart';
import '../../data/providers.dart';
import '../photos/portrait.dart';
import 'person_fields.dart';

/// What the third line says about a person.
typedef MemberNote = ({String text, Color? dot});

/// The family on one winding line (board P13, D-109): a ring for each person, left and right in turn. With only the
/// account owner the line goes on as an empty tube to three places to fill.
class FamilyLine extends ConsumerStatefulWidget {
  const FamilyLine({super.key, required this.people, required this.notes});
  final List<Patient> people;
  final Map<String, MemberNote> notes;

  /// The line draws itself once after the app starts; after that the page is just there.
  @visibleForTesting
  static bool drawn = false;

  @override
  ConsumerState<FamilyLine> createState() => _FamilyLineState();
}

class _FamilyLineState extends ConsumerState<FamilyLine> with TickerProviderStateMixin, RingAway {
  static const _places = [('Mother or father', null), ('Wife or husband', Relation.spouse), ('Children', null)];
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900), value: FamilyLine.drawn ? 1 : 0);

  /// The line pulls into the ring that was tapped.
  late final _pull = AnimationController(vsync: this, duration: const Duration(milliseconds: 450), reverseDuration: const Duration(milliseconds: 600));
  late final _bead = AnimationController(vsync: this, duration: const Duration(seconds: 9));
  final _keys = <String, GlobalKey>{};
  int _tapped = 0;
  bool _on = false;

  bool get _alone => widget.people.length == 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _draw.value = 1;
      _bead.stop();
    } else if (!_on) {
      FamilyLine.drawn = true;
      unawaited(_draw.forward().orCancel.then((_) {
        if (mounted) _bead.repeat();
      }).catchError((_) {}));
    }
    _on = true;
  }

  Future<void> _open(int i) async {
    if (away != null || _pull.isAnimating) return;
    _tapped = i;
    final p = widget.people[i];
    if (!Motion.reduced(context)) await _pull.forward().orCancel.catchError((_) {});
    if (mounted) flyTo('/family/${p.id}', who: p.id, from: RingSpot.of(_keys[p.id]!, 6));
  }

  @override
  void ringBack() => Motion.reduced(context) ? _pull.value = 0 : _pull.reverse();

  @override
  void dispose() {
    for (final c in [_draw, _pull, _bead]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final people = widget.people, n = _alone ? 4 : people.length;
    final grow = MediaQuery.textScalerOf(context).scale(10).clamp(10, 17) / 10;
    final gap = 93.0 * grow;
    const first = 60.0, r = 37.0;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      double y(int i) => first + i * gap;
      double x(int i) => i.isEven ? 76 : w - 76;
      final path = Path()
        ..moveTo(x(0), -10)
        ..lineTo(x(0), y(0));
      final stops = [LinePath(path).length];
      for (var i = 1; i < n; i++) {
        final a = x(i - 1), b = x(i), m = y(i - 1) + gap / 2, g = b > a ? 28 : -28;
        path
          ..lineTo(a, m - 28)
          ..quadraticBezierTo(a, m, a + g, m)
          ..lineTo(b - g, m)
          ..quadraticBezierTo(b, m, b, m + 28)
          ..lineTo(b, y(i));
        stops.add(LinePath(path).length);
      }
      final line = LinePath(path);
      return SizedBox(
        height: y(n - 1) + r + 8,
        child: AnimatedBuilder(
          animation: Listenable.merge([_draw, _pull]),
          builder: (context, _) {
            final head = line.length * LineKit.io(_draw.value), pull = LineKit.io(_pull.value);
            // Each ring pops as the line reaches it.
            double shown(int i) => _draw.isCompleted ? 1 : LineKit.seg(head, stops[i] - 30, stops[i] + 60);
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: CustomPaint(painter: _WindPainter(line: line, stops: stops, solid: _alone ? stops[0] + 50 : null, head: head, pull: pull, tapped: _tapped, bead: _bead)),
              ),
              for (var i = 0; i < n; i++) ...[
                Positioned(
                  left: i.isEven ? 134 : 24,
                  right: i.isEven ? 24 : 134,
                  top: y(i) - gap / 2 + 4,
                  height: gap - 8,
                  child: Opacity(
                    opacity: LineKit.seg(shown(i), 0.4, 1) * (1 - LineKit.seg(_pull.value, 0, 0.55)),
                    child: i < people.length ? _words(people[i], i.isEven) : _emptyWords(_places[i - 1], i.isEven),
                  ),
                ),
                Positioned(
                  left: x(i) - r,
                  top: y(i) - r,
                  width: r * 2,
                  height: r * 2,
                  child: Transform.scale(
                    scale: LineKit.pop(shown(i)),
                    child: Opacity(
                      opacity: i < people.length && away == people[i].id ? 0 : (i == _tapped ? 1 : 1 - pull),
                      child: i < people.length ? _ring(people[i], i) : _place(_places[i - 1]),
                    ),
                  ),
                ),
              ],
            ]);
          },
        ),
      );
    });
  }

  Widget _ring(Patient p, int i) {
    final note = widget.notes[p.id]!;
    return Semantics(
      button: true,
      label: '${p.name}, ${personLine(p)}. ${note.text}',
      excludeSemantics: true,
      onTap: () => _open(i),
      child: GestureDetector(
        onTap: () => _open(i),
        child: KeyedSubtree(
          key: _keys[p.id] ??= GlobalKey(),
          child: RingFace(width: 6, face: FaceDisc(photo: ref.watch(photoProvider(p.id)).value, initials: Fmt.initials(p.name))),
        ),
      ),
    );
  }

  /// The name is as good to press as the ring; screen readers get the ring only.
  Widget _words(Patient p, bool left) {
    final note = widget.notes[p.id]!, dot = note.dot;
    final mark = dot == null ? null : Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle));
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(widget.people.indexOf(p)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: left ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            Text(p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.titleMedium.copyWith(fontSize: 18, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
            Text(personLine(p), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyMedium.copyWith(fontSize: 13.5, height: 1.35, color: AppColors.textSecondary)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (left && mark != null) ...[mark, const SizedBox(width: 7)],
              Flexible(
                child: Text(note.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.labelSmall.copyWith(fontSize: 13, height: 1.35, fontWeight: dot == null ? FontWeight.w500 : FontWeight.w700, color: AppColors.textPrimary)),
              ),
              if (!left && mark != null) ...[const SizedBox(width: 7), mark],
            ]),
          ],
        ),
      ),
    );
  }

  void _add(Relation? relation) => context.push('/family/new${relation == null ? '' : '?relation=${relation.name}'}');

  Widget _place((String, Relation?) place) => Semantics(
        button: true,
        label: 'Add ${place.$1.toLowerCase()}',
        excludeSemantics: true,
        onTap: () => _add(place.$2),
        child: Padding(
          // Smaller than a person's ring (34 instead of 43).
          padding: const EdgeInsets.all(6),
          child: Material(
            color: AppColors.notch,
            shape: CircleBorder(side: BorderSide(color: AppColors.dark ? AppColors.borderStrong : AppColors.border, width: 6)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: () => _add(place.$2), child: Icon(Icons.add_rounded, size: 28, color: AppColors.accent)),
          ),
        ),
      );

  Widget _emptyWords((String, Relation?) place, bool left) => ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _add(place.$2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: left ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            children: [
              Text(place.$1, style: AppText.titleMedium.copyWith(fontSize: 17.5, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
              Text('Tap to add', style: AppText.bodyMedium.copyWith(fontSize: 13.5, color: AppColors.textSecondary)),
            ],
          ),
        ),
      );
}

class _WindPainter extends CustomPainter {
  _WindPainter({required this.line, required this.stops, required this.solid, required this.head, required this.pull, required this.tapped, required this.bead})
      : super(repaint: bead);
  final LinePath line;
  final List<double> stops;

  /// Where the filled part ends (only you); null = the whole line is filled.
  final double? solid;
  final double head, pull;
  final int tapped;
  final Animation<double> bead;

  @override
  void paint(Canvas canvas, Size size) {
    if (solid != null) {
      final tube = line.cut(0, head), empty = AppColors.dark ? AppColors.borderStrong : AppColors.border, page = AppColors.dark ? AppColors.background : AppColors.surface;
      canvas.drawPath(tube, LineKit.stroke(16, empty.withValues(alpha: 1 - pull)));
      canvas.drawPath(tube, LineKit.stroke(11, page.withValues(alpha: 1 - pull)));
    }
    final to = math.min(head, solid ?? line.length), at = math.min(stops[tapped], to);
    final a = at * pull, b = LineKit.mix(to, at, pull);
    if (b - a > 1) canvas.drawPath(line.cut(a, b), LineKit.stroke(15));
    final z = bead.value * 9 * 300;
    if (bead.isAnimating && pull == 0 && z > 4 && z < (solid ?? line.length) - 34) canvas.drawPath(line.cut(z, z + 26), LineKit.stroke(4, AppColors.onFill));
  }

  @override
  bool shouldRepaint(_WindPainter old) => true;
}
