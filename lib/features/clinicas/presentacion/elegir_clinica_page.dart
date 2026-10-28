// lib/features/clinicas/presentacion/elegir_clinica_page.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/errores.dart';
import '../../../core/presentacion/avisos.dart';
import '../../../core/presentacion/widgets/campos.dart';
import '../../../core/presentacion/widgets/entrada_animada.dart';
import '../../../core/presentacion/widgets/estados.dart';
import '../../../core/servicios.dart';
import '../../../core/tema/tokens.dart';
import '../data/ubicacion_del_telefono.dart';
import '../dominio/clinica.dart';
import '../dominio/directorio.dart';
import '../providers/clinica_cubit.dart';
import '../providers/directorio_cubit.dart';
import 'escaner_qr_de_clinica.dart';
import 'hoja_codigo_de_clinica.dart';
import 'logo_de_clinica_publica.dart';

/// Lee un QR con la cámara y devuelve su texto (o `null`).
typedef EscanerDeQr = Future<String?> Function(BuildContext context);

/// Abre la hoja del código y dice si la clínica cambió.
typedef HojaDeCodigo = Future<bool> Function(
  BuildContext context,
  ClinicaCubit clinicas,
);

/// «Elige tu clínica»: la lista de las clínicas visibles, con su logotipo,
/// su nombre y su ciudad, para tocar la propia sin escribir códigos.
///
/// Arriba, el buscador (filtra mientras se escribe), «Cerca de mí» (pide la
/// ubicación al tocarlo y ordena por distancia) y «Escanear QR». Al final,
/// en pequeño, «Tengo un código» para las clínicas privadas.
///
/// Sale la primera vez que se abre la aplicación y al tocar «Cambiar de
/// clínica» en el acceso o en el registro, siempre que haya más de una
/// clínica en la lista (ver `abrirEleccionDeClinica`). Al elegir, la
/// clínica queda guardada y su marca entra sola (`ClinicaCubit`).
class ElegirClinicaPage extends StatefulWidget {
  final ClinicaCubit clinicas;

  /// La lista ya pedida (para saber si mostrar la pantalla): así no se ve
  /// el esqueleto. Sin ella, se pide al abrir.
  final List<ClinicaDelDirectorio>? iniciales;

  /// Al elegir. Sin él, la pantalla se cierra con `true` si la clínica
  /// cambió (la abrió «Cambiar de clínica»).
  final VoidCallback? alElegir;

  final UbicacionDelTelefono? ubicacion;
  final EscanerDeQr escanear;
  final HojaDeCodigo hojaDeCodigo;

  const ElegirClinicaPage({
    super.key,
    required this.clinicas,
    this.iniciales,
    this.alElegir,
    this.ubicacion,
    this.escanear = escanearQrDeClinica,
    this.hojaDeCodigo = cambiarDeClinica,
  });

  @override
  State<ElegirClinicaPage> createState() => _ElegirClinicaPageState();
}

class _ElegirClinicaPageState extends State<ElegirClinicaPage> {
  late final DirectorioCubit _directorio = DirectorioCubit(
    leer: widget.clinicas.directorio,
    ubicacion: widget.ubicacion ?? Servicios.ubicacion,
    iniciales: widget.iniciales,
  );
  final TextEditingController _busqueda = TextEditingController();

  /// La que se está guardando (su tarjeta enseña la rueda).
  String? _eligiendo;
  bool _escaneando = false;

  @override
  void initState() {
    super.initState();
    if (widget.iniciales == null) unawaited(_directorio.cargar());
  }

  @override
  void dispose() {
    _busqueda.dispose();
    unawaited(_directorio.close());
    super.dispose();
  }

  bool get _ocupado => _eligiendo != null || _escaneando;

  Future<void> _elegir(Clinica clinica) async {
    if (_ocupado) return;
    setState(() => _eligiendo = clinica.codigo);

    final antes = widget.clinicas.clinica;
    await widget.clinicas.elegir(clinica);
    await widget.clinicas.resolverPrimeraEleccion();
    if (!mounted) return;

    _terminar(cambio: !clinica.esLaMismaQue(antes));
  }

  void _terminar({required bool cambio}) {
    final alElegir = widget.alElegir;
    if (alElegir != null) {
      alElegir();
      // Quien la mostró suele quitarla; si no, la lista vuelve a estar a mano.
      if (mounted) setState(() => _eligiendo = null);
      return;
    }
    Navigator.of(context).pop(cambio);
  }

  Future<void> _escanear() async {
    if (_ocupado) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _escaneando = true);

    try {
      final texto = await widget.escanear(context);
      if (!mounted || texto == null) return;

      final codigo = codigoDesdeQr(texto);
      if (codigo == null) {
        mostrarAviso(
          context,
          'Ese QR no es de una clínica de Cliniq. Prueba con el del cartel '
          'de recepción.',
          error: true,
        );
        return;
      }

      final resultado = await widget.clinicas.buscar(codigo);
      if (!mounted) return;

      if (resultado is! CodigoEncontrado) {
        mostrarAviso(
          context,
          mensajeDeBusqueda(resultado, codigo) ?? '',
          error: true,
        );
        return;
      }

      setState(() => _escaneando = false);
      await _elegir(resultado.clinica);
    } finally {
      if (mounted && _escaneando) setState(() => _escaneando = false);
    }
  }

  Future<void> _tengoUnCodigo() async {
    if (_ocupado) return;
    final cambio = await widget.hojaDeCodigo(context, widget.clinicas);
    if (!mounted || !cambio) return;

    await widget.clinicas.resolverPrimeraEleccion();
    if (mounted) _terminar(cambio: true);
  }

  @override
  Widget build(BuildContext context) {
    final puedeVolver = widget.alElegir == null && Navigator.canPop(context);

    return Scaffold(
      key: const Key('elegir-clinica'),
      backgroundColor: AppColors.fondoProfundo,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.fondoProfundo,
              AppColors.fondoDegradadoMedio,
              AppColors.fondo,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: BlocBuilder<DirectorioCubit, DirectorioState>(
              bloc: _directorio,
              builder: (context, estado) => _contenido(estado, puedeVolver),
            ),
          ),
        ),
      ),
    );
  }

  Widget _contenido(DirectorioState estado, bool puedeVolver) {
    final visibles = estado.visibles;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverToBoxAdapter(
                child: EntradaAnimada(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 48,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: puedeVolver
                              ? IconButton(
                                  key: const Key('volver-elegir-clinica'),
                                  tooltip: 'Volver',
                                  onPressed: () =>
                                      Navigator.of(context).pop(false),
                                  icon: const Icon(Icons.arrow_back_rounded),
                                  color: AppColors.texto,
                                )
                              : null,
                        ),
                      ),
                      const _Encabezado(),
                      const SizedBox(height: 20),
                      CampoCliniq(
                        key: const Key('buscar-clinica'),
                        controller: _busqueda,
                        pista: 'Busca por nombre o ciudad',
                        icono: Icons.search_rounded,
                        accion: TextInputAction.search,
                        habilitado: estado.carga != CargaDelDirectorio.error,
                        onChanged: _directorio.buscar,
                        sufijo: estado.busqueda.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Borrar la búsqueda',
                                onPressed: () {
                                  _busqueda.clear();
                                  _directorio.buscar('');
                                },
                                icon: const Icon(Icons.close_rounded),
                                color: AppColors.textoSecundario,
                              ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _BotonDeAtajo(
                              key: const Key('cerca-de-mi'),
                              icono: estado.cercaDeMi
                                  ? Icons.check_rounded
                                  : Icons.near_me_outlined,
                              texto: estado.ubicando
                                  ? 'Ubicando…'
                                  : 'Cerca de mí',
                              activo: estado.cercaDeMi,
                              cargando: estado.ubicando,
                              alternable: true,
                              onPressed:
                                  estado.carga == CargaDelDirectorio.lista &&
                                      !_ocupado
                                  ? _directorio.alternarCercania
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _BotonDeAtajo(
                              key: const Key('escanear-qr'),
                              icono: Icons.qr_code_scanner_rounded,
                              texto: 'Escanear QR',
                              etiqueta: 'Escanear el QR de la clínica',
                              cargando: _escaneando,
                              onPressed: _ocupado ? null : _escanear,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (estado.carga == CargaDelDirectorio.lista &&
                          estado.todas.isNotEmpty)
                        _Resumen(cantidad: visibles.length, estado: estado),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              sliver: switch (estado.carga) {
                CargaDelDirectorio.cargando => const _Esqueleto(),
                CargaDelDirectorio.error => SliverToBoxAdapter(
                  child: _SinLista(
                    estado: estado,
                    alReintentar: () => _directorio.cargar(fresca: true),
                  ),
                ),
                CargaDelDirectorio.lista when visibles.isEmpty =>
                  SliverToBoxAdapter(
                    child: _SinResultados(busqueda: estado.busqueda),
                  ),
                CargaDelDirectorio.lista => SliverList.separated(
                  itemCount: visibles.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final c = visibles[i];
                    return _TarjetaDeClinica(
                      entrada: c,
                      eligiendo: _eligiendo == c.clinica.codigo,
                      onTap: _ocupado ? null : () => _elegir(c.clinica),
                    );
                  },
                ),
              },
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: TextButton(
                    key: const Key('tengo-un-codigo'),
                    onPressed: _ocupado ? null : _tengoUnCodigo,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textoSecundario,
                      minimumSize: const Size(48, 44),
                    ),
                    child: const Text.rich(
                      TextSpan(
                        text: '¿Tu clínica no aparece? ',
                        children: [
                          TextSpan(
                            text: 'Tengo un código',
                            style: TextStyle(
                              color: AppColors.textoSuave,
                              fontWeight: FontWeight.w800,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.textoTenue,
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Encabezado extends StatelessWidget {
  const _Encabezado();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.primarioClaro.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: AppColors.primarioClaro.withValues(alpha: 0.3),
            ),
          ),
          child: Icon(
            Icons.local_hospital_rounded,
            color: AppColors.primarioClaro,
            size: 28,
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: const Text(
            'Elige tu clínica',
            style: TextStyle(
              color: AppColors.texto,
              fontSize: 27,
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Toca la clínica donde te atiendes. La recordaremos para la '
          'próxima vez y podrás cambiarla cuando quieras.',
          style: TextStyle(
            color: AppColors.textoSecundario,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

/// «Cerca de mí» y «Escanear QR»: dos atajos con el mismo aspecto.
class _BotonDeAtajo extends StatelessWidget {
  final IconData icono;
  final String texto;
  final String? etiqueta;
  final bool activo;
  final bool cargando;

  /// Un interruptor (se anuncia encendido o apagado), no una acción.
  final bool alternable;
  final VoidCallback? onPressed;

  const _BotonDeAtajo({
    super.key,
    required this.icono,
    required this.texto,
    required this.onPressed,
    this.etiqueta,
    this.activo = false,
    this.cargando = false,
    this.alternable = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = activo ? AppColors.textoSobreAccion : AppColors.textoSuave;

    return Semantics(
      button: true,
      toggled: alternable ? activo : null,
      label: etiqueta ?? texto,
      excludeSemantics: true,
      child: Material(
        color: activo ? AppColors.acento : AppColors.tarjetaPlana,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(
            color: activo ? AppColors.acentoClaro : AppColors.bordeCampo,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(15),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (cargando)
                    SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppColors.acentoClaro,
                      ),
                    )
                  else
                    Icon(
                      icono,
                      size: 19,
                      color: activo
                          ? AppColors.textoSobreAccion
                          : AppColors.primarioClaro,
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      texto,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: onPressed == null && !cargando
                            ? AppColors.textoTenue
                            : color,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «4 clínicas · de la más cercana»: cuántas se ven y en qué orden. Se
/// anuncia al cambiar (lectores de pantalla).
class _Resumen extends StatelessWidget {
  final int cantidad;
  final DirectorioState estado;

  const _Resumen({required this.cantidad, required this.estado});

  @override
  Widget build(BuildContext context) {
    final cuantas = cantidad == 1 ? '1 clínica' : '$cantidad clínicas';
    final orden = estado.cercaDeMi
        ? 'de la más cercana a la más lejana'
        : 'por nombre';

    return Semantics(
      liveRegion: true,
      child: Text(
        '$cuantas · $orden',
        key: const Key('resumen-directorio'),
        style: const TextStyle(
          color: AppColors.textoTenue,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _TarjetaDeClinica extends StatelessWidget {
  final ClinicaDelDirectorio entrada;
  final bool eligiendo;
  final VoidCallback? onTap;

  const _TarjetaDeClinica({
    required this.entrada,
    required this.eligiendo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final clinica = entrada.clinica;
    final distancia = entrada.distanciaKm == null
        ? null
        : textoDeDistancia(entrada.distanciaKm!);
    final etiqueta = [clinica.nombre, ?entrada.ciudad, ?distancia].join(', ');

    return Semantics(
      button: true,
      label: etiqueta,
      hint: 'Elegir esta clínica',
      excludeSemantics: true,
      child: Material(
        color: AppColors.tarjetaPlana,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadio.deTarjeta,
          side: BorderSide(
            color: eligiendo ? AppColors.acentoClaro : AppColors.bordeCampo,
          ),
        ),
        child: InkWell(
          key: Key('directorio-${clinica.codigo}'),
          borderRadius: AppRadio.deTarjeta,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppEspaciado.m),
            child: Row(
              children: [
                LogoDeClinicaPublica(clinica: clinica, tamano: 52),
                const SizedBox(width: AppEspaciado.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        clinica.nombre,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.texto,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      if (entrada.ciudad case final ciudad?) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.place_outlined,
                              size: 14,
                              color: AppColors.textoSecundario,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                ciudad,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textoSecundario,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (distancia != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarioClaro.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      distancia,
                      style: TextStyle(
                        color: AppColors.primarioClaro,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                if (eligiendo)
                  SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: AppColors.acentoClaro,
                    ),
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primarioClaro,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Mientras llega la lista: tarjetas grises con la forma de las de verdad,
/// que laten despacio (quietas si el teléfono pide menos animaciones).
class _Esqueleto extends StatefulWidget {
  const _Esqueleto();

  @override
  State<_Esqueleto> createState() => _EsqueletoState();
}

class _EsqueletoState extends State<_Esqueleto>
    with SingleTickerProviderStateMixin {
  late final AnimationController _latido = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    lowerBound: 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _latido.value = 0.7;
    } else if (!_latido.isAnimating) {
      unawaited(_latido.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _latido.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Semantics(
        key: const Key('esqueleto-directorio'),
        label: 'Cargando las clínicas',
        liveRegion: true,
        child: ExcludeSemantics(
          child: FadeTransition(
            opacity: _latido,
            child: Column(
              children: [
                for (var i = 0; i < 5; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _TarjetaVacia(ancho: 0.72 - i * 0.08),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TarjetaVacia extends StatelessWidget {
  final double ancho;

  const _TarjetaVacia({required this.ancho});

  @override
  Widget build(BuildContext context) {
    Widget barra(double factor, double alto) => FractionallySizedBox(
      widthFactor: factor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: alto,
        decoration: BoxDecoration(
          color: AppColors.bordeCampo,
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(AppEspaciado.m),
      decoration: BoxDecoration(
        color: AppColors.tarjetaPlana,
        borderRadius: AppRadio.deTarjeta,
        border: Border.all(color: AppColors.bordeCampo),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.bordeCampo,
              borderRadius: BorderRadius.circular(52 * 0.28),
            ),
          ),
          const SizedBox(width: AppEspaciado.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                barra(ancho, 14),
                const SizedBox(height: 9),
                barra(0.38, 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SinResultados extends StatelessWidget {
  final String busqueda;

  const _SinResultados({required this.busqueda});

  @override
  Widget build(BuildContext context) {
    final texto = busqueda.trim();

    return Semantics(
      liveRegion: true,
      child: EstadoVacio(
        key: const Key('directorio-vacio'),
        icono: texto.isEmpty
            ? Icons.local_hospital_outlined
            : Icons.search_off_rounded,
        titulo: texto.isEmpty
            ? 'Todavía no hay clínicas en la lista'
            : 'No encontramos «$texto»',
        descripcion: texto.isEmpty
            ? 'Escanea el QR de tu clínica o usa el código que te dio.'
            : 'Revisa cómo se escribe o busca por ciudad. Si tu clínica no '
                  'está en la lista, escanea su QR o usa «Tengo un código».',
      ),
    );
  }
}

class _SinLista extends StatelessWidget {
  final DirectorioState estado;
  final VoidCallback alReintentar;

  const _SinLista({required this.estado, required this.alReintentar});

  @override
  Widget build(BuildContext context) {
    final sinConexion = estado.sinConexion;

    return Semantics(
      liveRegion: true,
      child: EstadoVacio(
        key: const Key('directorio-sin-conexion'),
        icono: sinConexion ? Icons.wifi_off_rounded : Icons.cloud_off_rounded,
        color: AppColors.alerta,
        titulo: sinConexion
            ? 'Sin conexión'
            : 'No pudimos traer la lista de clínicas',
        descripcion: sinConexion
            ? 'Revisa tu Internet e intenta de nuevo. Si tienes el QR o el '
                  'código de tu clínica, también puedes usarlos.'
            : mensajeDeError(
                estado.error!,
                generico: 'Intenta de nuevo en un momento.',
              ),
        accion: 'Reintentar',
        alPulsar: alReintentar,
      ),
    );
  }
}
