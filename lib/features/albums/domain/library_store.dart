import 'package:flutter/foundation.dart';

/// An album made in Tessera. It points at items; it never copies or moves them.
@immutable
class CustomAlbum {
  const CustomAlbum({required this.id, required this.name, required this.createdAt, required this.count, this.coverId});
  final String id, name;
  final DateTime createdAt;
  final int count;

  /// The most recently added item.
  final String? coverId;
}

enum CreationKind { collage, edit }

/// Choices and organisation that live only in Tessera, on this device.
abstract interface class LibraryStore {
  /// Fires after every write.
  Stream<void> get changes;

  /// Explicit choices only: true for favourites, false where a system favourite was turned off.
  Future<Map<String, bool>> favorites();
  Future<void> setFavorite(Iterable<String> assetIds, bool value);

  Future<List<CustomAlbum>> albums();
  Future<CustomAlbum> createAlbum(String name, {Iterable<String> assetIds = const []});
  Future<void> renameAlbum(String id, String name);
  Future<void> deleteAlbum(String id);

  /// Newest additions first.
  Future<List<String>> albumItems(String id);

  /// Returns how many were new to the album.
  Future<int> addToAlbum(String id, Iterable<String> assetIds);
  Future<void> removeFromAlbum(String id, Iterable<String> assetIds);

  Future<List<String>> creations({CreationKind? kind, int limit = 60});
  Future<void> recordCreation(String assetId, CreationKind kind);

  /// Drops every reference to items that no longer exist on the device.
  Future<void> forget(Iterable<String> assetIds);
}
