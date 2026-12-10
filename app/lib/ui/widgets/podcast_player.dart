import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/tts/linux_audio_backend.dart';
import '../../l10n/gen/app_localizations.dart';
import '../theme/app_spacing.dart';

String _fmt(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}

/// Player de áudio de episódio (podcast) com velocidade. O áudio é
/// transmitido da URL do episódio (`<enclosure>`) — mesmo tráfego de rede
/// que o feed já usa; nada passa por terceiros. Sem estado global: parar de
/// ler o episódio para o áudio (v1).
class PodcastPlayer extends StatefulWidget {
  const PodcastPlayer({super.key, required this.url, this.knownDuration});

  final String url;
  final Duration? knownDuration;

  @override
  State<PodcastPlayer> createState() => _PodcastPlayerState();
}

class _PodcastPlayerState extends State<PodcastPlayer> {
  /// No Linux o `just_audio` usa `just_audio_media_kit` (libmpv). Se o backend
  /// não registrou ou a libmpv não carrega, abre no player padrão do sistema.
  bool _unsupported = !kIsWeb && Platform.isLinux && !linuxAudioBackendReady;

  AudioPlayer? _playerOrNull;
  AudioPlayer get _player => _playerOrNull ??= AudioPlayer();

  Object? _error;
  bool _loaded = false;

  static const _speeds = [1.0, 1.25, 1.5, 2.0];

  @override
  void dispose() {
    _playerOrNull?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (!_loaded) {
        await _player.setUrl(widget.url);
        _loaded = true;
      }
      if (_player.playing) {
        await _player.pause();
      } else {
        await _player.play();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (!kIsWeb && Platform.isLinux) {
            _unsupported = true; // libmpv indisponível: fallback externo
          } else {
            _error = e;
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);

    if (_unsupported) {
      return Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: () => launchUrl(
            Uri.parse(widget.url),
            mode: LaunchMode.externalApplication,
          ),
          icon: const Icon(Icons.headphones),
          label: Text(l10n.podcastOpenExternal),
        ),
      );
    }
    if (_error != null) {
      return Text(l10n.podcastError,
          style: TextStyle(color: theme.colorScheme.error));
    }
    return Card(
      child: Padding(
        padding: EdgeInsets.all(spacing.sm),
        child: StreamBuilder<Duration>(
          stream: _player.positionStream,
          builder: (context, snap) {
            final pos = snap.data ?? Duration.zero;
            final total =
                _player.duration ?? widget.knownDuration ?? Duration.zero;
            final max = total.inMilliseconds.toDouble();
            return Row(
              children: [
                StreamBuilder<PlayerState>(
                  stream: _player.playerStateStream,
                  builder: (context, s) {
                    final playing = s.data?.playing ?? false;
                    final loading = s.data?.processingState ==
                            ProcessingState.loading ||
                        s.data?.processingState == ProcessingState.buffering;
                    return IconButton.filled(
                      tooltip: playing ? l10n.podcastPause : l10n.podcastPlay,
                      onPressed: _toggle,
                      icon: loading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(playing ? Icons.pause : Icons.play_arrow),
                    );
                  },
                ),
                Expanded(
                  child: Slider(
                    value: max <= 0
                        ? 0
                        : pos.inMilliseconds.clamp(0, max.toInt()).toDouble(),
                    max: max <= 0 ? 1 : max,
                    onChanged: !_loaded || max <= 0
                        ? null
                        : (v) =>
                            _player.seek(Duration(milliseconds: v.round())),
                  ),
                ),
                Text('${_fmt(pos)} / ${_fmt(total)}',
                    style: theme.textTheme.labelSmall),
                PopupMenuButton<double>(
                  tooltip: l10n.podcastSpeed,
                  initialValue: _player.speed,
                  icon: const Icon(Icons.speed),
                  onSelected: (v) async {
                    await _player.setSpeed(v);
                    if (mounted) setState(() {});
                  },
                  itemBuilder: (_) => [
                    for (final s in _speeds)
                      PopupMenuItem(value: s, child: Text('${s}x')),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
