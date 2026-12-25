import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config.dart';

/// False until a Firebase project is connected. Accounts, backup and sharing stay hidden behind it.
/// Overridden at start-up.
final cloudEnabledProvider = Provider<bool>((_) => false);

final authProvider = Provider((_) => FirebaseAuth.instance);
final firestoreProvider = Provider((_) => FirebaseFirestore.instance);
final storageProvider = Provider((_) => FirebaseStorage.instance);
final functionsProvider = Provider((_) => FirebaseFunctions.instanceFor(region: AppConfig.functionsRegion));

/// Calls a Cloud Function and returns its result as a string-keyed map.
typedef CallFunction = Future<Map<String, dynamic>> Function(String name, [Map<String, dynamic> data]);

final callProvider = Provider<CallFunction>((ref) {
  final functions = ref.watch(functionsProvider);
  return (name, [data = const {}]) async {
    final r = await functions.httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 120))).call<Object?>(data);
    return deepMap(r.data);
  };
});

/// Platform channels hand back `Map<Object?, Object?>` at every level; this makes them usable.
Map<String, dynamic> deepMap(Object? v) => v is Map ? {for (final e in v.entries) '${e.key}': _deep(e.value)} : <String, dynamic>{};
Object? _deep(Object? v) => v is Map ? deepMap(v) : v is List ? v.map(_deep).toList() : v;

/// Reads a Firestore timestamp that may still be pending on this device.
DateTime? readTime(Object? v) => v is Timestamp ? v.toDate() : null;
