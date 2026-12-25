import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/widgets.dart';
import '../domain/media.dart';
import '../domain/search_query.dart';
import '../domain/timeline_layout.dart';
import 'access_gate.dart';
import 'gallery_providers.dart';
import 'media_actions.dart';
import 'media_viewer.dart';
import 'selection.dart';
import 'timeline_grid.dart';

/// Search by date words, file name, kind and favourites.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _text = TextEditingController();
  final _selection = Selection();
  Timer? _debounce;
  var _chips = const GalleryFilter();
  var _filter = const GalleryFilter();

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    _selection.dispose();
    super.dispose();
  }

  void _apply() => setState(() => _filter = SearchQuery.parse(_text.text, base: _chips));
  void _typed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), _apply);
  }

  void _toggle({MediaKind? kind, bool favorites = false}) {
    _chips = GalleryFilter(
      kind: kind == null ? _chips.kind : (_chips.kind == kind ? null : kind),
      favorites: favorites ? !_chips.favorites : _chips.favorites, from: _chips.from, to: _chips.to);
    _apply();
  }

  Future<void> _dates() async {
    if (_chips.from != null) {
      _chips = GalleryFilter(kind: _chips.kind, favorites: _chips.favorites);
      return _apply();
    }
    final now = DateTime.now();
    final r = await showDateRangePicker(context: context, firstDate: DateTime(1990), lastDate: now, helpText: 'Taken between');
    if (r == null) return;
    _chips = GalleryFilter(kind: _chips.kind, favorites: _chips.favorites, from: r.start, to: DateTime(r.end.year, r.end.month, r.end.day + 1));
    _apply();
  }

  void _suggest(String s) {
    _text.text = s;
    _apply();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _selection, builder: (context, _) => Scaffold(
    appBar: _selection.active ? SelectionBar(selection: _selection) : AppBar(
      titleSpacing: 0,
      title: TextField(
        controller: _text, autofocus: true, onChanged: _typed, textInputAction: TextInputAction.search, onSubmitted: (_) => _apply(),
        decoration: InputDecoration(
          hintText: 'Try “March 2024” or a file name', filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero,
          suffixIcon: _text.text.isEmpty ? null : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close_rounded), onPressed: () => _suggest(''))),
      ),
      bottom: PreferredSize(preferredSize: const Size.fromHeight(56), child: SizedBox(height: 56, child: ListView(
        scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(Space.l, 4, Space.l, 8),
        children: [
          for (final (label, on, tap) in [
            ('Photos', _chips.kind == MediaKind.photo, () => _toggle(kind: MediaKind.photo)),
            ('Videos', _chips.kind == MediaKind.video, () => _toggle(kind: MediaKind.video)),
            ('Favourites', _chips.favorites, () => _toggle(favorites: true)),
            (_chips.from == null ? 'Dates' : '${DateFormat('d MMM y').format(_chips.from!)} – ${DateFormat('d MMM y').format(_chips.to!.subtract(const Duration(days: 1)))}', _chips.from != null, () => unawaited(_dates())),
          ]) Padding(padding: const EdgeInsets.only(right: 8), child: FilterChip(label: Text(label), selected: on, onSelected: (_) => tap())),
        ]))),
    ),
    body: AccessGate(child: _filter.isEmpty ? _suggestions() : _results()),
  ));

  Widget _suggestions() {
    final now = DateTime.now();
    final ideas = ['Last month', DateFormat.yMMMM().format(DateTime(now.year - 1, now.month)), 'Videos ${now.year}', 'Favourites', 'Screenshot'];
    return ListView(padding: const EdgeInsets.all(Space.s), children: [
      for (final s in ideas) ListTile(leading: const Icon(Icons.search_rounded), title: Text(s), onTap: () => _suggest(s)),
    ]);
  }

  Widget _results() {
    final page = ref.watch(mediaListProvider(_filter));
    return switch (page) {
      AsyncValue(value: final p?) when p.items.isEmpty && p.complete =>
        const EmptyState(icon: Icons.search_off_rounded, title: 'No matches', body: 'Search looks at dates and file names. Try a month, a year or part of a name.'),
      AsyncValue(value: final p?) => TimelineGrid(
        items: p.items, selection: _selection, density: TimelineDensity.compact, heroScope: 'search', onNearEnd: ref.read(mediaListProvider(_filter).notifier).loadMore,
        onOpen: (i) => pushFade<void>(context, MediaViewer(items: p.items, index: i, heroScope: 'search'))),
      AsyncError(:final error) => ErrorState(error: error, onRetry: () => ref.invalidate(mediaListProvider(_filter))),
      _ => const Loading(),
    };
  }
}
