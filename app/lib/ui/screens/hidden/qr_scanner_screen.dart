import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../l10n/gen/app_localizations.dart';

/// `mobile_scanner` só tem backend nativo para Android/iOS/macOS/Web — sem
/// Linux desktop. Telas que oferecem "escanear QR" checam isto para
/// esconder a opção e cair só na entrada manual (que já existe em todo
/// fluxo que usa isto), sem perder funcionalidade, só a conveniência da
/// câmera onde ela não é suportada.
bool get qrScanSupported =>
    kIsWeb || defaultTargetPlatform == TargetPlatform.android;

/// Tela genérica de leitura de QR code: devolve o conteúdo bruto do
/// primeiro código detectado via `Navigator.pop`, ou `null` se o usuário
/// voltar sem escanear nada. Reaproveitada tanto para escanear a chave
/// pública de um contato (`ConversationsScreen`) quanto o QR de vinculação de
/// outro dispositivo (`DeviceSyncImportScreen`) — nunca alcançável por
/// rota do disfarce.
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key, required this.title, this.instruction});

  final String title;
  final String? instruction;

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final _controller = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || capture.barcodes.isEmpty) return;
    final value = capture.barcodes.first.rawValue;
    if (value == null || value.isEmpty) return;
    _handled = true;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error, child) => ColoredBox(
              color: scheme.surface,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.qrScannerCameraError,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          if (widget.instruction != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 32,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.inverseSurface.withAlpha(200),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    widget.instruction!,
                    style: TextStyle(color: scheme.onInverseSurface),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
