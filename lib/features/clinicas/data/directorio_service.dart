// lib/features/clinicas/data/directorio_service.dart

import 'package:dio/dio.dart';

import '../../../core/network/api_interceptor.dart';
import '../../../core/network/interceptor_de_empresa.dart';
import '../dominio/directorio.dart';

/// `GET /empresas/directorio`: las clínicas que salen en «Elige tu clínica»
/// (las activas y visibles), con su ciudad y su ubicación.
///
/// Es pública y sin `X-Empresa`: la lista es la misma para todos. Se
/// reutiliza un minuto (la API también la tiene en caché): el acceso la pide
/// para saber si hay más de una, y la pantalla no la vuelve a pedir.
///
/// Un servidor anterior, sin la lista, responde 404: entonces no hay lista
/// (como si no hubiera clínicas visibles) y queda el código de la clínica.
/// Un fallo de red o del servidor se propaga, para decir «sin conexión».
class DirectorioDeClinicasService {
  static const String ruta = '/empresas/directorio';
  static const Duration vigencia = Duration(minutes: 1);

  final Dio _dio;
  final DateTime Function() _ahora;

  List<ClinicaDelDirectorio>? _ultima;
  DateTime? _hasta;

  DirectorioDeClinicasService(this._dio, {DateTime Function()? ahora})
    : _ahora = ahora ?? DateTime.now;

  /// La lista, en el orden de la API (alfabético).
  Future<List<ClinicaDelDirectorio>> listar({bool fresca = false}) async {
    final ultima = _ultima;
    final hasta = _hasta;
    if (!fresca &&
        ultima != null &&
        hasta != null &&
        _ahora().isBefore(hasta)) {
      return ultima;
    }

    try {
      final respuesta = await _dio.get<dynamic>(
        ruta,
        options: Options(extra: const {rutaPublica: true, sinEmpresa: true}),
      );
      return _guardar(leerDirectorio(respuesta.data));
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return _guardar(const []);
      rethrow;
    }
  }

  List<ClinicaDelDirectorio> _guardar(List<ClinicaDelDirectorio> lista) {
    _ultima = lista;
    _hasta = _ahora().add(vigencia);
    return lista;
  }

  /// Para que la próxima vez se pregunte de nuevo.
  void olvidar() {
    _ultima = null;
    _hasta = null;
  }
}
