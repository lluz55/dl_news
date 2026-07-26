import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Provider que controla se a barra lateral (tablet+) está expandida ou colapsada.
final sidebarExpandedProvider = StateProvider<bool>((ref) => true);
