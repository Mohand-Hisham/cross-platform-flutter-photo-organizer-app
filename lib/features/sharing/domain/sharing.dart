import 'package:flutter/foundation.dart';

import '../../gallery/domain/media.dart';

enum ShareStatus { uploading, pending, accepted, declined, revoked, removed }

@immutable
class Share {
  const Share({required this.id, required this.ownerId, required this.recipientId, required this.conversationId, required this.itemCount, required this.status,
      required this.createdAt, this.albumTitle, this.note, this.bytes = 0});
  final String id, ownerId, recipientId, conversationId;
  final int itemCount, bytes;
  final ShareStatus status;
  final DateTime? createdAt;
  final String? albumTitle, note;
  bool get isAlbum => albumTitle != null;
}

@immutable
class SharedItem {
  const SharedItem({required this.id, required this.share, required this.name, required this.kind, required this.width, required this.height, required this.size, required this.duration, this.takenAt});
  final String id, name;
  final Share share;
  final MediaKind kind;
  final int width, height, size;
  final Duration duration;
  final DateTime? takenAt;
  bool get isVideo => kind == MediaKind.video;
  double get aspectRatio => width <= 0 || height <= 0 ? 1 : width / height;
  String get _base => 'shares/${share.ownerId}/${share.id}/$id';
  String get originalPath => '$_base/original';
  String get thumbPath => '$_base/thumb';
}

@immutable
class LastMessage {
  const LastMessage({required this.isShare, required this.senderId, required this.at, this.text, this.count = 0, this.albumTitle});
  final bool isShare;
  final String senderId;
  final DateTime? at;
  final String? text, albumTitle;
  final int count;
}

@immutable
class Conversation {
  const Conversation({required this.id, required this.otherId, required this.unread, required this.blocked, this.last, this.otherReadAt, this.otherDeliveredAt, this.myDeliveredAt});
  final String id, otherId;
  final int unread;

  /// Either person has blocked the other. The app never says which.
  final bool blocked;
  final LastMessage? last;
  final DateTime? otherReadAt, otherDeliveredAt, myDeliveredAt;
}

enum DeliveryState { sending, sent, delivered, read }

@immutable
class Message {
  const Message({required this.id, required this.senderId, required this.createdAt, required this.pending, this.text, this.shareId, this.count = 0, this.albumTitle});
  final String id, senderId;
  final DateTime? createdAt;

  /// Not yet confirmed by the server.
  final bool pending;
  final String? text, shareId, albumTitle;
  final int count;
  bool get isShare => shareId != null;

  DeliveryState delivery(Conversation c) {
    final at = createdAt;
    if (pending || at == null) return DeliveryState.sending;
    bool reached(DateTime? t) => t != null && !t.isBefore(at);
    return reached(c.otherReadAt) ? DeliveryState.read : reached(c.otherDeliveredAt) ? DeliveryState.delivered : DeliveryState.sent;
  }
}

enum ReportReason {
  nudity('Nudity or sexual content'), minorSafety('Harm to a child', 'minor_safety'), harassment('Harassment or threats'), violence('Violence or gore'),
  spam('Spam or a scam'), impersonation('Pretending to be someone else'), other('Something else');

  const ReportReason(this.label, [this._code]);
  final String label;
  final String? _code;
  String get code => _code ?? name;
}

/// Copies sent to other people.
enum SendQuality {
  /// Resized to 2560 px and stripped of metadata, including where it was taken.
  optimised,

  /// The untouched file.
  original,
}
