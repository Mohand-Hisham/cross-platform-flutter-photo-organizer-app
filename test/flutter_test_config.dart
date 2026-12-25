import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Real fonts, so layout checks measure what people will see.
Future<void> testExecutable(FutureOr<void> Function() run) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (family, file) in const [('Figtree', 'Figtree'), ('Bricolage', 'BricolageGrotesque')]) {
    await (FontLoader(family)..addFont(File('assets/fonts/$file.ttf').readAsBytes().then((b) => ByteData.sublistView(b)))).load();
  }
  await run();
}
