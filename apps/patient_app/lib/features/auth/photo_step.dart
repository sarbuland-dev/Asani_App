import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import '../photos/photo_flow.dart';

/// First sign-up, step 1 of 2 (board P17): "Put a face to your profile". Camera or gallery, then the fit
/// screen; the photo is handed to [onChosen] and saved once the profile exists. "Skip for now" goes on
/// without one (it can be added later from the Family tab).
class PhotoStep extends StatefulWidget {
  const PhotoStep({super.key, required this.onChosen, required this.onSkip, required this.onBack});
  final ValueChanged<Uint8List> onChosen;
  final VoidCallback onSkip;
  final VoidCallback onBack;

  @override
  State<PhotoStep> createState() => _PhotoStepState();
}

class _PhotoStepState extends State<PhotoStep> with SingleTickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(vsync: this, duration: const Duration(seconds: 5));

  @override
  void dispose() {
    _sway.dispose();
    super.dispose();
  }

  Future<void> _pick(PhotoSource source) async {
    final jpeg = await choosePhoto(context, source, name: 'You');
    if (jpeg != null) widget.onChosen(jpeg);
  }

  Widget _glass({required Widget child, double radius = 16}) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(color: AppColors.cream.withValues(alpha: 0.14), border: Border.all(color: AppColors.cream.withValues(alpha: 0.22)), borderRadius: BorderRadius.circular(radius)),
            child: child,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _sway.stop();
    } else if (!_sway.isAnimating) {
      _sway.repeat(reverse: true);
    }

    Widget row(IconData icon, String title, String text, {bool first = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: AppColors.cream.withValues(alpha: 0.12)))),
          child: Row(children: [
            Container(width: 36, height: 36, decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(11)), child: Icon(icon, color: AppColors.primary, size: 20)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontSize: 14, fontWeight: FontWeight.w700)),
                Text(text, style: AppText.labelSmall.copyWith(color: AppColors.primarySoft, fontSize: 12)),
              ]),
            ),
          ]),
        );

    return Scaffold(
      backgroundColor: AppColors.navy,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment(-0.2, -1), end: Alignment(0.2, 1), colors: [Color(0xFF00221F), AppColors.navy, AppColors.primaryMid], stops: [0, 0.55, 1]),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 24, 0),
                    child: Row(children: [
                      HeaderBackButton(onPressed: widget.onBack),
                      const Spacer(),
                      _glass(
                        radius: 999,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          child: Text('Step 1 of 2', style: AppText.labelSmall.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Semantics(
                        header: true,
                        child: Text('Put a face to\nyour profile', style: AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 30, fontWeight: FontWeight.w800, height: 1.12, letterSpacing: -0.6)),
                      ),
                      const SizedBox(height: 8),
                      Text('So the family always picks the right person.', style: AppText.bodyMedium.copyWith(color: AppColors.onPrimaryMuted)),
                    ]),
                  ),
                  SizedBox(
                    height: 300,
                    child: LayoutBuilder(builder: (context, c) {
                      final k = c.maxWidth / 390;
                      return Stack(clipBehavior: Clip.none, children: [
                        Positioned(left: 22 * k, top: 70, child: _SidePolaroid(angle: -12, tone: const Color(0xFFD9A982))),
                        Positioned(left: 268 * k, top: 54, child: _SidePolaroid(angle: 11, tone: const Color(0xFFE0B48E))),
                        Positioned(
                          left: (c.maxWidth - 220) / 2,
                          top: 20,
                          child: AnimatedBuilder(
                            animation: _sway,
                            builder: (_, child) => Transform.rotate(angle: (-3 + 1.5 * _sway.value) * math.pi / 180, alignment: Alignment.topCenter, child: child),
                            child: Semantics(
                              button: true,
                              label: 'Take a photo',
                              excludeSemantics: true,
                              onTap: () => _pick(PhotoSource.camera),
                              child: GestureDetector(
                                onTap: () => _pick(PhotoSource.camera),
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 40),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 36, offset: Offset(0, 18))],
                                  ),
                                  child: Stack(clipBehavior: Clip.none, children: [
                                    Container(
                                      width: 200,
                                      height: 200,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(3),
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment(-0.9, -0.9),
                                          tileMode: TileMode.repeated,
                                          colors: [AppColors.cream, AppColors.cream, Color(0xFFE9E4D7), Color(0xFFE9E4D7)],
                                          stops: [0, 0.5, 0.5, 1],
                                        ),
                                      ),
                                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                        Container(
                                          width: 70,
                                          height: 70,
                                          decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                                          child: const Icon(Icons.photo_camera_outlined, color: AppColors.onPrimary, size: 30),
                                        ),
                                        const SizedBox(height: 8),
                                        Text('Tap to add', style: AppText.labelMedium.copyWith(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 13)),
                                      ]),
                                    ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: -34,
                                      child: Center(child: Text('You', style: AppText.titleMedium.copyWith(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700))),
                                    ),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ]);
                    }),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.cream, foregroundColor: AppColors.primary, minimumSize: const Size.fromHeight(54)),
                          onPressed: () => _pick(PhotoSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined, size: 20),
                          label: const Text('Camera'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Material(
                          color: AppColors.cream.withValues(alpha: 0.14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: AppColors.cream.withValues(alpha: 0.22))),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _pick(PhotoSource.gallery),
                            child: SizedBox(
                              height: 54,
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                const Icon(Icons.photo_library_outlined, color: AppColors.onPrimary, size: 20),
                                const SizedBox(width: 8),
                                Text('Gallery', style: AppText.labelLarge.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w600)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: _glass(
                      radius: 22,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: Column(children: [
                          row(Icons.how_to_reg_outlined, 'Book for the right person', 'See the face when you pick who the token is for', first: true),
                          row(Icons.groups_outlined, 'Find family members fast', 'Every person gets a photo in the Family tab'),
                          row(Icons.lock_outline_rounded, 'Private to your family', "Photos stay in your family's app"),
                        ]),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 18),
                    child: Center(
                      child: TextButton(
                        style: TextButton.styleFrom(foregroundColor: AppColors.onPrimaryMuted, minimumSize: const Size(48, 48), textStyle: AppText.labelLarge.copyWith(fontWeight: FontWeight.w600)),
                        onPressed: widget.onSkip,
                        child: const Text('Skip for now'),
                      ),
                    ),
                  ),
                ])),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A faded polaroid beside the main one: a quiet picture of a person.
class _SidePolaroid extends StatelessWidget {
  const _SidePolaroid({required this.angle, required this.tone});
  final double angle;
  final Color tone;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Opacity(
          opacity: 0.75,
          child: Transform.rotate(
            angle: angle * math.pi / 180,
            child: Container(
              padding: const EdgeInsets.fromLTRB(9, 9, 9, 34),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 36, offset: Offset(0, 18))]),
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF9CFAE), Color(0x99FFFFFF)])),
                alignment: Alignment.bottomCenter,
                child: Container(width: 38, height: 44, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(22))),
              ),
            ),
          ),
        ),
      );
}
