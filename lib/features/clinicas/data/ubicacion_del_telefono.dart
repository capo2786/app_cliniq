// lib/features/clinicas/data/ubicacion_del_telefono.dart

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../dominio/directorio.dart';

/// Dónde está el teléfono, para «Cerca de mí».
///
/// Se pregunta solo al tocar el botón. Si la persona niega el permiso, el
/// GPS está apagado o no responde, es `null`: la lista sigue como estaba y
/// no se insiste. La posición no se guarda ni sale del teléfono.
abstract class UbicacionDelTelefono {
  const UbicacionDelTelefono();

  Future<Coordenadas?> pedir();
}

/// La de verdad, con `geolocator`: aproximada (basta para ordenar por
/// distancia), con la última conocida si la actual tarda.
class UbicacionConGeolocator extends UbicacionDelTelefono {
  static const Duration espera = Duration(seconds: 12);

  const UbicacionConGeolocator();

  @override
  Future<Coordenadas?> pedir() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      if (permiso == LocationPermission.denied ||
          permiso == LocationPermission.deniedForever ||
          permiso == LocationPermission.unableToDetermine) {
        return null;
      }

      final posicion =
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              timeLimit: espera,
            ),
          ).catchError((Object _) async {
            final ultima = await Geolocator.getLastKnownPosition();
            if (ultima == null) throw StateError('sin ubicación');
            return ultima;
          });

      return Coordenadas.deValores(posicion.latitude, posicion.longitude);
    } catch (error) {
      debugPrint('Cliniq · sin ubicación para «Cerca de mí»: $error');
      return null;
    }
  }
}
