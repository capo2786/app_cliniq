// tool/capturas_elegir_clinica_test.dart

/// Capturas de «Elige tu clínica» en un teléfono Android (1080 × 2400,
/// densidad 2,75) con las letras de verdad (Roboto e iconos de Material),
/// para revisarla sin emulador:
///
/// ```bash
/// CAPTURAS=/ruta/de/salida flutter test tool/capturas_elegir_clinica_test.dart
/// ```
///
/// Sale con el tema del sistema claro y oscuro (la aplicación tiene un solo
/// tema, oscuro: las dos deben verse igual) y en cada estado: la lista,
/// buscando, «Cerca de mí», cargando, sin conexión y sin resultados.
///
/// Vive en `tool/` y no en `test/` para que `flutter test` no lo corra con
/// las pruebas: escribe archivos.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app_cliniq/core/tema/tema_app.dart';
import 'package:app_cliniq/features/clinicas/dominio/directorio.dart';
import 'package:app_cliniq/features/clinicas/presentacion/elegir_clinica_page.dart';
import 'package:app_cliniq/features/clinicas/providers/clinica_cubit.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/dobles/clinica.dart';
import '../test/dobles/clinicas.dart';
import '../test/dobles/dobles.dart';

const _quito = Coordenadas(-0.180653, -78.467834);

final _clinicas = <Map<String, Object?>>[
  enDirectorioNandu,
  enDirectorioSur,
  enDirectorioAndina,
  {
    'codigo': 'pacifico',
    'nombre': 'Hospital del Pacífico',
    'colorPrimario': '#0E7490',
    'ciudad': 'Guayaquil',
    'latitud': -2.170998,
    'longitud': -79.922359,
  },
  {
    'codigo': 'valle',
    'nombre': 'Centro de Salud Los Valles',
    'colorPrimario': '#7C3AED',
    'ciudad': 'Cumbayá',
    'latitud': -0.2029,
    'longitud': -78.4335,
  },
  {
    'codigo': 'norte',
    'nombre': 'Clínica Norte Santa Rosa',
    'colorPrimario': '#B45309',
    'ciudad': 'Ibarra',
    'latitud': 0.3517,
    'longitud': -78.1223,
  },
];

Future<void> _cargarLetras() async {
  final raiz =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}'
      '/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final archivo in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Black.ttf',
  ]) {
    roboto.addFont(_leer('$raiz/$archivo'));
  }
  await roboto.load();

  final iconos = FontLoader('MaterialIcons')
    ..addFont(_leer('$raiz/MaterialIcons-Regular.otf'));
  await iconos.load();
}

Future<ByteData> _leer(String ruta) async =>
    ByteData.sublistView(await File(ruta).readAsBytes());

void main() {
  final salida = Directory(
    Platform.environment['CAPTURAS'] ?? 'build/capturas/elegir-clinica',
  );

  setUpAll(() async {
    await _cargarLetras();
    salida.createSync(recursive: true);
  });

  Future<void> capturar(
    WidgetTester tester,
    String nombre, {
    Brightness sistema = Brightness.dark,
    Object? Function(RequestOptions)? responder,
    bool conLista = true,
    Future<void> Function(WidgetTester tester)? antes,
    bool asentar = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.platformBrightnessTestValue = sistema;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final prueba = clinicaCubitDePrueba(
      directorio: _clinicas,
      responderDirectorio: responder,
    );
    addTearDown(prueba.cubit.close);
    final marco = GlobalKey();

    await tester.pumpWidget(
      RepaintBoundary(
        key: marco,
        child: conDatosDeLaClinica(
          BlocProvider<ClinicaCubit>.value(
            value: prueba.cubit,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: temaCliniq(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<bool>(
                          builder: (_) => ElegirClinicaPage(
                            clinicas: prueba.cubit,
                            iniciales: conLista
                                ? leerDirectorio({'clinicas': _clinicas})
                                : null,
                            ubicacion: UbicacionSimulada(_quito),
                            escanear: (_) async => null,
                          ),
                        ),
                      ),
                      child: const Text('abrir'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    if (asentar) {
      await tester.pumpAndSettle();
    } else {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    await antes?.call(tester);

    // Los logotipos de red no cargan en las pruebas: salen sus iniciales.
    await tester.runAsync(() async {
      final limite =
          marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final imagen = await limite.toImage(pixelRatio: 2.75);
      final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
      File('${salida.path}/$nombre.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
      imagen.dispose();
    });
  }

  testWidgets('lista, sistema oscuro', (tester) async {
    await capturar(tester, '01-lista-sistema-oscuro');
  });

  testWidgets('lista, sistema claro', (tester) async {
    await capturar(tester, '02-lista-sistema-claro', sistema: Brightness.light);
  });

  testWidgets('buscando', (tester) async {
    await capturar(
      tester,
      '03-buscando',
      antes: (tester) async {
        await tester.enterText(
          find.byKey(const Key('buscar-clinica')),
          'clinica',
        );
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      },
    );
  });

  for (final (sistema, nombre) in [
    (Brightness.dark, '04-cerca-de-mi-sistema-oscuro'),
    (Brightness.light, '05-cerca-de-mi-sistema-claro'),
  ]) {
    testWidgets('cerca de mí ($nombre)', (tester) async {
      await capturar(
        tester,
        nombre,
        sistema: sistema,
        antes: (tester) async {
          await tester.tap(find.byKey(const Key('cerca-de-mi')));
          await tester.pumpAndSettle();
        },
      );
    });
  }

  testWidgets('cargando', (tester) async {
    final nunca = Completer<Object?>();
    await capturar(
      tester,
      '06-cargando',
      conLista: false,
      asentar: false,
      responder: (_) => nunca.future,
    );
  });

  testWidgets('sin conexión', (tester) async {
    await capturar(
      tester,
      '07-sin-conexion',
      conLista: false,
      responder: (_) => throw errorDeRed(),
    );
  });

  testWidgets('sin resultados', (tester) async {
    await capturar(
      tester,
      '08-sin-resultados',
      antes: (tester) async {
        await tester.enterText(find.byKey(const Key('buscar-clinica')), 'Loja');
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('letra grande (accesibilidad)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await capturar(tester, '09-letra-grande');
  });
}
