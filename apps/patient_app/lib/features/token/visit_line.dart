import 'dart:math' as math;

import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// A finished visit told by one line (board P5, D-109): from Booked, in loops while you waited, to a tick at Called.
/// No-show: the line stops short of an amber circle. Cancelled: a red cross cuts it. Draws once when the page opens.
class VisitLine extends StatelessWidget {
  const VisitLine({super.key, required this.token});
  final Token token;

  static const _loops = 'M-10 290H310a62 62 0 0 1 0 124'
      'C250 414 250 352 281 352C312 352 312 414 252 414C192 414 192 352 223 352C254 352 254 414 194 414'
      'C134 414 134 352 165 352C196 352 196 414 136 414C76 414 76 352 107 352C138 352 138 414 78 414'
      'a62 62 0 0 0 0 124H300';
  static const _plain = 'M-10 290H310a62 62 0 0 1 0 124H78a62 62 0 0 0 0 124H300';
  static const _missed = 'M-10 290H310a62 62 0 0 1 0 124H78a62 62 0 0 0 0 124H286';
  static const _cut = 'M-10 300H300a60 60 0 0 1 0 120H232';

  static String _time(DateTime? t) => t == null ? '—' : DateFormat('h:mm a').format(t);

  @override
  Widget build(BuildContext context) {
    final status = token.status;
    final sameDay = dayKey(token.createdAt) == token.date;
    final cancelled = status == TokenStatus.cancelled, missed = status == TokenStatus.noShow;
    final waited = token.waitedMinutes;
    final loops = !cancelled && !missed && sameDay && waited != null;
    final booked = (sameDay ? 'Booked' : 'Booked ${Fmt.shortDay(dayKey(token.createdAt))}', _time(token.createdAt));
    final (endLabel, endTime) = cancelled
        ? (token.cancelledByClinic ? 'Cancelled by the clinic' : 'Cancelled', _time(token.cancelledAt))
        : missed
            ? (token.calledAt == null ? 'You were not there' : 'Called, you were not there', _time(token.calledAt))
            : (token.calledAt == null ? 'Completed' : 'Called', _time(token.calledAt ?? token.completedAt));
    final reason = cancelled && token.cancelledByClinic ? (token.cancelReason ?? '').trim() : '';

    return Semantics(
      container: true,
      label: '${booked.$1} ${booked.$2}. '
          '${loops ? 'You waited ${_spent(waited)}. ' : ''}$endLabel $endTime.${reason.isEmpty ? '' : ' $reason.'}',
      child: LineStory(
        seconds: 4,
        builder: (context, t, _) => AspectRatio(
          aspectRatio: 390 / (cancelled ? 270 : 392),
          child: CustomPaint(
            painter: _VisitPainter(
              t: t,
              path: cancelled ? _cut : (loops ? _loops : (missed ? _missed : _plain)),
              status: status,
              booked: booked,
              middle: loops ? ('You waited', waited) : null,
              visitDay: !cancelled && !missed && !sameDay ? Fmt.shortDay(token.date) : null,
              end: (endLabel, endTime),
              reason: reason,
              dark: AppColors.dark,
            ),
          ),
        ),
      ),
    );
  }
}

/// A wait that is over: "38 min", "1 hr 5 min".
String _spent(int minutes) => minutes <= 0 ? '0 min' : Fmt.wait(minutes).replaceFirst('~ ', '');

class _VisitPainter extends CustomPainter {
  _VisitPainter({
    required this.t,
    required this.path,
    required this.status,
    required this.booked,
    required this.middle,
    required this.visitDay,
    required this.end,
    required this.reason,
    required this.dark,
  });
  final double t;
  final String path;
  final TokenStatus status;
  final (String, String) booked;
  final (String, int)? middle;
  final String? visitDay;
  final (String, String) end;
  final String reason;
  final bool dark;

  void _words(Canvas canvas, String label, String value, Offset at, TextAlign align, double p) {
    if (p <= 0) return;
    final o = at + Offset(0, (1 - p) * 12);
    LineKit.text(canvas, label, o - const Offset(0, 29), AppText.labelSmall.copyWith(fontSize: 13, color: AppColors.textSecondary.withValues(alpha: p), fontWeight: FontWeight.w600),
        align: align, maxWidth: 300);
    LineKit.text(canvas, value, o - const Offset(0, 8), AppText.titleLarge.copyWith(color: AppColors.textPrimary.withValues(alpha: p), fontWeight: FontWeight.w800, letterSpacing: -0.5),
        align: align, maxWidth: 300);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 390, seg = LineKit.seg, io = LineKit.io;
    final cancelled = status == TokenStatus.cancelled, missed = status == TokenStatus.noShow;
    canvas.save();
    canvas.scale(s);
    canvas.translate(0, cancelled ? -236 : -226);
    final line = LinePath.svg(path);
    final p = cancelled
        ? io(seg(t, 0.2, 1.6))
        : middle == null
            ? io(seg(t, 0.2, 2.8))
            // To the first loop, slowly through the loops, then on to the tick.
            : 0.33 * io(seg(t, 0.2, 1.1)) + 0.42 * seg(t, 1.1, 2.7) + 0.25 * LineKit.out(seg(t, 2.7, 3.5));
    line.draw(canvas, LineKit.stroke(10), p);
    _words(canvas, booked.$1, booked.$2, Offset(24, cancelled ? 280 : 270), TextAlign.start, seg(t, 0.35, 0.65));

    if (cancelled) {
      final z = seg(t, 1.6, 1.95);
      if (z > 0) {
        final dots = Paint()..color = AppColors.borderStrong.withValues(alpha: z);
        for (var x = 150.0; x > -10; x -= 20) {
          canvas.drawCircle(Offset(x, 420), 5, dots);
        }
        canvas.save();
        canvas.translate(192, 420);
        canvas.scale(LineKit.pop(z));
        canvas.drawPath(LineKit.svg('M-18 -18L18 18M18 -18L-18 18'), LineKit.stroke(10, AppColors.danger));
        canvas.restore();
      }
      final q = seg(t, 1.8, 2.1);
      _words(canvas, end.$1, end.$2, const Offset(24, 482), TextAlign.start, q);
      if (reason.isNotEmpty && q > 0) {
        LineKit.text(canvas, reason, const Offset(24, 496), AppText.labelSmall.copyWith(fontSize: 13, color: AppColors.dangerText.withValues(alpha: q)), align: TextAlign.start, maxWidth: 340);
      }
    } else {
      final z = LineKit.pop(seg(t, 3.4, 3.8));
      if (z > 0) {
        canvas.save();
        canvas.translate(missed ? 326 : 322, 538);
        canvas.scale(z);
        if (missed) {
          final amber = dark ? AppColors.warningText : AppColors.warning;
          LinePath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 27))).dashed(canvas, LineKit.stroke(7, amber), 27 * 2 * math.pi / 8 * 0.42, 27 * 2 * math.pi / 8 * 0.58);
        } else {
          canvas.drawCircle(Offset.zero, 32, Paint()..color = AppColors.fill);
          canvas.drawPath(LineKit.svg('M-13 1L-4 10L14 -9'), LineKit.stroke(7, AppColors.onFill));
        }
        canvas.restore();
      }
      if (middle case (final label, final minutes)) {
        _words(canvas, label, _spent((minutes * seg(t, 1.1, 2.7)).round()), const Offset(195, 482), TextAlign.center, seg(t, 1.3, 1.6));
      } else if (visitDay != null) {
        _words(canvas, 'Visit day', visitDay!, const Offset(310, 394), TextAlign.end, seg(t, 1.3, 1.6));
      }
      _words(canvas, end.$1, end.$2, const Offset(78, 598), TextAlign.start, seg(t, 3.3, 3.6));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_VisitPainter old) => old.t != t || old.dark != dark || old.status != status || old.end != end;
}
