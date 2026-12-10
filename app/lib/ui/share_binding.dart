import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../domain/share/share_providers.dart';
import 'router.dart';
import 'screens/rss/rss_item_tile.dart' show rssArticleLocation;

/// Share target (Android): recebe texto/URL de "Compartilhar", salva como
/// "ler depois" e abre o leitor. Outras plataformas usam "colar link"
/// (botão/Ctrl+V na aba RSS). Chamado uma vez pelo `App`.
class ShareBinding {
  ShareBinding(this._ref);

  final WidgetRef _ref;
  StreamSubscription<List<SharedMediaFile>>? _sub;

  static bool get supported => !kIsWeb && Platform.isAndroid;

  Future<void> start() async {
    if (!supported) return;
    final instance = ReceiveSharingIntent.instance;
    _handle(await instance.getInitialMedia());
    await instance.reset();
    _sub = instance.getMediaStream().listen(_handle, onError: (_) {});
  }

  void _handle(List<SharedMediaFile> files) {
    for (final f in files) {
      if (f.type == SharedMediaType.text || f.type == SharedMediaType.url) {
        unawaited(saveSharedText(_ref, f.path));
        return;
      }
    }
  }

  void dispose() => _sub?.cancel();
}

/// Salva [text] (com uma URL) como "ler depois" e navega ao leitor. Retorna
/// `false` se não havia URL.
Future<bool> saveSharedText(WidgetRef ref, String? text) async {
  final id = await ref.read(shareImportServiceProvider).importText(text);
  if (id == null) return false;
  appRouter.go(rssArticleLocation(id));
  return true;
}
