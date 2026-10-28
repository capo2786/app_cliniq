// lib/features/clinicas/presentacion/cambiar_de_clinica.dart

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/tema/tokens.dart';
import '../dominio/directorio.dart';
import '../providers/clinica_cubit.dart';
import 'elegir_clinica_page.dart';
import 'hoja_codigo_de_clinica.dart';
import 'logo_de_clinica_publica.dart';

/// «Cambiar de clínica» desde el acceso o el registro: abre «Elige tu
/// clínica» si hay más de una clínica en la lista. Con una o ninguna no hay
/// nada que elegir de una lista: se abre directamente la hoja del código
/// (para una clínica privada). Sin conexión se abre la pantalla, que lo
/// dice y deja reintentar, escanear el QR o escribir el código.
///
/// [alTenerLaLista] avisa cuando ya se sabe qué abrir (para quitar la
/// rueda del botón). Devuelve `true` si la clínica de la aplicación cambió.
Future<bool> abrirEleccionDeClinica(
  BuildContext context,
  ClinicaCubit clinicas, {
  HojaDeCodigo hojaDeCodigo = cambiarDeClinica,
  VoidCallback? alTenerLaLista,
}) async {
  List<ClinicaDelDirectorio>? lista;
  try {
    lista = await clinicas.directorio();
  } catch (_) {
    lista = null;
  }
  alTenerLaLista?.call();
  if (!context.mounted) return false;

  if (lista != null && lista.length <= 1) {
    return hojaDeCodigo(context, clinicas);
  }

  final cambio = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => ElegirClinicaPage(
        clinicas: clinicas,
        iniciales: lista,
        hojaDeCodigo: hojaDeCodigo,
      ),
    ),
  );
  return cambio ?? false;
}

/// «Cambiar de clínica», debajo de la marca en el acceso y en el registro.
///
/// La marca de arriba ya es la de la clínica guardada (su configuración
/// pública sale con su `X-Empresa`); esto es para quien es de otra. Abre
/// «Elige tu clínica» (o, si no hay lista, la hoja del código). Sin
/// [ClinicaCubit] (una pantalla suelta en una prueba) no se ve.
class BotonCambiarDeClinica extends StatefulWidget {
  /// Se llama cuando la clínica cambió, por si la pantalla tiene que volver
  /// a pedir algo suyo (el registro, sus documentos legales).
  final VoidCallback? alCambiar;

  final bool habilitado;

  const BotonCambiarDeClinica({
    super.key,
    this.alCambiar,
    this.habilitado = true,
  });

  @override
  State<BotonCambiarDeClinica> createState() => _BotonCambiarDeClinicaState();
}

class _BotonCambiarDeClinicaState extends State<BotonCambiarDeClinica> {
  /// Mientras se pregunta cuántas clínicas hay en la lista.
  bool _abriendo = false;

  Future<void> _abrir(ClinicaCubit cubit) async {
    if (_abriendo) return;
    setState(() => _abriendo = true);

    try {
      final cambio = await abrirEleccionDeClinica(
        context,
        cubit,
        alTenerLaLista: () {
          if (mounted) setState(() => _abriendo = false);
        },
      );
      if (cambio) widget.alCambiar?.call();
    } finally {
      if (mounted) setState(() => _abriendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = clinicaCubitSiHay(context);
    if (cubit == null) return const SizedBox.shrink();

    return BlocBuilder<ClinicaCubit, ClinicaState>(
      bloc: cubit,
      builder: (context, state) {
        final hayClinica = state.clinica != null;

        return TextButton.icon(
          key: const Key('boton-cambiar-clinica'),
          onPressed: widget.habilitado && !_abriendo
              ? () => _abrir(cubit)
              : null,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.acentoSuave,
            minimumSize: const Size(0, 44),
          ),
          icon: _abriendo
              ? SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.acentoSuave,
                  ),
                )
              : const Icon(Icons.swap_horiz_rounded, size: 18),
          label: Text(
            hayClinica ? 'Cambiar de clínica' : 'Elige tu clínica',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        );
      },
    );
  }
}
