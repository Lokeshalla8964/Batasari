import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/look.dart';
import '../widgets/look_page.dart';

/// The temple music on the Tirupati page (Lokesh, 10 Nov 2026).
///
/// Our own track, made from scratch - drone, temple bells, a plucked
/// melody and a hand drum, nobody's song (build/tmp/marketing/
/// music-options-2026-11-03/src/make_temple_loop.py) - so it can play
/// with no licence. Lokesh: when the page opens it plays by itself, very
/// low, in the background; the only control is a small speaker on the
/// photo to mute it, and a mute is remembered. It stops when the page
/// closes or the app goes to the background. One player for the app.
/// On the web, a browser allows sound only after a tap - opening the
/// page from inside the app is one.
abstract final class TempleMusic {
  static const String _asset = "audio/temple-music.m4a";
  static const double _volume = 0.25;
  static const String _mutedKey = "batasari.templeMusic.muted";

  /// On while the music plays; the speaker follows it.
  static final ValueNotifier<bool> playing = ValueNotifier(false);

  static AudioPlayer? _player;
  static bool _watching = false;

  /// The page opened: play, unless the traveller muted it before.
  static Future<void> autoStart() async {
    if (await _mutedByChoice()) return;
    await _play();
  }

  /// The speaker: mute, or play again - and remember which.
  static Future<void> toggleByChoice() async {
    final mute = playing.value;
    await _rememberMuted(mute);
    if (mute) {
      await stop();
    } else {
      await _play();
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

  static Future<void> _play() async {
    try {
      final player = _player ??= _newPlayer();
      _watchBackground();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(_volume);
      await player.play(AssetSource(_asset), volume: _volume);
      playing.value = true;
    } catch (e) {
      // A browser that wants a tap first: the speaker shows it's off,
      // and tapping it plays.
      debugPrint("TempleMusic: could not play - $e");
      playing.value = false;
    }
  }

  static Future<bool> _mutedByChoice() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_mutedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _rememberMuted(bool muted) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_mutedKey, muted);
    } catch (_) {
      // Remembered for this visit only.
    }
  }

  static AudioPlayer _newPlayer() {
    final player = AudioPlayer(playerId: "temple-music");

    // Another app taking the sound, or the player stopping by itself:
    // the speaker shows it.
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

/// Put on a temple's page: the music starts with the page, comes back
/// when the app returns to the front, and stops when the page closes.
/// Draws nothing.
class TempleMusicAutoplay extends StatefulWidget {
  const TempleMusicAutoplay({super.key});

  @override
  State<TempleMusicAutoplay> createState() => _TempleMusicAutoplayState();
}

class _TempleMusicAutoplayState extends State<TempleMusicAutoplay>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TempleMusic.autoStart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) TempleMusic.autoStart();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    TempleMusic.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// The small speaker on the temple page's photo: the only control for
/// the music (Lokesh: never a row of buttons; "the mute keep it small",
/// 10 Nov 2026). A 30px circle with a 16px icon - smaller than Back -
/// but the tap area stays 44px, so it's still easy to hit.
class TempleSoundButton extends StatelessWidget {
  const TempleSoundButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: TempleMusic.playing,
      builder: (context, on, _) {
        final l = context.look;
        final tooltip = on ? "Mute temple music" : "Play temple music";

        return Semantics(
          button: true,
          label: tooltip,
          excludeSemantics: true,
          onTap: TempleMusic.toggleByChoice,
          child: Tooltip(
            message: tooltip,
            child: InkResponse(
              onTap: TempleMusic.toggleByChoice,
              radius: 22,
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  child: DecoratedBox(
                    decoration: lookRoundDecoration(l),
                    child: SizedBox.square(
                      dimension: 30,
                      child: Icon(
                        on ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                        size: 16,
                        color: on ? l.ink : l.soft,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
