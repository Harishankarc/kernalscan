import 'package:flutter/material.dart';

import '../core/theme/ks_theme.dart';
import 'app_scope.dart';
import 'home_shell.dart';

class KernalScanApp extends StatelessWidget {
  const KernalScanApp({super.key, required this.services, this.banner});

  final AppServices services;

  /// Only the preview entry point sets this ("PREVIEW — simulated camera").
  final String? banner;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: ListenableBuilder(
        listenable: services.settings,
        builder: (context, _) => MaterialApp(
          title: 'KernalScan',
          debugShowCheckedModeBanner: false,
          theme: KsTheme.light(),
          darkTheme: KsTheme.dark(),
          themeMode: services.settings.value.themeMode,
          builder: (context, child) {
            // Dynamic Type is honoured up to 2×; beyond that the camera
            // controls would no longer fit a compact iPhone.
            Widget app = MediaQuery.withClampedTextScaling(
              maxScaleFactor: 2.0,
              child: child!,
            );
            if (banner != null) {
              app = Banner(
                message: banner!,
                location: BannerLocation.topEnd,
                child: app,
              );
            }
            return app;
          },
          home: const HomeShell(),
        ),
      ),
    );
  }
}
