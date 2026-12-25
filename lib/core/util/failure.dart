import 'dart:async';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// An error whose message is written for the person using the app.
class AppFailure implements Exception {
  const AppFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Thrown when someone backs out of a system dialog. The UI stays quiet about it.
class Cancelled implements Exception {
  const Cancelled();
}

const _offline = "You're offline. Check your connection and try again.";

/// Turns any error into one plain sentence that says what to do next.
String describeError(Object e) => switch (e) {
  AppFailure(:final message) => message,
  FirebaseAuthException(:final code) => switch (code) {
    'invalid-credential' || 'wrong-password' || 'user-not-found' => "That email and password don't match. Try again or reset your password.",
    'email-already-in-use' => 'There is already an account with this email. Sign in instead.',
    'weak-password' => 'Choose a longer password, with at least 8 characters.',
    'invalid-email' => "That doesn't look like an email address.",
    'user-disabled' => 'This account has been suspended.',
    'too-many-requests' => 'Too many attempts. Wait a few minutes and try again.',
    'network-request-failed' => _offline,
    'account-exists-with-different-credential' => 'You already have an account with this email. Sign in the way you did before.',
    'requires-recent-login' => "Sign in again to confirm it's you.",
    'operation-not-allowed' => "This sign-in method isn't turned on yet.",
    _ => "Couldn't sign in. Try again in a moment.",
  },
  FirebaseFunctionsException(:final code, :final message) => switch (code) {
    'internal' || 'unknown' => 'Something went wrong on our side. Try again in a moment.',
    'unavailable' || 'deadline-exceeded' => _offline,
    _ => message ?? 'Something went wrong. Try again.',
  },
  FirebaseException(:final code) => switch (code) {
    'permission-denied' || 'unauthorized' => "You don't have access to this any more.",
    'unavailable' || 'retry-limit-exceeded' => _offline,
    'object-not-found' || 'not-found' => 'This is no longer available.',
    'quota-exceeded' => 'Storage is full.',
    _ => 'Something went wrong. Try again.',
  },
  SocketException() || TimeoutException() => _offline,
  FileSystemException() => "Couldn't read or save the file. Check that your device has free space.",
  _ => 'Something went wrong. Try again.',
};
