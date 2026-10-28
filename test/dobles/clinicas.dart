// test/dobles/clinicas.dart

/// Clínicas de prueba y lo que hace falta para montar su cubit sin red.
library;

import 'package:app_cliniq/core/storage/almacen_claves.dart';
import 'package:app_cliniq/features/clinicas/data/almacen_de_clinica.dart';
import 'package:app_cliniq/features/clinicas/data/directorio_service.dart';
import 'package:app_cliniq/features/clinicas/data/empresas_service.dart';
import 'package:app_cliniq/features/clinicas/data/ubicacion_del_telefono.dart';
import 'package:app_cliniq/features/clinicas/dominio/clinica.dart';
import 'package:app_cliniq/features/clinicas/dominio/directorio.dart';
import 'package:app_cliniq/features/clinicas/providers/clinica_cubit.dart';
import 'package:dio/dio.dart';

import 'dio_grabador.dart';

const Clinica clinicaAndina = Clinica(
  codigo: 'andina',
  nombre: 'Clínica Andina',
  colorPrimario: '#1E5AA8',
);

const Clinica clinicaDelSur = Clinica(
  codigo: 'sur',
  nombre: 'Centro Médico del Sur',
  logoUrl: 'https://api.ejemplo.ec/api/configuracion/logo?e=sur',
  colorPrimario: '#2E7D32',
  colorAcento: '#F9A825',
);

/// El 409 del acceso cuando el correo está en varias clínicas.
DioException errorEmpresaAmbigua(List<Clinica> clinicas) {
  final opciones = RequestOptions(path: '/auth/login');

  return DioException(
    requestOptions: opciones,
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(
      requestOptions: opciones,
      statusCode: 409,
      data: {
        'status': 409,
        'codigo': 'EMPRESA_AMBIGUA',
        'message': 'Tu correo está en varias clínicas.',
        'empresas': [for (final c in clinicas) c.aJson()],
      },
    ),
  );
}

/// El cuerpo del 403 de una clínica suspendida, como lo manda el gateway
/// (en `/empresas/publica/:codigo` y en lo que lleva su `X-Empresa`).
const Map<String, Object> cuerpoClinicaNoDisponible = {
  'status': 403,
  'message': 'Esta clínica no está disponible',
  'codigo': 'EMPRESA_NO_DISPONIBLE',
};

/// El 403 de una clínica suspendida, para lanzarlo desde un [DioGrabador].
DioException errorClinicaNoDisponible([String ruta = '/prueba']) {
  final opciones = RequestOptions(path: ruta);

  return DioException(
    requestOptions: opciones,
    type: DioExceptionType.badResponse,
    response: Response<dynamic>(
      requestOptions: opciones,
      statusCode: 403,
      data: cuerpoClinicaNoDisponible,
    ),
  );
}

/// `GET /empresas/publica/:codigo` que conoce estas clínicas; las de
/// [suspendidas] responden 403.
DioGrabador empresasConocidas(
  List<Clinica> clinicas, {
  List<String> suspendidas = const [],
}) => DioGrabador({
  for (final c in clinicas)
    'GET ${EmpresasService.ruta}/${c.codigo}': (_) => c.aJson(),
  for (final codigo in suspendidas)
    'GET ${EmpresasService.ruta}/$codigo': (_) =>
        throw errorClinicaNoDisponible(),
});

/// Clínicas de «Elige tu clínica»: Quito, Cuenca (Centro Médico del Sur) y
/// una sin ubicación en Ambato.
const Map<String, Object?> enDirectorioAndina = {
  'codigo': 'andina',
  'nombre': 'Clínica Andina',
  'colorPrimario': '#1E5AA8',
  'ciudad': 'Ambato',
};

const Map<String, Object?> enDirectorioSur = {
  'codigo': 'sur',
  'nombre': 'Centro Médico del Sur',
  'logoUrl': 'https://api.ejemplo.ec/api/configuracion/logo?e=sur',
  'colorPrimario': '#2E7D32',
  'ciudad': 'Cuenca',
  'latitud': -2.9005,
  'longitud': -79.0045,
};

const Map<String, Object?> enDirectorioNandu = {
  'codigo': 'principal',
  'nombre': 'Clínica Ñandú',
  'colorPrimario': '#5A6E73',
  'ciudad': 'Quito',
  'latitud': -0.2,
  'longitud': -78.5,
};

/// La clínica de la entrada del directorio, para comparar con la elegida.
Clinica comoClinica(Map<String, Object?> entrada) =>
    Clinica.desdeJson(entrada)!;

/// Una ubicación simulada para «Cerca de mí»: [desde], o `null` (permiso
/// negado). Cuenta cuántas veces se pidió.
class UbicacionSimulada extends UbicacionDelTelefono {
  final Coordenadas? desde;
  int pedidas = 0;

  UbicacionSimulada([this.desde]);

  @override
  Future<Coordenadas?> pedir() async {
    pedidas++;
    return desde;
  }
}

/// Un [ClinicaCubit] con el llavero en memoria y las clínicas dadas. Con
/// [directorio] (las entradas de `GET /empresas/directorio`), también la
/// lista de «Elige tu clínica»; sin él, no hay lista (como un servidor
/// anterior) y «Cambiar de clínica» abre la hoja del código.
({ClinicaCubit cubit, AlmacenClavesEnMemoria llavero, DioGrabador api})
clinicaCubitDePrueba({
  Clinica? inicial,
  List<Clinica> conocidas = const [clinicaAndina, clinicaDelSur],
  List<String> suspendidas = const ['cerrada'],
  Future<void> Function()? olvidarDatos,
  List<Map<String, Object?>>? directorio,
  Object? Function(RequestOptions pedido)? responderDirectorio,
}) {
  final llavero = AlmacenClavesEnMemoria();
  final api = empresasConocidas(conocidas, suspendidas: suspendidas);
  final conDirectorio = directorio != null || responderDirectorio != null;
  if (conDirectorio) {
    api.rutas['GET ${DirectorioDeClinicasService.ruta}'] =
        responderDirectorio ?? (_) => {'clinicas': directorio};
  }

  return (
    cubit: ClinicaCubit(
      almacen: AlmacenDeClinica(llavero),
      empresas: EmpresasService(api.dio),
      directorio: conDirectorio ? DirectorioDeClinicasService(api.dio) : null,
      olvidarDatosDeLaClinica: olvidarDatos,
      inicial: inicial,
    ),
    llavero: llavero,
    api: api,
  );
}
