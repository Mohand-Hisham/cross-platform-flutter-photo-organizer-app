import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/design/tokens.dart';
import '../../../core/util/failure.dart';
import '../../../core/util/format.dart';
import '../domain/media.dart';

/// Plays one video. The file is only fetched when the person presses play.
class VideoView extends StatefulWidget {
  const VideoView({super.key, required this.poster, required this.source, required this.current, this.onTap});
  final Widget poster;
  final Future<MediaSource> Function() source;

  /// Pauses when swiped away.
  final bool current;
  final VoidCallback? onTap;
  @override
  State<VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<VideoView> {
  VideoPlayerController? _c;
  bool _loading = false;
  String? _error;

  @override
  void didUpdateWidget(VideoView old) {
    super.didUpdateWidget(old);
    if (!widget.current) unawaited(_c?.pause());
  }

  @override
  void dispose() {
    unawaited(_c?.dispose());
    super.dispose();
  }

  Future<void> _play() async {
    if (_c != null) return _c!.value.isPlaying ? _c!.pause() : _c!.play();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await widget.source();
      final c = switch (s) {
        FileSource(:final path) when !kIsWeb => VideoPlayerController.file(File(path)),
        FileSource(:final path) => VideoPlayerController.networkUrl(Uri.parse(path)),
        BytesSource() => throw const AppFailure("This video can't be played here."),
      };
      await c.initialize();
      if (!mounted) return unawaited(c.dispose());
      setState(() => _c = c);
      await c.play();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: c == null ? widget.poster : Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)))),
        if (_error != null) Container(margin: const EdgeInsets.all(32), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(Radii.control)), child: Text(_error!, textAlign: TextAlign.center))
        else if (c == null) _button(context, false)
        else ValueListenableBuilder(valueListenable: c, builder: (context, v, _) => AnimatedOpacity(opacity: v.isPlaying ? 0 : 1, duration: Motion.normal, child: _button(context, v.isPlaying))),
        if (c != null)
          Positioned(left: 20, right: 20, bottom: 120, child: ValueListenableBuilder(valueListenable: c, builder: (context, v, _) => Row(children: [
            Text(formatDuration(v.position), style: context.type.labelSmall!.copyWith(color: Colors.white)),
            Expanded(child: Slider(
              value: v.position.inMilliseconds.clamp(0, v.duration.inMilliseconds).toDouble(), max: v.duration.inMilliseconds.toDouble().clamp(1, double.infinity),
              onChanged: (x) => c.seekTo(Duration(milliseconds: x.round())))),
            Text(formatDuration(v.duration), style: context.type.labelSmall!.copyWith(color: Colors.white)),
          ]))),
      ]),
    );
  }

  Widget _button(BuildContext context, bool playing) => IconButton(
    tooltip: playing ? 'Pause' : 'Play', onPressed: _loading ? null : _play, iconSize: 40, padding: const EdgeInsets.all(14),
    style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    icon: _loading ? const SizedBox.square(dimension: 40, child: CircularProgressIndicator(color: Colors.white)) : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded));
}
