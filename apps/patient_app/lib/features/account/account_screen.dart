import 'dart:async';

import 'package:asani_core/asani_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/launch.dart';
import '../../core/config/app_info.dart';
import '../../core/config/env.dart';
import '../../core/errors/app_exception.dart';
import 'package:asani_ui/asani_ui.dart';
import '../../core/utils/device.dart';
import '../../core/widgets/person_photo.dart';
import '../../data/providers.dart';
import '../../core/theme/appearance.dart';
import 'account_sheets.dart';
import 'logo_slider.dart';
import 'phone_sheet.dart';
import '../../data/repositories/repositories.dart';
import '../home/home_screen.dart' show showCityPicker;
import '../../core/widgets/bottom_clearance.dart';
import '../../core/widgets/line_sheet.dart';


/// S-16 Account (PRD F-10).
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final settings = ref.watch(settingsProvider).value;
    ref.watch(myTokensProvider); // refresh demo tools when tokens change
    final sim = ref.watch(queueSimulatorProvider);
    ref.watch(myPatientsProvider); // the delete panel says how many profiles will go
    final isXiaomi = ref.watch(isXiaomiPhoneProvider).value ?? false;
    final simDoctors = sim.doctorsWithMyActiveTokens();
    if (user == null) return const Scaffold(body: SizedBox());

    final on = _alertsOn(user, settings);
    final city = ref.watch(selectedCityProvider);
    Widget card(List<Widget> children) => Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border), boxShadow: AppColors.cardShadow),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        );

    return StatusBarScrim(
      child: Scaffold(
      body: ListView(
        padding: EdgeInsets.only(bottom: bottomClearance(context)),
        children: [
          // Board P6 S-16: "Account" and a cream card with the user. The name is
          // changed from Family > the Self profile > Edit (that also updates the account).
          Container(
            decoration: AppColors.headerBox(Radii.header),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, Gap.xl, 20, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Account', style: AppText.headline.copyWith(color: AppColors.onPrimary, fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: Gap.lg),
                  Row(children: [
                    Builder(builder: (context) {
                      final self = ref.watch(selfPatientProvider);
                      if (self != null) {
                        return PersonPhoto(patientId: self.id, name: user.name, size: 52, background: AppColors.raised, foreground: AppColors.accent);
                      }
                      return Container(
                        width: 52,
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: AppColors.raised, shape: BoxShape.circle),
                        child: Text(Fmt.initials(user.name), style: AppText.labelLarge.copyWith(color: AppColors.accent, fontWeight: FontWeight.w800)),
                      );
                    }),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(user.name,
                            style: AppText.titleMedium.copyWith(color: AppColors.onPrimary, fontSize: 17, fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        if (user.email.isNotEmpty)
                          Text(user.email,
                              style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, Gap.md, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: Entrance.list([
              card([
                _NotificationsTile(on: on),
                _Tile(icon: Icons.location_on_outlined, label: 'City', value: city, onTap: () => showCityPicker(context, ref)),
                // Board P18: no sheet; the logo slider sits in the row (D-106).
                _Tile(
                  icon: Icons.contrast_rounded,
                  label: 'Appearance',
                  value: ref.watch(appearanceProvider).label,
                  trailing: const LogoSlider(),
                ),
                // D-52: the login email can't be changed here.
                _Tile(icon: Icons.mail_outline_rounded, label: 'Email', value: user.email),
                // D-52 (S-4): the number is not verified; one number per Asani account.
                _Tile(
                  icon: Icons.phone_outlined,
                  label: 'Mobile number',
                  value: Fmt.phone(user.phone),
                  action: 'Edit',
                  onTap: () => showPhoneSheet(context, ref, user.phone),
                  last: true,
                ),
              ]),
              // Autostart tip: only Xiaomi/Redmi/POCO phones need it.
              if (isXiaomi) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
                  decoration: BoxDecoration(color: AppColors.warningContainer, borderRadius: BorderRadius.circular(16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(
                      TextSpan(children: [
                        const TextSpan(text: 'Using a Xiaomi or Redmi phone? ', style: TextStyle(fontWeight: FontWeight.w700)),
                        const TextSpan(text: 'Turn on Autostart so alerts arrive on time.'),
                      ]),
                      style: AppText.labelSmall.copyWith(color: AppColors.warningText, fontSize: 13, height: 1.5),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        style: TextButton.styleFrom(foregroundColor: AppColors.warningText),
                        onPressed: () => _showMiuiGuide(context),
                        child: const Text('Show me how'),
                      ),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 10),
              card([
                // Board P15: short summaries in a bottom panel; Contact support opens the mail app (D-73).
                _Tile(icon: Icons.shield_outlined, label: 'Privacy Policy', onTap: () => showPrivacyPanel(context)),
                _Tile(icon: Icons.description_outlined, label: 'Terms', onTap: () => showTermsPanel(context)),
                _Tile(icon: Icons.help_outline_rounded, label: 'Contact support', onTap: () => emailSupport(context), last: true),
              ]),
              // Demo mode only: in Firebase mode tools/queue-sim moves the real queue.
              if (Env.isDemo) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(Icons.science_outlined, color: AppColors.accent, size: 20),
                      const SizedBox(width: Gap.sm),
                      Text('Demo tools', style: AppText.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: Gap.xs),
                    Text('The clinic side is simulated. Queues move forward on their own every 15 seconds.', style: AppText.labelSmall),
                    // Own Material so the tile's ripple shows on the cream box.
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Auto-move queues', style: AppText.labelMedium),
                        value: settings?.autoAdvanceQueue ?? true,
                        onChanged: (v) {
                          final repo = ref.read(settingsRepositoryProvider);
                          repo.update(repo.settings.copyWith(autoAdvanceQueue: v));
                        },
                      ),
                    ),
                    for (final d in simDoctors)
                      Padding(
                        padding: const EdgeInsets.only(top: Gap.xs),
                        child: OutlinedButton.icon(
                          onPressed: () => sim.advanceQueue(d.id),
                          icon: const Icon(Icons.skip_next_rounded),
                          label: Text('Next patient · ${d.name}'),
                        ),
                      ),
                    if (simDoctors.isEmpty) Text('Book a token for today to move its queue by hand.', style: AppText.labelSmall),
                  ]),
                ),
              ],
              const SizedBox(height: Gap.lg),
              _ActionCard(
                icon: Icons.logout_rounded,
                title: 'Log out',
                subtitle: 'Sign in again any time with your email',
                danger: false,
                onTap: () {
                  final auth = ref.read(authRepositoryProvider);
                  showLogOutPanel(context, name: user.name, email: user.email, onLogOut: auth.signOut);
                },
              ),
              const SizedBox(height: 10),
              _ActionCard(
                icon: Icons.delete_outline_rounded,
                title: 'Delete account',
                subtitle: 'Removes your profile and family',
                danger: true,
                onTap: () => _deleteAccount(context, ref),
              ),
              const SizedBox(height: 18),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'asani', style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w800)),
                  TextSpan(text: ' · Version $appVersion'),
                ]),
                textAlign: TextAlign.center,
                style: AppText.labelSmall,
              ),
            ])),
          ),
        ],
      ),
    ));
  }

  /// On = the account wants alerts (synced, D-18) AND this phone allows them.
  static bool _alertsOn(AppUser user, AppSettings? settings) =>
      user.queueAlertsEnabled && settings?.notificationsAllowed == true;

  /// The panel lists what goes and needs DELETE typed (board P15, DESIGN S-16).
  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final profiles = ref.read(myPatientsProvider).value?.length ?? 1;
    final photos = ref.read(photoRepositoryProvider), auth = ref.read(authRepositoryProvider);
    await showDeletePanel(context, profiles: profiles, onDelete: () async {
      await photos.removeAll(); // the photos are files: the database cannot delete them
      await auth.deleteAccount();
    });
  }

  void _showMiuiGuide(BuildContext context) {
    showLineSheet<void>(
      context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Keep Asani alerts working', style: AppText.titleLarge),
            const SizedBox(height: Gap.md),
            for (final (i, s) in const [
              'Open Settings → Apps → Manage apps → Asani.',
              'Turn on Autostart.',
              'Battery saver → choose "No restrictions".',
              'Notifications → allow all Asani notifications.',
            ].indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.xs + 2),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.primaryContainer,
                    child: Text('${i + 1}', style: AppText.labelSmall.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(child: Text(s, style: AppText.bodyLarge)),
                ]),
              ),
            const SizedBox(height: Gap.lg),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it')),
          ]),
        ),
      ),
    );
  }
}

/// Notifications on or off; shows that it is working and takes one tap at a time.
class _NotificationsTile extends ConsumerStatefulWidget {
  const _NotificationsTile({required this.on});
  final bool on;

  @override
  ConsumerState<_NotificationsTile> createState() => _NotificationsTileState();
}

class _NotificationsTileState extends ConsumerState<_NotificationsTile> {
  String? _busy;

  Future<void> _tap() async {
    if (_busy != null) return;
    setState(() => _busy = widget.on ? 'Turning off…' : 'Turning on…');
    await _toggle(widget.on);
    if (mounted) setState(() => _busy = null);
  }

  /// Off: only the account switch, so it is off on every phone.
  /// On: account switch on; if this phone hasn't allowed notifications yet,
  /// show the permission primer.
  Future<void> _toggle(bool on) async {
    final auth = ref.read(authRepositoryProvider);
    try {
      await auth.setQueueAlerts(!on);
      if (!mounted) return;
      if (on) {
        showSnack(context, 'Notifications turned off.');
      } else if (ref.read(settingsRepositoryProvider).settings.notificationsAllowed) {
        showSnack(context, 'Notifications turned on.');
      } else {
        unawaited(context.push('/notifications'));
      }
    } catch (e) {
      if (mounted) showSnack(context, AppException.messageOf(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy;
    return _Tile(
      icon: Icons.notifications_none_rounded,
      label: 'Notifications',
      // The web preview never receives pushes.
      chip: busy != null ? null : (kIsWeb ? 'Phone only' : (widget.on ? 'On' : 'Off')),
      chipOn: !kIsWeb && widget.on,
      trailing: busy == null
          ? null
          : IconTheme(
              data: IconThemeData(color: AppColors.accent),
              child: DefaultTextStyle(style: AppText.labelMedium.copyWith(color: AppColors.accent), child: BusyLabel(busy)),
            ),
      onTap: () => kIsWeb ? showSnack(context, 'Queue alerts come to the Asani app on a phone.') : _tap(),
    );
  }
}

/// Log out (dark green) and Delete account (soft red), board P15.
class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.icon, required this.title, required this.subtitle, required this.danger, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = danger ? AppColors.dangerText : AppColors.onFill;
    final soft = danger ? AppColors.dangerText : AppColors.onFillMuted;
    return CardDepth(radius: 20, child: Material(
      color: danger ? AppColors.dangerContainer.withValues(alpha: 0.5) : AppColors.fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: danger ? BorderSide(color: AppColors.danger.withValues(alpha: 0.25)) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Gap.md),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: danger ? AppColors.dangerContainer : AppColors.headerChip, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 20, color: danger ? AppColors.dangerText : AppColors.onPrimary),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppText.labelLarge.copyWith(color: ink, fontSize: 15, fontWeight: FontWeight.w700)),
                Text(subtitle, style: AppText.labelSmall.copyWith(color: soft)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: danger ? AppColors.dangerText : AppColors.onFillMuted),
          ]),
        ),
      ),
    ));
  }
}

class _Tile extends StatelessWidget {
  const _Tile(
      {required this.icon, required this.label, this.value, this.chip, this.chipOn = false, this.action, this.trailing, this.onTap, this.last = false});
  final IconData icon;
  final String label;
  final String? value;

  /// Green text button at the end (e.g. "Edit") instead of the chevron.
  final String? action;
  /// A control at the end; the value then goes under the label.
  final Widget? trailing;
  final String? chip;
  final bool chipOn;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: AppColors.raised))),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 18, color: AppColors.accent),
            ),
            const SizedBox(width: Gap.md),
            // A row with a button (Mobile number) puts its value under the label, so
            // it is never cut; other values sit at the right edge.
            if (action != null || trailing != null)
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: AppText.bodyLarge.copyWith(fontSize: 15)),
                  if (value != null)
                    Text(value!,
                        style: trailing != null
                            ? AppText.labelSmall.copyWith(fontSize: 12)
                            : AppText.labelMedium.copyWith(fontWeight: FontWeight.w700)),
                ]),
              )
            else if (value != null) ...[
              Text(label, style: AppText.bodyLarge.copyWith(fontSize: 15)),
              const SizedBox(width: Gap.md),
            ] else
              Expanded(child: Text(label, style: AppText.bodyLarge.copyWith(fontSize: 15))),
            if (chip != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: chipOn ? AppColors.successContainer : AppColors.dangerContainer,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text(chip!,
                    style: AppText.labelSmall.copyWith(
                        fontSize: 11, fontWeight: FontWeight.w600, color: chipOn ? AppColors.successText : AppColors.dangerText)),
              ),
            if (value != null && action == null && trailing == null)
              Expanded(
                child: Text(value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: AppText.labelMedium.copyWith(fontWeight: FontWeight.w700)),
              ),
            ?trailing,
            if (action != null) ...[
              const SizedBox(width: Gap.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.circular(Radii.pill)),
                child: Text(action!, style: AppText.labelMedium.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700)),
              ),
            ] else if (onTap != null && chip == null)
              Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
          ]),
        ),
      );
}

/// Kept for routes that want to jump to the account tab.
void goAccount(BuildContext context) => context.go('/account');
