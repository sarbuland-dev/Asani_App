import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:asani_ui/asani_ui.dart';

/// Public links. `asani.app` is a placeholder until the domain is decided (PRD Q-06).
abstract final class AppLinks {
  /// The public page in `site/privacy/`, published by GitHub Pages (D-71).
  static final privacy = Uri.parse('https://sarbuland-dev.github.io/Asani_App/privacy/');
  static final terms = Uri.parse('https://asani.app/terms');
  /// Account → Contact support (D-73); change the address here only.
  static const supportEmail = 'asanisupport@gmail.com';
  static final support = Uri.parse('mailto:$supportEmail?subject=Asani%20app%20support');
}

Future<void> openUrl(BuildContext context, Uri uri,
    {LaunchMode mode = LaunchMode.externalApplication, String failure = "Couldn't open this link."}) async {
  final ok = await launchUrl(uri, mode: mode).catchError((_) => false);
  if (!ok && context.mounted) showSnack(context, failure);
}

/// Opens the mail app; without one, the message shows the address to write to.
Future<void> emailSupport(BuildContext context) =>
    openUrl(context, AppLinks.support, failure: 'No email app found. Write to ${AppLinks.supportEmail}');

Future<void> callNumber(BuildContext context, String phone) =>
    openUrl(context, Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), '')));

Future<void> openDirections(BuildContext context, Clinic clinic) {
  final query = clinic.location != null
      ? '${clinic.location!.lat},${clinic.location!.lng}'
      : '${clinic.name}, ${clinic.address}, ${clinic.city}';
  return openUrl(context, Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query}));
}
