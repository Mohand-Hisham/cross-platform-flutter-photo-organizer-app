import 'package:flutter/foundation.dart';

/// What other people can see.
@immutable
class Profile {
  const Profile({required this.uid, required this.username, required this.displayName, this.avatarVersion = 0, this.searchable = true});
  final String uid, username, displayName;

  /// 0 means no picture.
  final int avatarVersion;
  final bool searchable;
  @override
  bool operator ==(Object other) => other is Profile && other.uid == uid && other.username == username && other.displayName == displayName &&
      other.avatarVersion == avatarVersion && other.searchable == searchable;
  @override
  int get hashCode => Object.hash(uid, username, displayName, avatarVersion, searchable);
}

enum BackupScope { selected, all }

@immutable
class BackupSettings {
  const BackupSettings({this.enabled = false, this.scope = BackupScope.selected, this.videos = true, this.wifiOnly = true});
  final bool enabled, videos, wifiOnly;
  final BackupScope scope;
  BackupSettings copyWith({bool? enabled, BackupScope? scope, bool? videos, bool? wifiOnly}) => BackupSettings(
      enabled: enabled ?? this.enabled, scope: scope ?? this.scope, videos: videos ?? this.videos, wifiOnly: wifiOnly ?? this.wifiOnly);
  @override
  bool operator ==(Object other) => other is BackupSettings && other.enabled == enabled && other.scope == scope && other.videos == videos && other.wifiOnly == wifiOnly;
  @override
  int get hashCode => Object.hash(enabled, scope, videos, wifiOnly);
}

/// Private to the owner.
@immutable
class Account {
  const Account({required this.status, this.usedBytes = 0, this.quotaBytes = 0, this.mediaCount = 0, this.backup = const BackupSettings(), this.notifyShares = true, this.notifyMessages = true});
  final String status;
  final int usedBytes, quotaBytes, mediaCount;
  final BackupSettings backup;
  final bool notifyShares, notifyMessages;
  bool get active => status == 'active';
}

sealed class Session {
  const Session();
  String? get uid => null;
}

/// Everything on the device works; cloud features ask to sign in.
class SignedOut extends Session {
  const SignedOut();
}

/// Authenticated, but hasn't chosen a username yet.
class NeedsProfile extends Session {
  const NeedsProfile(this.userId, {this.suggestedName});
  final String userId;
  final String? suggestedName;
}

class SignedIn extends Session {
  const SignedIn({required this.profile, required this.account, required this.email, required this.emailVerified, required this.providers});
  final Profile profile;
  final Account account;
  final String? email;
  final bool emailVerified;

  /// Provider ids such as `password`, `google.com`, `apple.com`.
  final List<String> providers;
  @override
  String get uid => profile.uid;
  bool get hasPassword => providers.contains('password');
}
