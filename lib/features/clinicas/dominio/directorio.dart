// lib/features/clinicas/dominio/directorio.dart

import 'dart:math' as math;

import 'package:equatable/equatable.dart';

import 'clinica.dart';

/// La lista de clínicas de «Elige tu clínica»: lo que dice de cada una
/// `GET /empresas/directorio` y las reglas para buscar, ordenar por
/// cercanía y leer el QR de una clínica. Todo puro, sin red ni widgets.

/// Un punto en el mapa, en grados decimales.
class Coordenadas extends Equatable {
  final double latitud;
  final double longitud;

  const Coordenadas(this.latitud, this.longitud);

  /// `null` si falta alguna o está fuera del mapa.
  static Coordenadas? deValores(Object? latitud, Object? longitud) {
    final lat = _numero(latitud);
    final lng = _numero(longitud);
    if (lat == null || lng == null) return null;
    if (lat.abs() > 90 || lng.abs() > 180) return null;

    return Coordenadas(lat, lng);
  }

  @override
  List<Object?> get props => [latitud, longitud];
}

/// Una clínica de la lista: la clínica (código, nombre, logotipo, color),
/// dónde queda y, si se ordenó por cercanía, a cuánto está.
class ClinicaDelDirectorio extends Equatable {
  final Clinica clinica;

  /// La ciudad o, si la clínica no la configuró, el comienzo de su dirección.
  final String? ciudad;

  /// Solo si la clínica configuró su ubicación.
  final Coordenadas? ubicacion;

  /// Kilómetros desde quien busca, si se ordenó por cercanía y la clínica
  /// tiene ubicación.
  final double? distanciaKm;

  const ClinicaDelDirectorio({
    required this.clinica,
    this.ciudad,
    this.ubicacion,
    this.distanciaKm,
  });

  /// Lee una entrada de la API, o `null` si no trae código.
  static ClinicaDelDirectorio? desdeJson(Object? json) {
    final clinica = Clinica.desdeJson(json);
    if (clinica == null || json is! Map) return null;

    final ciudad = json['ciudad']?.toString().trim() ?? '';

    return ClinicaDelDirectorio(
      clinica: clinica,
      ciudad: ciudad.isEmpty ? null : ciudad,
      ubicacion: Coordenadas.deValores(json['latitud'], json['longitud']),
    );
  }

  ClinicaDelDirectorio aDistancia(double? km) => ClinicaDelDirectorio(
    clinica: clinica,
    ciudad: ciudad,
    ubicacion: ubicacion,
    distanciaKm: km,
  );

  @override
  List<Object?> get props => [clinica, ciudad, ubicacion, distanciaKm];
}

/// La lista que manda la API: `{clinicas: [...]}` (o la lista sola). Lo que
/// no se entiende se descarta; un código repetido cuenta una vez.
List<ClinicaDelDirectorio> leerDirectorio(Object? json) {
  final lista = json is Map ? json['clinicas'] : json;
  if (lista is! List) return const [];

  final vistos = <String>{};
  return [
    for (final entrada in lista.map(ClinicaDelDirectorio.desdeJson))
      if (entrada != null && vistos.add(entrada.clinica.codigo.toLowerCase()))
        entrada,
  ];
}

const double _radioTierraKm = 6371;

/// Distancia en línea recta, en kilómetros (fórmula del haverseno).
double distanciaKm(Coordenadas a, Coordenadas b) {
  double rad(double g) => g * math.pi / 180;

  final dLat = rad(b.latitud - a.latitud);
  final dLng = rad(b.longitud - a.longitud);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitud)) *
          math.cos(rad(b.latitud)) *
          math.pow(math.sin(dLng / 2), 2);

  return 2 * _radioTierraKm * math.asin(math.min(1, math.sqrt(h)));
}

/// Minúsculas, sin tildes y con un solo espacio: «Clínica  Ñandú» →
/// «clinica nandu».
String normalizarParaBuscar(String texto) {
  const conTilde = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const sinTilde = 'aaaaaeeeeiiiiooooouuuunc';

  final minusculas = texto.toLowerCase();
  final buffer = StringBuffer();
  for (final letra in minusculas.split('')) {
    final i = conTilde.indexOf(letra);
    buffer.write(i < 0 ? letra : sinTilde[i]);
  }

  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Las clínicas en las que aparecen todas las palabras de [texto], en su
/// nombre, su ciudad o su código, sin mirar tildes ni mayúsculas.
List<ClinicaDelDirectorio> filtrarClinicas(
  List<ClinicaDelDirectorio> clinicas,
  String texto,
) {
  final palabras = normalizarParaBuscar(texto)
      .split(' ')
      .where((p) => p.isNotEmpty)
      .toList();
  if (palabras.isEmpty) return clinicas;

  return clinicas.where((c) {
    final donde = normalizarParaBuscar(
      '${c.clinica.nombre} ${c.ciudad ?? ''} ${c.clinica.codigo}',
    );
    return palabras.every(donde.contains);
  }).toList();
}

int _porNombre(ClinicaDelDirectorio a, ClinicaDelDirectorio b) {
  final nombre = normalizarParaBuscar(a.clinica.nombre)
      .compareTo(normalizarParaBuscar(b.clinica.nombre));
  return nombre != 0 ? nombre : a.clinica.codigo.compareTo(b.clinica.codigo);
}

/// En orden alfabético, sin distancias.
List<ClinicaDelDirectorio> ordenarPorNombre(
  List<ClinicaDelDirectorio> clinicas,
) => [for (final c in clinicas) c.aDistancia(null)]..sort(_porNombre);

/// Primero las que tienen ubicación, de la más cercana a [desde] a la más
/// lejana (con su distancia), y después las demás en orden alfabético.
List<ClinicaDelDirectorio> ordenarPorCercania(
  List<ClinicaDelDirectorio> clinicas,
  Coordenadas desde,
) {
  final conUbicacion =
      [
        for (final c in clinicas)
          if (c.ubicacion case final u?) c.aDistancia(distanciaKm(desde, u)),
      ]..sort((a, b) {
        final cerca = a.distanciaKm!.compareTo(b.distanciaKm!);
        return cerca != 0 ? cerca : _porNombre(a, b);
      });
  final sinUbicacion = ordenarPorNombre([
    for (final c in clinicas)
      if (c.ubicacion == null) c,
  ]);

  return [...conUbicacion, ...sinUbicacion];
}

/// «a 850 m», «a 2,3 km», «a 18 km»: con coma decimal, como se escribe en
/// Ecuador, y sin decimales desde los 10 km.
String textoDeDistancia(double km) {
  if (km < 1) {
    final metros = math.max(50, (km * 1000 / 50).round() * 50);
    return metros >= 1000 ? 'a 1 km' : 'a $metros m';
  }
  if (km < 10) {
    final decimas = (km * 10).round();
    final texto = decimas % 10 == 0
        ? '${decimas ~/ 10}'
        : '${decimas ~/ 10},${decimas % 10}';
    return 'a $texto km';
  }
  return 'a ${km.round()} km';
}

/// El código de clínica de lo que lee la cámara en un QR, o `null` si no es
/// de una clínica: el enlace de registro (`…/registro?clinica=CODIGO`, el
/// del cartel de recepción) o el código solo («andina»). La API dice
/// después si existe.
String? codigoDesdeQr(String texto) {
  final limpio = texto.trim();
  if (limpio.isEmpty) return null;

  final enlace = Uri.tryParse(limpio);
  if (enlace != null && enlace.hasScheme) {
    final web = enlace.isScheme('https') || enlace.isScheme('http');
    final codigo = limpiarCodigo(enlace.queryParameters['clinica'] ?? '');
    if (!web || codigo.isEmpty || errorDeCodigo(codigo) != null) return null;
    return codigo;
  }

  // Un código no lleva espacios: «hola mundo» no es uno.
  if (RegExp(r'\s').hasMatch(limpio)) return null;
  return errorDeCodigo(limpio) == null ? limpio : null;
}

double? _numero(Object? valor) {
  if (valor is num) return valor.isFinite ? valor.toDouble() : null;
  if (valor is String) return double.tryParse(valor.trim());
  return null;
}
