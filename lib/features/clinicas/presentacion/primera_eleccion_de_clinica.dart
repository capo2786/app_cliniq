// lib/features/clinicas/presentacion/primera_eleccion_de_clinica.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../arranque/presentacion/arranque_page.dart';
import '../data/ubicacion_del_telefono.dart';
import '../dominio/directorio.dart';
import '../providers/clinica_cubit.dart';
import 'elegir_clinica_page.dart';
import 'logo_de_clinica_publica.dart';

/// La primera vez que se abre la aplicación, antes del acceso: «Elige tu
/// clínica», si hay de dónde elegir.
///
/// - Con una clínica guardada (o ya resuelta antes en este teléfono), pasa
///   directo a [child].
/// - Si no, pide la lista: con **más de una** clínica sale la pantalla; con
///   **una sola** se usa esa sin preguntar; con **ninguna**, la
///   predeterminada de la API, como siempre. En los tres casos queda
///   resuelto y no se vuelve a ofrecer solo.
/// - Si llega un enlace o el QR de registro (`?clinica=`), su clínica queda
///   elegida y la pantalla no sale (o se cierra si ya estaba).
/// - Sin conexión pasa al acceso sin resolver nada: la próxima vez se
///   vuelve a intentar, y «Cambiar de clínica» la abre cuando haga falta.
class PrimeraEleccionDeClinica extends StatefulWidget {
  final Widget child;

  /// Para las pruebas: la ubicación simulada de la pantalla.
  final UbicacionDelTelefono? ubicacion;

  const PrimeraEleccionDeClinica({
    super.key,
    required this.child,
    this.ubicacion,
  });

  @override
  State<PrimeraEleccionDeClinica> createState() =>
      _PrimeraEleccionDeClinicaState();
}

enum _Paso { comprobando, eligiendo, listo }

class _PrimeraEleccionDeClinicaState extends State<PrimeraEleccionDeClinica> {
  ClinicaCubit? _clinicas;
  _Paso _paso = _Paso.comprobando;
  List<ClinicaDelDirectorio> _lista = const [];

  @override
  void initState() {
    super.initState();
    final clinicas = _clinicas = clinicaCubitSiHay(context);
    if (clinicas == null || clinicas.primeraEleccionResuelta) {
      _paso = _Paso.listo;
      return;
    }
    unawaited(_comprobar(clinicas));
  }

  Future<void> _comprobar(ClinicaCubit clinicas) async {
    if (!await clinicas.faltaLaPrimeraEleccion()) return _listo();

    final List<ClinicaDelDirectorio> lista;
    try {
      lista = await clinicas.directorio();
    } catch (_) {
      // Sin conexión: al acceso, y se vuelve a intentar la próxima vez.
      return _listo();
    }
    if (!mounted) return;
    // Mientras tanto llegó un enlace con su clínica: manda el enlace.
    if (clinicas.clinica != null) return _resolver(clinicas);

    if (lista.length > 1) {
      setState(() {
        _lista = lista;
        _paso = _Paso.eligiendo;
      });
      return;
    }
    if (lista.length == 1) await clinicas.elegir(lista.single.clinica);
    await _resolver(clinicas);
  }

  Future<void> _resolver(ClinicaCubit clinicas) async {
    await clinicas.resolverPrimeraEleccion();
    _listo();
  }

  void _listo() {
    if (mounted && _paso != _Paso.listo) setState(() => _paso = _Paso.listo);
  }

  @override
  Widget build(BuildContext context) {
    final clinicas = _clinicas;

    final contenido = switch (_paso) {
      _Paso.listo => widget.child,
      _Paso.comprobando => const ArranquePage(),
      _Paso.eligiendo => ElegirClinicaPage(
        key: const Key('primera-eleccion-de-clinica'),
        clinicas: clinicas!,
        iniciales: _lista,
        ubicacion: widget.ubicacion,
        alElegir: _listo,
      ),
    };

    if (clinicas == null || _paso == _Paso.listo) return contenido;

    return BlocListener<ClinicaCubit, ClinicaState>(
      bloc: clinicas,
      listenWhen: (antes, ahora) =>
          ahora.clinica != null && !ahora.clinica!.esLaMismaQue(antes.clinica),
      // Un enlace de registro (o «Tengo un código») eligió la clínica.
      listener: (_, _) => unawaited(_resolver(clinicas)),
      child: contenido,
    );
  }
}
