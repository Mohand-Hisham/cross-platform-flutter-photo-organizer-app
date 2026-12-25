import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/gallery/presentation/gallery_providers.dart';

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  static const _key = 'app.theme';
  @override
  ThemeMode build() => ThemeMode.values.asNameMap()[ref.read(prefsProvider).getString(_key)] ?? ThemeMode.system;
  void set(ThemeMode m) {
    state = m;
    unawaited(ref.read(prefsProvider).setString(_key, m.name));
  }
}
