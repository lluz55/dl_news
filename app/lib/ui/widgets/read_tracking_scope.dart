import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/search/search_hit.dart';
import '../../domain/stats/reading_stats.dart';
import '../../domain/stats/stats_providers.dart';

/// Mede o tempo em que a tela de leitura fica aberta **e em primeiro plano**
/// e grava um `ReadEvent` local ao sair. Só local (estatísticas pessoais).
class ReadTrackingScope extends ConsumerStatefulWidget {
  const ReadTrackingScope({
    super.key,
    required this.source,
    required this.itemId,
    required this.label,
    required this.child,
  });

  final SearchSource source;
  final String itemId;
  final String label;
  final Widget child;

  @override
  ConsumerState<ReadTrackingScope> createState() => _ReadTrackingScopeState();
}

class _ReadTrackingScopeState extends ConsumerState<ReadTrackingScope>
    with WidgetsBindingObserver {
  final _started = DateTime.now();
  late DateTime _resumedAt = _started;
  Duration _accumulated = Duration.zero;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active && !_foreground) {
      _resumedAt = DateTime.now();
    } else if (!active && _foreground) {
      _accumulated += DateTime.now().difference(_resumedAt);
    }
    _foreground = active;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final total = _accumulated +
        (_foreground ? DateTime.now().difference(_resumedAt) : Duration.zero);
    recordRead(
      ref.read(readEventsRepositoryProvider),
      ReadEvent(
        source: widget.source,
        itemId: widget.itemId,
        label: widget.label,
        startedAt: _started,
        duration: total,
      ),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
