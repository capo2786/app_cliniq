// test/elegir_clinica_test.dart

import 'dart:async';

import 'package:app_cliniq/core/app/version_instalada.dart';
import 'package:app_cliniq/core/network/interceptor_de_empresa.dart';
import 'package:app_cliniq/core/storage/almacen_claves.dart';
import 'package:app_cliniq/core/storage/cache_local.dart';
import 'package:app_cliniq/core/storage/credenciales_service.dart';
import 'package:app_cliniq/core/tema/tema_app.dart';
import 'package:app_cliniq/features/auth/data/almacen_de_sesion.dart';
import 'package:app_cliniq/features/auth/presentacion/login_page.dart';
import 'package:app_cliniq/features/auth/presentacion/registro_page.dart';
import 'package:app_cliniq/features/auth/providers/auth_bloc.dart';
import 'package:app_cliniq/features/clinicas/data/almacen_de_clinica.dart';
import 'package:app_cliniq/features/clinicas/data/directorio_service.dart';
import 'package:app_cliniq/features/clinicas/dominio/directorio.dart';
import 'package:app_cliniq/features/clinicas/presentacion/elegir_clinica_page.dart';
import 'package:app_cliniq/features/clinicas/presentacion/hoja_codigo_de_clinica.dart';
import 'package:app_cliniq/features/clinicas/presentacion/primera_eleccion_de_clinica.dart';
import 'package:app_cliniq/features/clinicas/providers/clinica_cubit.dart';
import 'package:app_cliniq/features/clinicas/providers/directorio_cubit.dart';
import 'package:app_cliniq/features/legal/data/legal_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'dobles/clinica.dart';
import 'dobles/clinicas.dart';
import 'dobles/dio_grabador.dart';
import 'dobles/dobles.dart';

/// «Elige tu clínica»: la lista de clínicas visibles para elegir la propia
/// sin escribir códigos (la primera vez y desde «Cambiar de clínica»).
void main() {
  const quito = Coordenadas(-0.180653, -78.467834);
  const panel = 'https://cliniq.gcaicedo-proyectos.com';

  final tres = [enDirectorioAndina, enDirectorioSur, enDirectorioNandu];

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Cliniq',
      packageName: 'ec.cliniq.sage.app',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    VersionInstalada.olvidar();
  });

  tearDown(() => EmpresaDeLasPeticiones.codigo = null);

  group('La lista (dominio)', () {
    final lista = leerDirectorio({'clinicas': tres});

    test('se lee de la API; lo que no trae código se descarta y un código '
        'repetido cuenta una vez', () {
      expect(lista.map((c) => c.clinica.codigo), [
        'andina',
        'sur',
        'principal',
      ]);
      expect(lista[1].ciudad, 'Cuenca');
      expect(lista[1].ubicacion, const Coordenadas(-2.9005, -79.0045));
      expect(lista[1].clinica.logoUrl, contains('logo?e=sur'));
      expect(lista[0].ubicacion, isNull);

      expect(
        leerDirectorio([
          {'nombre': 'Sin código'},
          enDirectorioSur,
          {...enDirectorioSur, 'codigo': 'SUR'},
          {'codigo': 'rara', 'latitud': 95, 'longitud': 0},
          'basura',
        ]).map((c) => (c.clinica.codigo, c.ubicacion)),
        [('sur', const Coordenadas(-2.9005, -79.0045)), ('rara', null)],
      );
      expect(leerDirectorio(null), isEmpty);
    });

    test('el buscador: todas las palabras, en el nombre, la ciudad o el '
        'código, sin tildes ni mayúsculas', () {
      List<String> buscar(String texto) =>
          filtrarClinicas(lista, texto).map((c) => c.clinica.codigo).toList();

      expect(buscar('nandu'), ['principal']);
      expect(buscar('CUENCA'), ['sur']);
      expect(buscar('clínica  ambato'), ['andina']);
      expect(buscar('medico sur'), ['sur']);
      expect(buscar('guayaquil'), isEmpty);
      expect(buscar('  '), hasLength(3));
    });

    test('por nombre, o por cercanía: primero las que tienen ubicación, de '
        'la más cercana; después las demás por nombre', () {
      expect(ordenarPorNombre(lista).map((c) => c.clinica.nombre), [
        'Centro Médico del Sur',
        'Clínica Andina',
        'Clínica Ñandú',
      ]);

      final cerca = ordenarPorCercania(lista, quito);
      expect(cerca.map((c) => c.clinica.codigo), [
        'principal',
        'sur',
        'andina',
      ]);
      expect(cerca[0].distanciaKm, closeTo(4.2, 0.2));
      expect(cerca[1].distanciaKm, greaterThan(300));
      expect(cerca[2].distanciaKm, isNull);
    });

    test('la distancia se dice como en Ecuador: «a 2,3 km»', () {
      expect(textoDeDistancia(0.04), 'a 50 m');
      expect(textoDeDistancia(0.85), 'a 850 m');
      expect(textoDeDistancia(0.99), 'a 1 km');
      expect(textoDeDistancia(2.34), 'a 2,3 km');
      expect(textoDeDistancia(2.0), 'a 2 km');
      expect(textoDeDistancia(9.97), 'a 10 km');
      expect(textoDeDistancia(18.4), 'a 18 km');
      expect(textoDeDistancia(312.6), 'a 313 km');
    });

    test('el QR: el enlace de registro o el código solo', () {
      expect(codigoDesdeQr('$panel/registro?clinica=sur'), 'sur');
      expect(codigoDesdeQr(' $panel/registro?clinica=Andina&x=1 '), 'Andina');
      expect(codigoDesdeQr('andina'), 'andina');
      expect(codigoDesdeQr('  sur-2 '), 'sur-2');

      expect(codigoDesdeQr('$panel/registro'), isNull);
      expect(codigoDesdeQr('ftp://x.ec/registro?clinica=sur'), isNull);
      expect(codigoDesdeQr('$panel/registro?clinica=<script>'), isNull);
      expect(codigoDesdeQr('WIFI:S:Clinica;T:WPA;P:clave;;'), isNull);
      expect(codigoDesdeQr('hola mundo'), isNull);
      expect(codigoDesdeQr(''), isNull);
    });
  });

  group('El servicio', () {
    test('GET /empresas/directorio, pública y sin X-Empresa; se reutiliza un '
        'minuto', () async {
      var ahora = DateTime(2026, 10, 28, 9);
      final api = DioGrabador({
        'GET ${DirectorioDeClinicasService.ruta}': (_) => {'clinicas': tres},
      });
      final servicio = DirectorioDeClinicasService(api.dio, ahora: () => ahora);

      expect(await servicio.listar(), hasLength(3));
      expect(api.pedidos.single.extra[sinEmpresa], isTrue);

      ahora = ahora.add(const Duration(seconds: 50));
      await servicio.listar();
      expect(api.pedidos, hasLength(1));

      await servicio.listar(fresca: true);
      expect(api.pedidos, hasLength(2));

      ahora = ahora.add(const Duration(minutes: 2));
      await servicio.listar();
      expect(api.pedidos, hasLength(3));
    });

    test('un servidor sin la lista (404) es «no hay lista»; sin red, se '
        'propaga', () async {
      expect(
        await DirectorioDeClinicasService(DioGrabador().dio).listar(),
        isEmpty,
      );

      final caida = DioGrabador({
        'GET ${DirectorioDeClinicasService.ruta}': (_) => throw errorDeRed(),
      });
      await expectLater(
        DirectorioDeClinicasService(caida.dio).listar(),
        throwsA(isA<DioException>()),
      );
    });

    test('«Cerca de mí» sin permiso no cambia nada', () async {
      final ubicacion = UbicacionSimulada();
      final cubit = DirectorioCubit(
        leer: ({bool fresca = false}) async => leerDirectorio(tres),
        ubicacion: ubicacion,
      );
      addTearDown(cubit.close);
      await cubit.cargar();
      final antes = cubit.state.visibles;

      await cubit.alternarCercania();

      expect(ubicacion.pedidas, 1);
      expect(cubit.state.cercaDeMi, isFalse);
      expect(cubit.state.ubicando, isFalse);
      expect(cubit.state.error, isNull);
      expect(cubit.state.visibles, antes);
    });
  });

  group('La pantalla', () {
    Future<void> tocar(WidgetTester tester, Finder objetivo) async {
      await tester.ensureVisible(objetivo);
      await tester.pumpAndSettle();
      await tester.tap(objetivo);
      await tester.pumpAndSettle();
    }

    List<String> codigosEnPantalla(WidgetTester tester) => tester
        .widgetList<InkWell>(find.byType(InkWell))
        .map((w) => w.key)
        .whereType<ValueKey<String>>()
        .map((k) => k.value)
        .where((k) => k.startsWith('directorio-'))
        .map((k) => k.substring('directorio-'.length))
        .toList();

    Future<({ClinicaCubit clinicas, DioGrabador api, List<int> elegidas})>
    montar(
      WidgetTester tester, {
      List<Map<String, Object?>>? directorio,
      Object? Function(RequestOptions)? responderDirectorio,
      bool conIniciales = true,
      UbicacionSimulada? ubicacion,
      EscanerDeQr? escanear,
      bool asentar = true,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      final prueba = clinicaCubitDePrueba(
        directorio: directorio ?? tres,
        responderDirectorio: responderDirectorio,
      );
      addTearDown(prueba.cubit.close);
      final elegidas = <int>[];
      final iniciales = conIniciales
          ? leerDirectorio({'clinicas': directorio ?? tres})
          : null;

      await tester.pumpWidget(
        conDatosDeLaClinica(
          BlocProvider<ClinicaCubit>.value(
            value: prueba.cubit,
            child: MaterialApp(
              theme: temaCliniq(),
              home: ElegirClinicaPage(
                clinicas: prueba.cubit,
                iniciales: iniciales,
                ubicacion: ubicacion ?? UbicacionSimulada(quito),
                escanear: escanear ?? (_) async => null,
                alElegir: () => elegidas.add(1),
              ),
            ),
          ),
        ),
      );
      if (asentar) await tester.pumpAndSettle();

      return (clinicas: prueba.cubit, api: prueba.api, elegidas: elegidas);
    }

    testWidgets('tarjetas con logotipo, nombre y ciudad, por nombre; al '
        'tocar una queda guardada y se sigue', (tester) async {
      final m = await montar(tester);

      expect(find.text('Elige tu clínica'), findsOneWidget);
      expect(codigosEnPantalla(tester), ['sur', 'andina', 'principal']);
      expect(find.text('Cuenca'), findsOneWidget);
      expect(find.text('Ambato'), findsOneWidget);
      expect(find.text('3 clínicas · por nombre'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Centro Médico del Sur, Cuenca'),
        findsOneWidget,
      );
      // «Tengo un código», pequeño y al final
      expect(find.byKey(const Key('tengo-un-codigo')), findsOneWidget);

      await tocar(tester, find.byKey(const Key('directorio-sur')));

      expect(m.clinicas.clinica, comoClinica(enDirectorioSur));
      expect(EmpresaDeLasPeticiones.codigo, 'sur');
      expect(m.clinicas.primeraEleccionResuelta, isTrue);
      expect(m.elegidas, [1]);
    });

    testWidgets('el buscador filtra mientras se escribe y dice cuando no '
        'hay nada', (tester) async {
      await montar(tester);

      await tester.enterText(find.byKey(const Key('buscar-clinica')), 'cuen');
      await tester.pump();
      expect(codigosEnPantalla(tester), ['sur']);
      expect(find.text('1 clínica · por nombre'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('buscar-clinica')),
        'Clinica',
      );
      await tester.pump();
      expect(codigosEnPantalla(tester), ['andina', 'principal']);

      await tester.enterText(
        find.byKey(const Key('buscar-clinica')),
        'Guayaquil',
      );
      await tester.pump();
      expect(codigosEnPantalla(tester), isEmpty);
      expect(find.text('No encontramos «Guayaquil»'), findsOneWidget);

      await tocar(tester, find.byTooltip('Borrar la búsqueda'));
      expect(codigosEnPantalla(tester), hasLength(3));
    });

    testWidgets('«Cerca de mí» pide la ubicación al tocarlo, ordena por '
        'distancia y dice «a 4,2 km»; tocarlo otra vez vuelve al orden por '
        'nombre', (tester) async {
      final ubicacion = UbicacionSimulada(quito);
      await montar(tester, ubicacion: ubicacion);
      expect(ubicacion.pedidas, 0, reason: 'no se pide al abrir');

      await tocar(tester, find.byKey(const Key('cerca-de-mi')));

      expect(ubicacion.pedidas, 1);
      expect(codigosEnPantalla(tester), ['principal', 'sur', 'andina']);
      expect(find.text('a 4,2 km'), findsOneWidget);
      expect(find.textContaining('de la más cercana'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Clínica Ñandú, Quito, a 4,2 km'),
        findsOneWidget,
      );

      await tocar(tester, find.byKey(const Key('cerca-de-mi')));
      expect(codigosEnPantalla(tester), ['sur', 'andina', 'principal']);
      expect(find.text('a 4,2 km'), findsNothing);
    });

    testWidgets('«Cerca de mí» con el permiso negado: no pasa nada', (
      tester,
    ) async {
      final ubicacion = UbicacionSimulada();
      await montar(tester, ubicacion: ubicacion);

      await tocar(tester, find.byKey(const Key('cerca-de-mi')));

      expect(ubicacion.pedidas, 1);
      expect(codigosEnPantalla(tester), ['sur', 'andina', 'principal']);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.textContaining('km'), findsNothing);
    });

    testWidgets('el QR con el enlace de registro elige su clínica', (
      tester,
    ) async {
      final m = await montar(
        tester,
        escanear: (_) async => '$panel/registro?clinica=sur',
      );

      await tocar(tester, find.byKey(const Key('escanear-qr')));

      expect(m.clinicas.clinica?.codigo, 'sur');
      expect(m.elegidas, [1]);
      expect(
        m.api.pedidos.map((p) => p.path),
        contains('/empresas/publica/sur'),
      );
    });

    testWidgets('el QR con el código solo, también; uno de otra cosa o de '
        'una clínica que no existe se dice y no cambia nada', (tester) async {
      var leido = 'WIFI:S:Clinica;;';
      final m = await montar(tester, escanear: (_) async => leido);

      await tocar(tester, find.byKey(const Key('escanear-qr')));
      expect(find.textContaining('no es de una clínica de Cliniq'), findsOne);
      expect(m.clinicas.clinica, isNull);

      leido = 'nadie';
      await tocar(tester, find.byKey(const Key('escanear-qr')));
      expect(
        find.textContaining('No encontramos ninguna clínica con el código'),
        findsOne,
      );
      expect(m.clinicas.clinica, isNull);
      expect(m.elegidas, isEmpty);

      leido = 'andina';
      await tocar(tester, find.byKey(const Key('escanear-qr')));
      expect(m.clinicas.clinica?.codigo, 'andina');
      expect(m.elegidas, [1]);
    });

    testWidgets('esqueleto mientras llega la lista', (tester) async {
      final respuesta = Completer<Object?>();
      await montar(
        tester,
        conIniciales: false,
        responderDirectorio: (_) => respuesta.future,
        asentar: false,
      );
      // El esqueleto late: no se puede esperar a que se quede quieto.
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('esqueleto-directorio')), findsOneWidget);
      expect(find.bySemanticsLabel('Cargando las clínicas'), findsOneWidget);
      expect(codigosEnPantalla(tester), isEmpty);

      respuesta.complete({'clinicas': tres});
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('esqueleto-directorio')), findsNothing);
      expect(codigosEnPantalla(tester), hasLength(3));
    });

    testWidgets('sin conexión lo dice y «Reintentar» la vuelve a pedir', (
      tester,
    ) async {
      var conRed = false;
      await montar(
        tester,
        conIniciales: false,
        responderDirectorio: (_) =>
            conRed ? {'clinicas': tres} : throw errorDeRed(),
      );

      expect(find.text('Sin conexión'), findsOneWidget);
      expect(find.textContaining('Revisa tu Internet'), findsOneWidget);
      // El QR y el código siguen a mano
      expect(find.byKey(const Key('escanear-qr')), findsOneWidget);
      expect(find.byKey(const Key('tengo-un-codigo')), findsOneWidget);

      conRed = true;
      await tocar(tester, find.text('Reintentar'));
      expect(find.text('Sin conexión'), findsNothing);
      expect(codigosEnPantalla(tester), hasLength(3));
    });

    testWidgets('«Tengo un código» abre la hoja del código (clínicas '
        'privadas)', (tester) async {
      final m = await montar(tester);

      await tocar(tester, find.byKey(const Key('tengo-un-codigo')));
      expect(find.byType(HojaCodigoDeClinica), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('campo-codigo-clinica')),
        'andina',
      );
      await tocar(tester, find.byKey(const Key('boton-buscar-clinica')));
      await tocar(tester, find.byKey(const Key('boton-usar-clinica')));

      expect(m.clinicas.clinica?.codigo, 'andina');
      expect(m.elegidas, [1]);
    });
  });

  group('La primera vez que se abre', () {
    Future<({ClinicaCubit clinicas, AlmacenClavesEnMemoria llavero})> abrir(
      WidgetTester tester, {
      required List<Map<String, Object?>>? directorio,
      Object? Function(RequestOptions)? responderDirectorio,
      bool yaResuelta = false,
      Future<void> Function(ClinicaCubit clinicas)? mientras,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      final prueba = clinicaCubitDePrueba(
        directorio: directorio,
        responderDirectorio: responderDirectorio,
      );
      addTearDown(prueba.cubit.close);
      if (yaResuelta) {
        await AlmacenDeClinica(prueba.llavero).marcarEleccionHecha();
      }

      await tester.pumpWidget(
        conDatosDeLaClinica(
          BlocProvider<ClinicaCubit>.value(
            value: prueba.cubit,
            child: MaterialApp(
              theme: temaCliniq(),
              home: PrimeraEleccionDeClinica(
                ubicacion: UbicacionSimulada(quito),
                child: const Scaffold(body: Text('Acceso')),
              ),
            ),
          ),
        ),
      );
      await mientras?.call(prueba.cubit);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();

      return (clinicas: prueba.cubit, llavero: prueba.llavero);
    }

    Future<bool> resuelta(AlmacenClavesEnMemoria llavero) =>
        AlmacenDeClinica(llavero).eleccionHecha();

    testWidgets('con varias clínicas sale «Elige tu clínica»; al elegir, al '
        'acceso con esa clínica, y no vuelve a salir', (tester) async {
      final a = await abrir(tester, directorio: tres);

      expect(find.byType(ElegirClinicaPage), findsOneWidget);
      expect(find.byKey(const Key('volver-elegir-clinica')), findsNothing);
      expect(find.text('Acceso'), findsNothing);

      await tester.tap(find.byKey(const Key('directorio-andina')));
      await tester.pumpAndSettle();

      expect(find.text('Acceso'), findsOneWidget);
      expect(find.byType(ElegirClinicaPage), findsNothing);
      expect(a.clinicas.clinica?.codigo, 'andina');
      expect(await resuelta(a.llavero), isTrue);
    });

    testWidgets('con una sola no sale nunca: se usa esa', (tester) async {
      final a = await abrir(tester, directorio: [enDirectorioSur]);

      expect(find.byType(ElegirClinicaPage), findsNothing);
      expect(find.text('Acceso'), findsOneWidget);
      expect(a.clinicas.clinica, comoClinica(enDirectorioSur));
      expect(EmpresaDeLasPeticiones.codigo, 'sur');
      expect(await resuelta(a.llavero), isTrue);
    });

    testWidgets('sin ninguna (o un servidor sin lista), la predeterminada de '
        'siempre', (tester) async {
      final a = await abrir(tester, directorio: const []);

      expect(find.byType(ElegirClinicaPage), findsNothing);
      expect(find.text('Acceso'), findsOneWidget);
      expect(a.clinicas.clinica, isNull);
      expect(await resuelta(a.llavero), isTrue);
    });

    testWidgets('sin conexión, al acceso sin dar nada por resuelto (la '
        'próxima vez se vuelve a intentar)', (tester) async {
      final a = await abrir(
        tester,
        directorio: null,
        responderDirectorio: (_) => throw errorDeRed(),
      );

      expect(find.text('Acceso'), findsOneWidget);
      expect(a.clinicas.clinica, isNull);
      expect(await resuelta(a.llavero), isFalse);
    });

    testWidgets('ya resuelta en este teléfono: directo al acceso, sin pedir '
        'la lista', (tester) async {
      final a = await abrir(tester, directorio: tres, yaResuelta: true);

      expect(find.byType(ElegirClinicaPage), findsNothing);
      expect(find.text('Acceso'), findsOneWidget);
      expect(a.clinicas.clinica, isNull);
    });

    testWidgets('si llega un enlace o el QR de registro, la pantalla no sale', (
      tester,
    ) async {
      final respuesta = Completer<Object?>();
      final a = await abrir(
        tester,
        directorio: null,
        responderDirectorio: (_) => respuesta.future,
        // El enlace elige su clínica mientras se pregunta por la lista
        mientras: (clinicas) async {
          await tester.pump();
          await clinicas.elegir(comoClinica(enDirectorioSur));
          respuesta.complete({'clinicas': tres});
        },
      );

      expect(find.byType(ElegirClinicaPage), findsNothing);
      expect(find.text('Acceso'), findsOneWidget);
      expect(a.clinicas.clinica?.codigo, 'sur');
      expect(await resuelta(a.llavero), isTrue);
    });
  });

  group('En el acceso y en el registro', () {
    late AuthServiceFalso servicio;
    late AlmacenClavesEnMemoria llavero;

    setUp(() {
      servicio = AuthServiceFalso();
      llavero = AlmacenClavesEnMemoria();
    });

    Future<void> tocar(WidgetTester tester, Finder objetivo) async {
      await tester.ensureVisible(objetivo);
      await tester.pumpAndSettle();
      await tester.tap(objetivo);
      await tester.pumpAndSettle();
    }

    Future<ClinicaCubit> montarAcceso(
      WidgetTester tester,
      List<Map<String, Object?>> directorio,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      final bloc = AuthBloc(
        servicio: servicio,
        almacen: AlmacenDeSesion(llavero),
        credenciales: CredencialesService(llavero),
        fijarToken: (_) {},
        restaurarAlCrear: false,
      );
      addTearDown(bloc.close);

      final clinicas = clinicaCubitDePrueba(
        inicial: clinicaAndina,
        directorio: directorio,
      ).cubit;
      addTearDown(clinicas.close);

      await tester.pumpWidget(
        conDatosDeLaClinica(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthBloc>.value(value: bloc),
              BlocProvider<ClinicaCubit>.value(value: clinicas),
            ],
            child: MaterialApp(
              theme: temaCliniq(),
              home: LoginPage(
                credenciales: CredencialesService(llavero),
                biometria: BiometriaFalsa(hay: false),
                servicio: servicio,
                legal: LegalService(
                  DioGrabador({'GET /legal/documentos': (_) => []}).dio,
                  CacheEnMemoria(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));

      return clinicas;
    }

    testWidgets('«Cambiar de clínica» abre «Elige tu clínica», no la hoja '
        'del código; al elegir se vuelve al acceso con la nueva', (
      tester,
    ) async {
      final clinicas = await montarAcceso(tester, tres);

      await tocar(tester, find.text('Cambiar de clínica'));

      expect(find.byType(ElegirClinicaPage), findsOneWidget);
      expect(find.byType(HojaCodigoDeClinica), findsNothing);
      expect(find.byKey(const Key('volver-elegir-clinica')), findsOneWidget);

      await tocar(tester, find.byKey(const Key('directorio-sur')));

      expect(find.byType(ElegirClinicaPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(clinicas.clinica?.codigo, 'sur');
      expect(clinicas.state.cambios, 1);
    });

    testWidgets('«Volver» deja la clínica como estaba', (tester) async {
      final clinicas = await montarAcceso(tester, tres);

      await tocar(tester, find.text('Cambiar de clínica'));
      await tocar(tester, find.byKey(const Key('volver-elegir-clinica')));

      expect(find.byType(LoginPage), findsOneWidget);
      expect(clinicas.clinica, clinicaAndina);
      expect(clinicas.state.cambios, 0);
    });

    testWidgets('con una sola clínica en la lista no se muestra: queda el '
        'código (para una privada)', (tester) async {
      await montarAcceso(tester, [enDirectorioSur]);

      await tocar(tester, find.text('Cambiar de clínica'));

      expect(find.byType(ElegirClinicaPage), findsNothing);
      expect(find.byType(HojaCodigoDeClinica), findsOneWidget);
    });

    testWidgets('en el registro, también; y sus documentos legales se '
        'vuelven a pedir con la nueva', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      sondeoConRed();

      final clinicas = clinicaCubitDePrueba(
        inicial: clinicaAndina,
        directorio: tres,
      ).cubit;
      addTearDown(clinicas.close);
      final legal = DioGrabador({'GET /legal/documentos': (_) => []});

      await tester.pumpWidget(
        conDatosDeLaClinica(
          BlocProvider<ClinicaCubit>.value(
            value: clinicas,
            child: MaterialApp(
              theme: temaCliniq(),
              home: RegistroPage(
                servicio: servicio,
                legal: LegalService(legal.dio, CacheEnMemoria()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(legal.pedidos, hasLength(1));

      await tocar(tester, find.text('Cambiar de clínica'));
      expect(find.byType(ElegirClinicaPage), findsOneWidget);
      await tocar(tester, find.byKey(const Key('directorio-sur')));

      expect(find.byType(RegistroPage), findsOneWidget);
      expect(clinicas.clinica?.codigo, 'sur');
      expect(legal.pedidos, hasLength(2));
    });
  });
}
