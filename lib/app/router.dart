import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/albums/presentation/albums_screen.dart';
import '../features/create/create_screen.dart';
import '../features/gallery/presentation/gallery_providers.dart';
import '../features/gallery/presentation/photos_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/sharing/presentation/chat_screen.dart';
import '../features/sharing/presentation/person_screen.dart';
import '../features/sharing/presentation/sharing_screen.dart';
import 'shell.dart';

final rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final prefs = ref.read(prefsProvider);
  final router = GoRouter(
    navigatorKey: rootKey, initialLocation: '/photos',
    redirect: (_, state) {
      final done = prefs.getBool(onboardedKey) ?? false;
      if (!done) return state.matchedLocation == '/welcome' ? null : '/welcome';
      return state.matchedLocation == '/welcome' || state.matchedLocation == '/' ? '/photos' : null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(builder: (_, _, shell) => AppShell(shell), branches: [
        for (final (path, screen) in const [('/photos', PhotosScreen()), ('/albums', AlbumsScreen()), ('/create', CreateScreen()), ('/sharing', SharingScreen()), ('/profile', ProfileScreen())])
          StatefulShellBranch(routes: [GoRoute(path: path, builder: (_, _) => screen)]),
      ]),
      GoRoute(path: '/chat/:id', parentNavigatorKey: rootKey, builder: (_, s) => ChatScreen(key: ValueKey(s.pathParameters['id']), id: s.pathParameters['id']!)),
      GoRoute(path: '/person/:id', parentNavigatorKey: rootKey, builder: (_, s) => PersonScreen(uid: s.pathParameters['id']!)),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
