import 'package:asani_core/asani_core.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';

import '../../core/utils/launch.dart';
import '../../core/widgets/bottom_clearance.dart';

/// The Account bottom panels (board P15, D-70): Privacy, Terms, Log out and
/// Delete account.
Future<T?> _showPanel<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true, // above the floating nav bar
      isScrollControlled: true,
      showDragHandle: false, // the panel draws its own
      backgroundColor: AppColors.background,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.header))),
      builder: builder,
    );

/// Handle, icon tile, title, one lead line, then [children].
class _Panel extends StatelessWidget {
  const _Panel({required this.icon, required this.tile, required this.ink, required this.title, required this.lead, required this.children});
  final IconData icon;
  final Color tile;
  final Color ink;
  final String title;
  final String lead;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(22, 10, 22, bottomClearance(context)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(color: AppColors.borderStrong, borderRadius: BorderRadius.circular(3)),
            ),
          ),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(18)),
              child: Icon(icon, color: ink, size: 28),
            ),
          ),
          const SizedBox(height: 14),
          Semantics(header: true, child: Text(title, style: AppText.titleLarge.copyWith(fontSize: 24, fontWeight: FontWeight.w800))),
          const SizedBox(height: 6),
          Text(lead, style: AppText.bodyMedium.copyWith(height: 1.5)),
          ...children,
        ]),
      ),
    );
  }
}

/// One point: a small icon tile, a bold line and its explanation.
class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.tile, required this.ink, required this.title, required this.text, this.last = false});
  final IconData icon;
  final Color tile;
  final Color ink;
  final String title;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: AppColors.cream))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: ink),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.labelMedium.copyWith(fontWeight: FontWeight.w700)),
              Text(text, style: AppText.labelSmall.copyWith(fontSize: 13, height: 1.45)),
            ]),
          ),
        ]),
      );
}

/// "Got it", and under it the way to the full page on the website.
Widget _gotIt(BuildContext context, {required String fullLabel, required Uri full}) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Got it')),
        // The panel stays open, so coming back from the browser returns to it.
        _quietButton(fullLabel, () => openUrl(context, full)),
      ]),
    );

Widget _quietButton(String label, VoidCallback? onPressed) => TextButton(
      style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      onPressed: onPressed,
      child: Text(label),
    );

Future<void> showPrivacyPanel(BuildContext context) => _showPanel<void>(context, (ctx) {
      const tile = AppColors.primaryContainer, ink = AppColors.primary;
      return _Panel(
        icon: Icons.shield_outlined,
        tile: tile,
        ink: ink,
        title: 'Your privacy',
        lead: 'The short version. The full policy is on our website.',
        children: [
          const SizedBox(height: 10),
          const _Point(
              icon: Icons.inventory_2_outlined,
              tile: tile,
              ink: ink,
              title: 'What we keep',
              text: 'Your email and phone, and each family profile: name, age, gender and relation.'),
          const _Point(
              icon: Icons.local_hospital_outlined,
              tile: tile,
              ink: ink,
              title: 'What clinics see',
              text: 'Only the profile you book for, so they can call you and match your slip.'),
          const _Point(
              icon: Icons.location_on_outlined,
              tile: tile,
              ink: ink,
              title: 'Your location',
              text: 'Used on your phone to find clinics near you. Never saved on our server.'),
          const _Point(
              icon: Icons.delete_outline_rounded,
              tile: AppColors.dangerContainer,
              ink: AppColors.dangerText,
              title: 'Leave any time',
              text: 'Delete your account in Account. Clinics keep visit records without your name.',
              last: true),
          _gotIt(ctx, fullLabel: 'Read the full Privacy Policy', full: AppLinks.privacy),
        ],
      );
    });

Future<void> showTermsPanel(BuildContext context) => _showPanel<void>(context, (ctx) {
      const tile = AppColors.sandContainer, ink = AppColors.sandInk;
      return _Panel(
        icon: Icons.description_outlined,
        tile: tile,
        ink: ink,
        title: 'Using Asani',
        lead: 'A few simple rules that keep the queue fair for everyone.',
        children: [
          const SizedBox(height: 10),
          const _Point(
              icon: Icons.phone_iphone_rounded,
              tile: tile,
              ink: ink,
              title: 'One phone, one account',
              text: 'Book for your whole family from it. Use a number you answer.'),
          const _Point(
              icon: Icons.event_available_outlined,
              tile: tile,
              ink: ink,
              title: 'Book only when you will go',
              text: 'Cancel in the app if your plans change, so the next person moves up.'),
          const _Point(
              icon: Icons.schedule_rounded,
              tile: tile,
              ink: ink,
              title: 'Be there when it is near',
              text: 'Not there when called? You are skipped, and called next once you check in.'),
          const _Point(
              icon: Icons.emergency_outlined,
              tile: AppColors.dangerContainer,
              ink: AppColors.dangerText,
              title: 'Not for emergencies',
              text: 'Asani is a queue, not medical advice. In an emergency call 1122.',
              last: true),
          _gotIt(ctx, fullLabel: 'Read the full Terms', full: AppLinks.terms),
        ],
      );
    });

/// True when the person tapped "Log out".
Future<bool> showLogOutPanel(BuildContext context, {required String name, required String email}) async =>
    await _showPanel<bool>(
        context,
        (ctx) => _Panel(
              icon: Icons.logout_rounded,
              tile: AppColors.primary,
              ink: AppColors.onPrimary,
              title: 'Log out?',
              lead: 'You can sign in again any time with your email. Your tokens and family stay safe.',
              children: [
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                      color: AppColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: AppColors.primary,
                      child: Text(Fmt.initials(name),
                          style: AppText.labelSmall.copyWith(color: AppColors.onPrimary, fontSize: 13, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.labelLarge.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
                        if (email.isNotEmpty) Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.labelSmall),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: Gap.lg),
                FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.logout_rounded, size: 20), label: const Text('Log out')),
                _quietButton('Stay signed in', () => Navigator.pop(ctx, false)),
              ],
            )) ??
    false;

/// True when the person typed DELETE and tapped "Delete my account".
Future<bool> showDeletePanel(BuildContext context, {required int profiles}) async =>
    await _showPanel<bool>(context, (_) => _DeletePanel(profiles: profiles)) ?? false;

class _DeletePanel extends StatefulWidget {
  const _DeletePanel({required this.profiles});
  final int profiles;

  @override
  State<_DeletePanel> createState() => _DeletePanelState();
}

class _DeletePanelState extends State<_DeletePanel> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _ready => _controller.text.trim() == 'DELETE';

  Widget _removed(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          const Icon(Icons.close_rounded, size: 16, color: AppColors.danger),
          const SizedBox(width: Gap.sm),
          Expanded(child: Text(text, style: AppText.labelSmall.copyWith(fontSize: 13))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final n = widget.profiles;
    OutlineInputBorder border(Color c) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: 1.5));
    return _Panel(
      icon: Icons.delete_outline_rounded,
      tile: AppColors.dangerContainer,
      ink: AppColors.danger,
      title: 'Delete your account?',
      lead: 'This cannot be undone. We will remove:',
      children: [
        const SizedBox(height: 6),
        _removed('Your profile and email login'),
        _removed(n > 1 ? 'All $n family profiles' : 'Your family profile'),
        _removed('Your tokens and follow-ups'),
        const SizedBox(height: Gap.sm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
          decoration: BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.circular(12)),
          child: Text('Clinics keep visit records, without your name.', style: AppText.labelSmall),
        ),
        const SizedBox(height: 14),
        Text('To confirm, type DELETE', style: AppText.labelSmall.copyWith(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _controller,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          style: AppText.titleMedium.copyWith(fontWeight: FontWeight.w800, letterSpacing: 2, color: AppColors.dangerText),
          decoration: InputDecoration(
            hintText: 'Type DELETE',
            filled: true,
            fillColor: AppColors.surface,
            enabledBorder: border(_ready ? AppColors.danger : AppColors.border),
            focusedBorder: border(AppColors.danger),
            suffixIcon: _ready ? const Icon(Icons.check_circle_rounded, color: AppColors.danger) : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: AppColors.surface),
          onPressed: _ready ? () => Navigator.pop(context, true) : null,
          icon: const Icon(Icons.delete_outline_rounded, size: 20),
          label: const Text('Delete my account'),
        ),
        _quietButton('Keep my account', () => Navigator.pop(context, false)),
      ],
    );
  }
}
