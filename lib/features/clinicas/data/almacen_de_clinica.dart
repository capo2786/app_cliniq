// lib/features/clinicas/data/almacen_de_clinica.dart

import 'dart:convert';

import '../../../core/storage/almacen_claves.dart';
import '../dominio/clinica.dart';

/// La última clínica, guardada en el teléfono.
///
/// No se borra al cerrar sesión: quien vuelve a entrar ve ya su clínica, con
/// la opción «Cambiar de clínica». Va en el llavero, como la sesión, aunque
/// no es un secreto: es el almacén de pares que ya existe y tiene su doble
/// en memoria para las pruebas.
class AlmacenDeClinica {
  static const String clave = 'cliniq_clinica_v1';

  /// Ya se pasó por «Elige tu clínica» la primera vez (o no hizo falta: no
  /// había más de una clínica en la lista). No se vuelve a mostrar sola.
  static const String claveEleccion = 'cliniq_eleccion_clinica_v1';

  final AlmacenClaves _almacen;

  const AlmacenDeClinica(this._almacen);

  /// La guardada, o `null` si no hay o no se puede leer.
  Future<Clinica?> leer() async {
    try {
      final texto = await _almacen.leer(clave);
      if (texto == null || texto.isEmpty) return null;

      return Clinica.desdeJson(jsonDecode(texto));
    } catch (_) {
      return null;
    }
  }

  Future<void> guardar(Clinica clinica) async {
    try {
      await _almacen.escribir(clave, jsonEncode(clinica.aJson()));
    } catch (_) {
      // Sin llavero la clínica vale mientras la aplicación esté abierta.
    }
  }

  /// Si ya se resolvió la primera elección de clínica en este teléfono.
  Future<bool> eleccionHecha() async {
    try {
      return await _almacen.leer(claveEleccion) == 'si';
    } catch (_) {
      return false;
    }
  }

  Future<void> marcarEleccionHecha() async {
    try {
      await _almacen.escribir(claveEleccion, 'si');
    } catch (_) {
      // Sin llavero se volverá a ofrecer la próxima vez: no es grave.
    }
  }

  Future<void> borrar() async {
    try {
      await _almacen.borrar(clave);
    } catch (_) {
      // Si el llavero no responde, tampoco se podrá leer.
    }
  }
}
