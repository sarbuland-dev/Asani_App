import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/net/connectivity.dart';
import 'core/router/app_router.dart';
import 'data/providers.dart';
import 'package:asani_ui/asani_ui.dart' hide AppColors;

class ClinicWebApp extends ConsumerWidget {
  const ClinicWebApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // D-98: internet back, network changed or tab back after a while: open the live feeds again.
    ref.listen(reconnectProvider, (_, _) => ref.read(repositoryProvider).reconnect());
    return MaterialApp.router(
      title: 'Asani Clinic',
      debugShowCheckedModeBanner: false,
      theme: buildDesktopAppTheme(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
