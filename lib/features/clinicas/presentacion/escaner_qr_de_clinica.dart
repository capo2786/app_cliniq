// lib/features/clinicas/presentacion/escaner_qr_de_clinica.dart

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/tema/tokens.dart';

/// Abre la cámara para leer el QR de una clínica (el del cartel de
/// recepción o el del enlace de registro). Devuelve el texto del QR, o
/// `null` si se cerró sin leer nada.
Future<String?> escanearQrDeClinica(BuildContext context) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const EscanerQrDeClinicaPage(),
    ),
  );
}

/// «Escanear QR de la clínica»: la cámara trasera a pantalla completa, con
/// un marco donde poner el QR. El permiso de la cámara lo pide
/// `mobile_scanner` al abrir; si se niega, se dice y se vuelve.
class EscanerQrDeClinicaPage extends StatefulWidget {
  const EscanerQrDeClinicaPage({super.key});

  @override
  State<EscanerQrDeClinicaPage> createState() => _EscanerQrDeClinicaPageState();
}

class _EscanerQrDeClinicaPageState extends State<EscanerQrDeClinicaPage> {
  final MobileScannerController _camara = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  bool _leido = false;

  @override
  void dispose() {
    _camara.dispose();
    super.dispose();
  }

  void _alDetectar(BarcodeCapture captura) {
    if (_leido) return;

    for (final codigo in captura.barcodes) {
      final texto = codigo.rawValue?.trim() ?? '';
      if (texto.isEmpty) continue;

      _leido = true;
      Navigator.of(context).pop(texto);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lado = MediaQuery.sizeOf(context).shortestSide * 0.68;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _camara,
            onDetect: _alDetectar,
            errorBuilder: (context, error) => _SinCamara(error: error),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: lado,
                height: lado,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: AppColors.acentoClaro, width: 3),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const Key('cerrar-escaner-qr'),
                        tooltip: 'Cerrar',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                        color: Colors.white,
                        iconSize: 28,
                      ),
                      const Spacer(),
                      ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _camara,
                        builder: (context, estado, _) {
                          if (estado.torchState == TorchState.unavailable) {
                            return const SizedBox.shrink();
                          }
                          final encendida = estado.torchState == TorchState.on;
                          return IconButton(
                            tooltip: encendida
                                ? 'Apagar la linterna'
                                : 'Encender la linterna',
                            onPressed: _camara.toggleTorch,
                            icon: Icon(
                              encendida
                                  ? Icons.flashlight_on_rounded
                                  : Icons.flashlight_off_rounded,
                            ),
                            color: Colors.white,
                            iconSize: 26,
                          );
                        },
                      ),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.62),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Semantics(
                      header: true,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Escanea el QR de tu clínica',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Es el del cartel de recepción o el del enlace '
                            'para registrarte. Ponlo dentro del marco.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textoSuave,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SinCamara extends StatelessWidget {
  final MobileScannerException error;

  const _SinCamara({required this.error});

  @override
  Widget build(BuildContext context) {
    final sinPermiso =
        error.errorCode == MobileScannerErrorCode.permissionDenied;

    return ColoredBox(
      color: AppColors.fondoProfundo,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                color: AppColors.alerta,
                size: 44,
              ),
              const SizedBox(height: 14),
              Text(
                sinPermiso
                    ? 'Cliniq no tiene permiso para usar la cámara.'
                    : 'No pudimos abrir la cámara.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.texto,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                sinPermiso
                    ? 'Puedes darlo en los ajustes del teléfono, o elegir tu '
                          'clínica de la lista o con su código.'
                    : 'Elige tu clínica de la lista o con su código.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textoSecundario,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.acentoClaro,
                  minimumSize: const Size(140, 48),
                ),
                child: const Text('Volver'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
