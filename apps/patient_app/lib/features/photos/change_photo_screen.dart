import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../core/widgets/line_header.dart';
import '../../core/widgets/ring_flight.dart';
import '../../data/providers.dart';
import 'photo_flow.dart';
import 'portrait.dart';
import '../../core/widgets/dead_end.dart';
import '../../data/keep_data.dart';

/// Add, change or remove a person's photo (board P17b, D-109). The ring of the member page grows into the big portrait;
/// without a photo the line draws a head and shoulders round the letters.
class ChangePhotoScreen extends ConsumerStatefulWidget {
  const ChangePhotoScreen({super.key, required this.patientId, this.from});
  final String patientId;
  final RingSpot? from;

  @override
  ConsumerState<ChangePhotoScreen> createState() => _ChangePhotoScreenState();
}

class _ChangePhotoScreenState extends ConsumerState<ChangePhotoScreen> {
  final _portrait = GlobalKey<PortraitViewState>(), _ring = GlobalKey();
  /// Kept: the router forgets it when it builds the page again.
  late final _from = widget.from;
  bool _busy = false, _saved = false;

  Future<void> _pick(Patient p, PhotoSource source) async {
    if (_busy) return;
    final repo = ref.read(photoRepositoryProvider);
    final jpeg = await choosePhoto(context, source, name: p.name, onSave: (jpeg) => repo.save(p.id, jpeg));
    if (jpeg == null || !mounted) return;
    setState(() => _saved = true);
    _portrait.currentState?.fromRing();
  }

  Future<void> _remove(Patient p) async {
    setState(() => _busy = true);
    try {
      await ref.read(photoRepositoryProvider).remove(p.id);
      if (mounted) setState(() => _saved = false);
    } catch (e) {
      if (mounted) showSnack(context, AppException.messageOf(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(myPatientsProvider);
    void retry() => ref.invalidate(myPatientsProvider);
    if (all.failed) return LoadErrorScreen(error: all.error, onRetry: retry);
    final p = all.value?.where((p) => p.id == widget.patientId).firstOrNull;
    if (p == null) return LoadingScreen(onRetry: retry, onBack: () => leavePage(context));
    final photo = ref.watch(photoProvider(p.id)).value;
    final first = p.name.split(' ').first, initials = Fmt.initials(p.name);
    return RingFlight(
      from: _from,
      target: _ring,
      width: 15,
      face: FaceDisc(photo: photo, initials: initials),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: kStatusBarLight,
        child: Scaffold(
          backgroundColor: AppColors.page,
          body: Column(children: [
            LineHeader(title: "$first's photo", subtitle: photo == null ? 'Add a photo' : 'Change or remove it'),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final s = PortraitViewState.scaleFor(box.biggest), r = (PortraitPath.ringRadius + 7.5) * s;
                return Stack(children: [
                  Positioned.fill(
                    child: RingLanding(from: _from, child: PortraitView(
                      key: _portrait,
                      initials: initials,
                      photo: photo,
                      entry: _from == null ? PortraitEntry.draw : PortraitEntry.ring,
                      wait: _from == null ? const Duration(milliseconds: 200) : RingFlight.enter,
                      tick: _saved && photo != null,
                      title: p.name,
                      caption: photo == null ? 'Letters until you add a photo' : (_saved ? 'New photo saved' : 'Only your family sees this photo'),
                    )),
                  ),
                  // Where the ring lands.
                  Positioned(
                    left: box.maxWidth / 2 - r,
                    top: (PortraitPath.ringCenter.dy - PortraitPath.top) * s - r,
                    child: IgnorePointer(child: SizedBox.square(key: _ring, dimension: r * 2)),
                  ),
                ]);
              }),
            ),
            SizedBox(
              height: 48,
              child: photo == null
                  ? null
                  : TextButton(
                      style: TextButton.styleFrom(foregroundColor: AppColors.dangerText),
                      onPressed: _busy ? null : () => _remove(p),
                      child: Text(_busy ? 'Removing…' : 'Remove photo'),
                    ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, Gap.sm, 24, bottomClearance(context, Gap.xl)),
              child: CameraGallery(
                onCamera: _busy ? null : () => _pick(p, PhotoSource.camera),
                onGallery: _busy ? null : () => _pick(p, PhotoSource.gallery),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
