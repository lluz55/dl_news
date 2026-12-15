import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';

/// Capa de matéria direto da rede. Falhou (offline, CORS na Web, 404) =
/// não ocupa espaço.
class RemoteImage extends StatelessWidget {
  const RemoteImage(
    this.url, {
    super.key,
    required this.width,
    required this.height,
    this.padding = EdgeInsets.zero,
  });

  final String url;
  final double width;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final decodeWidth = width.isFinite ? width : 720.0;
    return Image.network(
      url,
      excludeFromSemantics: true,
      cacheWidth: (decodeWidth * ratio).round(),
      frameBuilder: (context, child, frame, sync) => frame == null && !sync
          ? const SizedBox.shrink()
          : Padding(
              padding: padding,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(context.spacing.radius),
                child: SizedBox(width: width, height: height, child: child),
              ),
            ),
      fit: BoxFit.cover,
      width: width,
      height: height,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }
}
