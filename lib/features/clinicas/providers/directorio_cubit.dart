// lib/features/clinicas/providers/directorio_cubit.dart

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/errores.dart';
import '../data/ubicacion_del_telefono.dart';
import '../dominio/directorio.dart';

/// En qué va la lista de «Elige tu clínica».
enum CargaDelDirectorio { cargando, lista, error }

class DirectorioState extends Equatable {
  final CargaDelDirectorio carga;

  /// Todas, como llegan (orden alfabético).
  final List<ClinicaDelDirectorio> todas;

  /// Lo escrito en el buscador.
  final String busqueda;

  /// Con «Cerca de mí» encendido, dónde está el teléfono.
  final Coordenadas? desde;

  /// Esperando la ubicación del teléfono.
  final bool ubicando;

  /// Por qué no se pudo traer la lista.
  final Object? error;

  const DirectorioState({
    this.carga = CargaDelDirectorio.cargando,
    this.todas = const [],
    this.busqueda = '',
    this.desde,
    this.ubicando = false,
    this.error,
  });

  bool get cercaDeMi => desde != null;

  /// Sin conexión (y no un error del servidor): se dice así.
  bool get sinConexion => error != null && esFaltaDeRed(error!);

  /// Las que se ven: las que coinciden con la búsqueda, por nombre o, con
  /// «Cerca de mí», de la más cercana a la más lejana.
  List<ClinicaDelDirectorio> get visibles {
    final filtradas = filtrarClinicas(todas, busqueda);
    final desde = this.desde;
    return desde == null
        ? ordenarPorNombre(filtradas)
        : ordenarPorCercania(filtradas, desde);
  }

  DirectorioState copiar({
    CargaDelDirectorio? carga,
    List<ClinicaDelDirectorio>? todas,
    String? busqueda,
    Coordenadas? Function()? desde,
    bool? ubicando,
    Object? Function()? error,
  }) => DirectorioState(
    carga: carga ?? this.carga,
    todas: todas ?? this.todas,
    busqueda: busqueda ?? this.busqueda,
    desde: desde == null ? this.desde : desde(),
    ubicando: ubicando ?? this.ubicando,
    error: error == null ? this.error : error(),
  );

  @override
  List<Object?> get props => [carga, todas, busqueda, desde, ubicando, error];
}

/// La lista de «Elige tu clínica»: cargarla, buscar mientras se escribe y
/// ordenar por cercanía. Elegir no es cosa suya: lo hace `ClinicaCubit`.
class DirectorioCubit extends Cubit<DirectorioState> {
  final Future<List<ClinicaDelDirectorio>> Function({bool fresca}) _leer;
  final UbicacionDelTelefono _ubicacion;

  /// Con [iniciales] (la lista que ya se pidió para saber si mostrar la
  /// pantalla) no se vuelve a pedir ni se ve el esqueleto.
  DirectorioCubit({
    required this._leer,
    required this._ubicacion,
    List<ClinicaDelDirectorio>? iniciales,
  }) : super(
         iniciales == null
             ? const DirectorioState()
             : DirectorioState(
                 carga: CargaDelDirectorio.lista,
                 todas: iniciales,
               ),
       );

  Future<void> cargar({bool fresca = false}) async {
    emit(state.copiar(carga: CargaDelDirectorio.cargando, error: () => null));
    try {
      final todas = await _leer(fresca: fresca);
      if (isClosed) return;
      emit(state.copiar(carga: CargaDelDirectorio.lista, todas: todas));
    } catch (error) {
      if (isClosed) return;
      emit(state.copiar(carga: CargaDelDirectorio.error, error: () => error));
    }
  }

  void buscar(String texto) => emit(state.copiar(busqueda: texto));

  /// Enciende «Cerca de mí»: pide la ubicación (el permiso, la primera vez)
  /// y ordena por distancia. Si no la da, no pasa nada. Encendido, lo apaga.
  Future<void> alternarCercania() async {
    if (state.ubicando) return;
    if (state.cercaDeMi) {
      emit(state.copiar(desde: () => null));
      return;
    }

    emit(state.copiar(ubicando: true));
    final desde = await _ubicacion.pedir();
    if (isClosed) return;
    emit(
      state.copiar(ubicando: false, desde: desde == null ? null : () => desde),
    );
  }
}
