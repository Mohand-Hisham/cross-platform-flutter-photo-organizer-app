import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/theme.dart';
import '../core/design/widgets.dart';
import '../core/firebase/firebase_providers.dart';
import '../features/auth/presentation/auth_providers.dart';
import '../features/backup/presentation/backup_controller.dart';
import '../features/gallery/presentation/gallery_providers.dart';
import '../features/notifications/push_service.dart';
import '../features/sharing/presentation/sharing_providers.dart';
import 'router.dart';
import 'theme_mode.dart';

class TesseraApp extends ConsumerStatefulWidget {
  const TesseraApp({super.key});
  @override
  ConsumerState<TesseraApp> createState() => _TesseraAppState();
}

class _TesseraAppState extends ConsumerState<TesseraApp> with WidgetsBindingObserver {
  static final _light = buildTheme(Brightness.light), _darkTheme = buildTheme(Brightness.dark);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!ref.read(cloudEnabledProvider)) return;
    final push = ref.read(pushServiceProvider);
    void open(String c) {
      final r = ref.read(routerProvider)..go('/sharing');
      unawaited(r.push('/chat/$c'));
    }

    unawaited(push?.start(open: open, banner: (c, title, body) {
      final context = rootKey.currentContext;
      if (context != null && context.mounted) showNotice(context, '$title: $body', action: 'Open', onAction: () => open(c));
    }).catchError((_) {}));
    ref.listenManual(uidProvider, (old, uid) {
      if (uid == null || uid == old) return;
      unawaited(ref.read(authRepositoryProvider).touch().catchError((_) {}));
      unawaited(push?.register().catchError((_) {}));
    }, fireImmediately: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // The person may be coming back from system settings.
    unawaited(ref.read(galleryAccessProvider.notifier).refresh());
    ref.invalidate(pushStatusProvider);
  }

  @override
  void didHaveMemoryPressure() => PaintingBinding.instance.imageCache.clear();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(cloudEnabledProvider)) {
      ref.watch(deliveryReceiptsProvider);
      ref.watch(backupControllerProvider.select((s) => s.phase));
    }
    return MaterialApp.router(
      title: 'Tessera', debugShowCheckedModeBanner: false, theme: _light, darkTheme: _darkTheme, themeMode: ref.watch(themeModeProvider), routerConfig: ref.watch(routerProvider));
  }
}
