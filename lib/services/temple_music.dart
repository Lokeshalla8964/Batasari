import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';

/// The temple music on the Tirumala live card (Lokesh, 10 Nov 2026).
///
/// Our own track, made from scratch - drone, temple bells, a plucked
/// melody and a hand drum, nobody's song (build/tmp/marketing/
/// music-options-2026-11-03/src/make_temple_loop.py) - so it can play in
/// the app with no licence. It plays only when tapped, loops, and stops
/// when the app goes to the background, so it never surprises anyone.
/// One player for the whole app: two cards never play over each other.
/// Songs and chants in the traveller's own language are TTD's, on SVBC -
/// the card links to it rather than playing them.
abstract final class TempleMusic {
  static const String _asset = "audio/temple-music.m4a";

  /// On while the music plays; the card's button follows it.
  static final ValueNotifier<bool> playing = ValueNotifier(false);

  static AudioPlayer? _player;
  static bool _watching = false;

  static Future<void> toggle() => playing.value ? stop() : play();

  static Future<void> play() async {
    try {
      final player = _player ??= _newPlayer();
      _watchBackground();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource(_asset));
      playing.value = true;
    } catch (e) {
      debugPrint("TempleMusic: could not play - $e");
      playing.value = false;
    }
  }

  static Future<void> stop() async {
    playing.value = false;

    try {
      await _player?.stop();
    } catch (e) {
      debugPrint("TempleMusic: could not stop - $e");
    }
  }

  static AudioPlayer _newPlayer() {
    final player = AudioPlayer(playerId: "temple-music");

    // Another app taking the sound, or the player stopping by itself:
    // the button shows it.
    player.onPlayerStateChanged.listen(
      (state) => playing.value = state == PlayerState.playing,
      onError: (Object e) => debugPrint("TempleMusic: $e"),
    );

    return player;
  }

  static void _watchBackground() {
    if (_watching) return;
    _watching = true;
    WidgetsBinding.instance.addObserver(_StopInBackground());
  }
}

class _StopInBackground with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      TempleMusic.stop();
    }
  }
}
