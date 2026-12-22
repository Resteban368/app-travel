import 'dart:async';
import 'dart:ui';

import 'package:agente_viajes/core/constants/api_constants.dart';
import 'package:agente_viajes/core/di/injection_container.dart';
import 'package:agente_viajes/core/theme/saas_palette.dart';
import 'package:agente_viajes/core/widgets/platform_network_image.dart';
import 'package:agente_viajes/core/widgets/premium_form_widgets.dart';
import 'package:agente_viajes/core/widgets/saas_snackbar.dart';
import 'package:agente_viajes/features/reservas/domain/entities/aerolinea.dart';
import 'package:agente_viajes/features/reservas/domain/repositories/reserva_repository.dart';
import 'package:flutter/material.dart';
import 'package:agente_viajes/core/widgets/phone_form_field.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../domain/entities/cotizacion.dart';
import '../../domain/entities/respuesta_cotizacion.dart';
import '../../domain/repositories/cotizacion_repository.dart';
import '../../domain/repositories/respuesta_cotizacion_repository.dart';

import '../../../../core/widgets/saas_ui_components.dart';
import '../../../../config/app_router.dart';
import '../../../../core/widgets/dialog_loading_widget.dart';
import '../../../gallery/presentation/widgets/gallery_picker_dialog.dart';

// ── Mutable state helpers ─────────────────────────────────────────────────────

class _EscalaData {
  int? aerolineaId;
  Aerolinea? aerolinea;
  final numeroVueloCtrl = TextEditingController();
  final origenCtrl = TextEditingController();
  final destinoCtrl = TextEditingController();
  final horaSalidaCtrl = TextEditingController();
  final horaLlegadaCtrl = TextEditingController();
  final tiempoConexionCtrl = TextEditingController();

  void dispose() {
    numeroVueloCtrl.dispose();
    origenCtrl.dispose();
    destinoCtrl.dispose();
    horaSalidaCtrl.dispose();
    horaLlegadaCtrl.dispose();
    tiempoConexionCtrl.dispose();
  }
}

class _VueloData {
  int? aerolineaId;
  Aerolinea? aerolinea;
  String tipoVuelo = 'ida'; // 'ida' | 'vuelta'
  final numeroVueloCtrl = TextEditingController();
  final origenCtrl = TextEditingController();
  final destinoCtrl = TextEditingController();
  final horaSalidaCtrl = TextEditingController();
  final horaLlegadaCtrl = TextEditingController();
  final costoCtrl = TextEditingController();
  final numeroPasajerosCtrl = TextEditingController(text: '1');
  final List<_EscalaData> escalas = [];
  DateTime? fecha;

  void dispose() {
    numeroVueloCtrl.dispose();
    origenCtrl.dispose();
    destinoCtrl.dispose();
    horaSalidaCtrl.dispose();
    horaLlegadaCtrl.dispose();
    costoCtrl.dispose();
    numeroPasajerosCtrl.dispose();
    for (final e in escalas) {
      e.dispose();
    }
  }
}

class _HotelData {
  final nombreCtrl = TextEditingController();
  final tipoHabitacionCtrl = TextEditingController();
  final List<String> queIncluye = [];
  DateTime? fechaEntrada;
  final horaEntradaCtrl = TextEditingController();
  DateTime? fechaSalida;
  final horaSalidaCtrl = TextEditingController();
  final precioAdultoCtrl = TextEditingController();
  final precioMenorCtrl = TextEditingController();
  final precioTotalCtrl = TextEditingController();
  final notasCtrl = TextEditingController();
  bool mostrarDetalle = false;
  // Multi-foto
  final List<String> fotos = [];
  final fotoUrlCtrl = TextEditingController();
  int activeFotoIndex = 0;

  void dispose() {
    nombreCtrl.dispose();
    tipoHabitacionCtrl.dispose();
    horaEntradaCtrl.dispose();
    horaSalidaCtrl.dispose();
    precioAdultoCtrl.dispose();
    precioMenorCtrl.dispose();
    precioTotalCtrl.dispose();
    notasCtrl.dispose();
    fotoUrlCtrl.dispose();
  }
}

class _AdicionalData {
  final nombreCtrl = TextEditingController();
  final descripcionCtrl = TextEditingController();
  final precioCtrl = TextEditingController();
  bool esSeleccionable = true;

  void dispose() {
    nombreCtrl.dispose();
    descripcionCtrl.dispose();
    precioCtrl.dispose();
  }
}

class _DiaItinerarioData {
  final tituloCtrl = TextEditingController();
  final List<TextEditingController> descripciones = [TextEditingController()];

  void dispose() {
    tituloCtrl.dispose();
    for (final d in descripciones) {
      d.dispose();
    }
  }
}

// ── Main screen ───────────────────────────────────────────────────────────────

class RespuestaCotizacionFormScreen extends StatefulWidget {
  final Cotizacion? cotizacion;
  final RespuestaCotizacion? respuesta;

  /// Cuando se pasa, pre-llena el form con estos datos para crear una NUEVA
  /// respuesta (duplicado). No edita la existente.
  final RespuestaCotizacion? duplicarDe;
  const RespuestaCotizacionFormScreen({
    super.key,
    this.cotizacion,
    this.respuesta,
    this.duplicarDe,
  });

  @override
  State<RespuestaCotizacionFormScreen> createState() =>
      _RespuestaCotizacionFormScreenState();
}

class _RespuestaCotizacionFormScreenState
    extends State<RespuestaCotizacionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  bool _downloadingPdf = false;

  // Plantillas
  List<RespuestaCotizacion> _plantillas = [];
  RespuestaCotizacion? _selectedPlantilla;

  // Aerolineas
  List<Aerolinea> _aerolineas = [];
  bool _loadingAerolineas = false;

  // Cotizacion vinculada (si se carga asincrónicamente)
  Cotizacion? _loadedCotizacion;
  bool _loadingCotizacion = false;

  // Vistas de la respuesta (cargadas via /cotizacion/:id)
  List<VistaRespuesta> _vistas = [];
  int? _totalVistas;
  DateTime? _primeraVista;
  DateTime? _ultimaVista;
  bool _loadingVistas = false;

  // Cliente
  final _nombreClienteCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  String _countryCode = '+57';

  // Título
  final _tituloCtrl = TextEditingController();

  // Fechas del viaje (se propagan a los vuelos y hoteles)
  DateTime? _fechaIda;
  DateTime? _fechaRegreso;

  // Imágenes
  final _imagenUrlCtrl = TextEditingController();
  final List<String> _imagenes = [];
  int _activeImageIndex = 0;

  // Items incluidos
  final _itemCtrl = TextEditingController();
  final List<String> _itemsIncluidos = [];

  // Items no incluidos
  final _itemNoIncluidoCtrl = TextEditingController();
  final List<String> _itemsNoIncluidos = [];

  // Vuelos
  final List<_VueloData> _vuelos = [];
  // Precio único por todo el itinerario (ida y regreso). Al guardar se
  // almacena en el primer vuelo; los demás quedan sin costo.
  bool _precioTotalVuelos = false;
  final _totalVuelosCtrl = TextEditingController();
  final Set<_VueloData> _selectedVuelos = {};

  // Hoteles
  final List<_HotelData> _hoteles = [];
  final Set<_HotelData> _selectedHoteles = {};

  // Adicionales
  final List<_AdicionalData> _adicionales = [];
  final List<_DiaItinerarioData> _dias = [];

  // Condiciones generales
  final _condicionesCtrl = TextEditingController();

  static const _incluyeOpciones = [
    'Todo Incluido',
    'Todas las Comidas',
    'Desayuno',
    'Desayuno Buffet',
    'Almuerzo',
    'Cena',
    'Snacks',
    'Bebidas Alcohólicas',
    'Bebidas No Alcohólicas',
    'Servicio a la Habitación',
    'Acceso a Zonas Comunes',
  ];

  static final _dateFmt = DateFormat('dd MMM yyyy', 'es_CO');

  @override
  void initState() {
    super.initState();
    _totalVuelosCtrl.addListener(_refreshResumen);
    _loadAerolineas();
    _loadPlantillas();
    if (widget.respuesta != null) {
      _populateFromRespuesta(widget.respuesta!);
      if (widget.respuesta!.cotizacionId != null && widget.cotizacion == null) {
        _loadLinkedCotizacion(widget.respuesta!.cotizacionId!);
      }
      _loadVistas();
      _derivarFechasViaje();
      _derivarPrecioTotalVuelos();
    } else if (widget.duplicarDe != null) {
      _populateFromRespuesta(widget.duplicarDe!);
      _derivarFechasViaje();
      _derivarPrecioTotalVuelos();
    } else {
      // Nueva respuesta — adicionales por defecto
      _addAdicionalDefault(
        nombre: 'Asistencia médica obligatoria',
        descripcion:
            'En Travel Tours pensamos en la tranquilidad y bienestar de cada viajero, por eso nuestros planes incluyen asistencia al viajero y acompañamiento durante el viaje. Este servicio brinda respaldo ante eventualidades que puedan presentarse en el destino, permitiendo que disfrutes tu experiencia con mayor seguridad y confianza.',
      );
      _addAdicionalDefault(
        nombre: 'Impuestos',
        descripcion:
            'Los impuestos correspondientes al destino y/o actividades son de carácter obligatorio y deberán ser cancelados por el pasajero como parte de la cotización y servicios del viaje.',
      );
      if (widget.cotizacion != null) {
        _populateFromCotizacion(widget.cotizacion!);
      }
    }
  }

  Future<void> _loadPlantillas() async {
    try {
      final repo = sl<RespuestaCotizacionRepository>();
      final result = await repo.getPlantillas(page: 1, limit: 100);
      if (mounted) {
        setState(() {
          _plantillas = result.data;
        });
      }
    } catch (_) {}
  }

  Future<void> _applyPlantilla(RespuestaCotizacion plantilla) async {
    unawaited(showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => const DialogLoadingNetwork(titel: 'Cargando plantilla'),
    ));
    await Future.delayed(const Duration(milliseconds: 400));
    
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // close dialog
      setState(() {
        _selectedPlantilla = plantilla;
        // Limpiamos listas antes de aplicar
        for (final v in _vuelos) {
          v.dispose();
        }
        for (final h in _hoteles) {
          h.dispose();
        }
        for (final a in _adicionales) {
          a.dispose();
        }
        for (final d in _dias) {
          d.dispose();
        }
        _dias.clear();
        _vuelos.clear();
        _selectedVuelos.clear();
        _hoteles.clear();
        _selectedHoteles.clear();
        _adicionales.clear();
        _imagenes.clear();
        _itemsIncluidos.clear();
        _itemsNoIncluidos.clear();
        
        final savedNombre = _nombreClienteCtrl.text;
        final savedTelefono = _telefonoCtrl.text;
        final savedCountryCode = _countryCode;

        _populateFromRespuesta(plantilla);

        _nombreClienteCtrl.text = savedNombre;
        _telefonoCtrl.text = savedTelefono;
        _countryCode = savedCountryCode;
      });
    }
  }

  Widget _buildPlantillaSelector() {
    return PremiumSectionCard(
      title: 'USAR PLANTILLA',
      icon: Icons.auto_awesome_rounded,
      children: [
        DropdownButtonFormField<RespuestaCotizacion>(
          decoration: InputDecoration(
            labelText: 'Seleccionar una plantilla',
            labelStyle: TextStyle(color: context.saas.textSecondary),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.saas.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.saas.border),
            ),
            filled: true,
            fillColor: context.saas.bgApp,
          ),
          initialValue: _selectedPlantilla,
          icon: const Icon(Icons.arrow_drop_down_rounded),
          isExpanded: true,
          items: _plantillas.map((p) {
            return DropdownMenuItem(
              value: p,
              child: Text(
                p.tituloViaje,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              _applyPlantilla(val);
            }
          },
        ),
      ],
    );
  }

  Future<void> _loadLinkedCotizacion(int id) async {
    setState(() => _loadingCotizacion = true);
    try {
      final cot = await sl<CotizacionRepository>().getCotizacion(id);
      if (mounted) setState(() => _loadedCotizacion = cot);
    } catch (_) {
      // silencioso
    } finally {
      if (mounted) setState(() => _loadingCotizacion = false);
    }
  }

  Future<void> _loadVistas() async {
    final r = widget.respuesta;
    if (r == null) return;
    setState(() => _loadingVistas = true);
    try {
      final repo = sl<RespuestaCotizacionRepository>();
      RespuestaCotizacion? enriched;
      if (r.cotizacionId != null) {
        final list = await repo.getRespuestasByCotizacion(r.cotizacionId!);
        try {
          enriched = list.firstWhere((e) => e.id == r.id);
        } catch (_) {}
      } else if (r.id != null) {
        enriched = await repo.getRespuestaById(r.id!);
      }
      if (enriched != null && mounted) {
        setState(() {
          _vistas = enriched!.vistas;
          _totalVistas = enriched.totalVistas;
          _primeraVista = enriched.primeraVista;
          _ultimaVista = enriched.ultimaVista;
        });
      }
    } catch (_) {
      // silencioso
    } finally {
      if (mounted) setState(() => _loadingVistas = false);
    }
  }

  void _populateFromCotizacion(Cotizacion c) {
    _nombreClienteCtrl.text = c.nombreCompleto;
    final phoneToParse = (c.telefono != null && c.telefono!.isNotEmpty)
        ? c.telefono!
        : c.chatId;

    if (phoneToParse.isNotEmpty) {
      final parsed = parsePhone(phoneToParse);
      _countryCode = parsed.$1;
      _telefonoCtrl.text = parsed.$2;
    }
    _tituloCtrl.text = 'Propuesta de Viaje - ${c.nombreCompleto}';
    _fechaIda = _parseFecha(c.fechaSalida);
    _fechaRegreso = _parseFecha(c.fechaRegreso);
    _condicionesCtrl.text =
        'Esta propuesta se basa en los detalles proporcionados: ${c.detallesPlan}.';

    // Si tiene origen/destino, podemos pre-cargar un tramo de vuelo
    if ((c.origen != null && c.origen!.isNotEmpty) ||
        (c.destino != null && c.destino!.isNotEmpty)) {
      final data = _VueloData();
      data.origenCtrl.text = c.origen ?? '';
      data.destinoCtrl.text = c.destino ?? '';
      data.numeroPasajerosCtrl.text = c.numeroPasajeros.toString();
      data.fecha = _fechaIda;
      data.costoCtrl.addListener(_refreshResumen);
      data.origenCtrl.addListener(_refreshResumen);
      data.destinoCtrl.addListener(_refreshResumen);
      _vuelos.add(data);
      _selectedVuelos.add(data);
    }

    // // Si tiene más de un pasajero o especificaciones, podríamos agregarlas a condiciones
    // if (c.especificaciones != null && c.especificaciones!.isNotEmpty) {
    //   _condicionesCtrl.text += '\n\nEspecificaciones: ${c.especificaciones}';
    // }
  }

  String _formatPrice(double value) {
    if (value <= 0) return '';
    return NumberFormat.decimalPattern('es_CO').format(value);
  }

  double _parsePrice(String text) {
    if (text.isEmpty) return 0;
    // Remove thousand separators (.) and convert decimal separator (,) to (.) for double.tryParse
    final clean = text.replaceAll('.', '').replaceAll(',', '.');
    return double.tryParse(clean) ?? 0;
  }

  void _populateFromRespuesta(RespuestaCotizacion r) {
    _nombreClienteCtrl.text = r.nombreCliente ?? '';
    if (r.telefonoCliente != null && r.telefonoCliente!.isNotEmpty) {
      final parsed = parsePhone(r.telefonoCliente!);
      _countryCode = parsed.$1;
      _telefonoCtrl.text = parsed.$2;
    }
    _tituloCtrl.text = r.tituloViaje;
    _imagenes.addAll(r.imagenesDestino);
    if (r.imagenesDestino.isNotEmpty) {
      _imagenUrlCtrl.text = r.imagenesDestino.first;
    }
    _itemsIncluidos.addAll(r.itemsIncluidos);
    _itemsNoIncluidos.addAll(r.itemsNoIncluidos);
    _condicionesCtrl.text = r.condicionesGenerales;

    for (final v in r.vuelos) {
      final data = _VueloData()
        ..tipoVuelo = v.tipo
        ..aerolineaId = v.aerolineaId
        ..fecha = v.fecha.isNotEmpty ? DateTime.tryParse(v.fecha) : null;
      data.numeroVueloCtrl.text = v.numeroVuelo;
      data.origenCtrl.text = v.origen;
      data.destinoCtrl.text = v.destino;
      data.horaSalidaCtrl.text = v.horaSalida;
      data.horaLlegadaCtrl.text = v.horaLlegada;
      data.costoCtrl.text = _formatPrice(v.costo);
      data.numeroPasajerosCtrl.text = v.numeroPasajeros.toString();
      for (final e in v.escalas) {
        final ed = _EscalaData()
          ..aerolineaId = e.aerolineaId;
        ed.numeroVueloCtrl.text = e.numeroVuelo;
        ed.origenCtrl.text = e.origen;
        ed.destinoCtrl.text = e.destino;
        ed.horaSalidaCtrl.text = e.horaSalida;
        ed.horaLlegadaCtrl.text = e.horaLlegada;
        ed.tiempoConexionCtrl.text = e.tiempoConexion;
        data.escalas.add(ed);
      }
      data.costoCtrl.addListener(_refreshResumen);
      data.origenCtrl.addListener(_refreshResumen);
      data.destinoCtrl.addListener(_refreshResumen);
      _vuelos.add(data);
      _selectedVuelos.add(data);
    }

    for (final h in r.opcionesHotel) {
      final data = _HotelData()
        ..tipoHabitacionCtrl.text = h.tipoHabitacion
        ..queIncluye.addAll(h.queIncluye)
        ..fotos.addAll(h.fotos)
        ..fotoUrlCtrl.text = h.fotos.isNotEmpty ? h.fotos.first : ''
        ..fechaEntrada = h.fechaEntrada.isNotEmpty
            ? DateTime.tryParse(h.fechaEntrada)
            : null
        ..fechaSalida = h.fechaSalida.isNotEmpty
            ? DateTime.tryParse(h.fechaSalida)
            : null;
      data.nombreCtrl.text = h.nombre;
      data.horaEntradaCtrl.text = h.horaEntrada;
      data.horaSalidaCtrl.text = h.horaSalida;
      data.precioAdultoCtrl.text = _formatPrice(h.precioAdulto);
      data.precioMenorCtrl.text = _formatPrice(h.precioMenor);
      data.precioTotalCtrl.text = _formatPrice(h.precioTotal);
      data.notasCtrl.text = h.notas;
      data.precioTotalCtrl.addListener(_refreshResumen);
      data.precioAdultoCtrl.addListener(_refreshResumen);
      data.nombreCtrl.addListener(_refreshResumen);
      _hoteles.add(data);
      _selectedHoteles.add(data);
    }

    for (final a in r.adicionales) {
      final data = _AdicionalData();
      data.nombreCtrl.text = a.nombre;
      data.descripcionCtrl.text = a.descripcion;
      data.precioCtrl.text = _formatPrice(a.precio);
      data.esSeleccionable = a.esSeleccionable;
      data.precioCtrl.addListener(_refreshResumen);
      data.nombreCtrl.addListener(_refreshResumen);
      _adicionales.add(data);
    }

    for (final d in r.itinerario) {
      final data = _DiaItinerarioData();
      data.tituloCtrl.text = d.titulo;
      if (d.descripciones.isNotEmpty) {
        data.descripciones.first.text = d.descripciones.first;
        for (final x in d.descripciones.skip(1)) {
          data.descripciones.add(TextEditingController(text: x));
        }
      }
      _dias.add(data);
    }
  }

  Future<void> _loadAerolineas() async {
    setState(() => _loadingAerolineas = true);
    try {
      final list = await sl<ReservaRepository>().getAerolineas();
      if (mounted) {
        setState(() {
          _aerolineas = list;
          // Matches aerolineaId → Aerolinea en vuelos y escalas pre-cargados
          for (final v in _vuelos) {
            if (v.aerolineaId != null && v.aerolinea == null) {
              try {
                v.aerolinea = list.firstWhere((a) => a.id == v.aerolineaId);
              } catch (_) {}
            }
            for (final e in v.escalas) {
              if (e.aerolineaId != null && e.aerolinea == null) {
                try {
                  e.aerolinea = list.firstWhere((a) => a.id == e.aerolineaId);
                } catch (_) {}
              }
            }
          }
        });
      }
    } catch (_) {
      // silently ignore
    } finally {
      if (mounted) setState(() => _loadingAerolineas = false);
    }
  }

  @override
  void dispose() {
    _nombreClienteCtrl.dispose();
    _telefonoCtrl.dispose();
    _totalVuelosCtrl.dispose();
    _tituloCtrl.dispose();
    _imagenUrlCtrl.dispose();
    _itemCtrl.dispose();
    _itemNoIncluidoCtrl.dispose();
    for (final v in _vuelos) {
      v.dispose();
    }
    for (final h in _hoteles) {
      h.dispose();
    }
    for (final a in _adicionales) {
      a.dispose();
    }
    for (final d in _dias) {
      d.dispose();
    }
    _condicionesCtrl.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDate({DateTime? initial}) => showDatePicker(
    context: context,
    initialDate: initial ?? DateTime.now().add(const Duration(days: 1)),
    firstDate: DateTime(2020),
    lastDate: DateTime(2035),
    builder: (context, child) => Theme(
      data: ThemeData.light().copyWith(
        colorScheme: ColorScheme.light(
          primary: context.saas.brand600,
          onPrimary: Colors.white,
          surface: context.saas.bgCanvas,
          onSurface: context.saas.textPrimary,
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: context.saas.bgCanvas,
        ),
      ),
      child: child!,
    ),
  );

  /// Calendario de rango: se eligen inicio y fin en un solo paso.
  Future<DateTimeRange?> _pickDateRange({
    required String helpText,
    DateTime? start,
    DateTime? end,
  }) {
    final completo = start != null && end != null && !end.isBefore(start);
    return showDateRangePicker(
      context: context,
      initialDateRange: completo ? DateTimeRange(start: start, end: end) : null,
      // Sin rango previo, el calendario abre en la fecha que ya exista.
      currentDate: start ?? end,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: helpText,
      saveText: 'Aceptar',
      builder: (context, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: ColorScheme.light(
            primary: this.context.saas.brand600,
            onPrimary: Colors.white,
            surface: this.context.saas.bgCanvas,
            onSurface: this.context.saas.textPrimary,
          ),
          datePickerTheme: DatePickerThemeData(
            rangeSelectionBackgroundColor: this.context.saas.brand600
                .withValues(alpha: 0.14),
          ),
        ),
        // El selector de rango es de pantalla completa; en web se acota.
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 600),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAerolineaPicker(_VueloData data) async {
    final result = await showDialog<Aerolinea>(
      context: context,
      builder: (_) => _AerolineaPickerDialog(aerolineas: _aerolineas),
    );
    if (result != null) {
      setState(() {
        data.aerolineaId = result.id;
        data.aerolinea = result;
      });
    }
  }

  void _addImagen() {
    final url = _imagenUrlCtrl.text.trim();
    if (url.isEmpty) return;
    setState(() {
      _imagenes.add(url);
      _imagenUrlCtrl.clear();
    });
  }

  void _addItem() {
    final item = _itemCtrl.text.trim();
    if (item.isEmpty) return;
    setState(() {
      _itemsIncluidos.add(item);
      _itemCtrl.clear();
    });
  }

  static DateTime? _parseFecha(String? v) =>
      (v == null || v.isEmpty) ? null : DateTime.tryParse(v);

  static bool _mismoDia(DateTime? a, DateTime? b) =>
      a != null &&
      b != null &&
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day;

  /// Fecha del viaje que corresponde a un tipo de vuelo.
  DateTime? _fechaDeVuelo(String tipo) =>
      tipo == 'ida' ? _fechaIda : _fechaRegreso;

  double get _totalVuelos => _parsePrice(_totalVuelosCtrl.text.trim());

  /// Costo efectivo de un vuelo según el modo de precio (por tramo o total).
  double _costoVuelo(_VueloData v) {
    if (!_precioTotalVuelos) return _parsePrice(v.costoCtrl.text.trim());
    return _vuelos.isNotEmpty && identical(v, _vuelos.first) ? _totalVuelos : 0;
  }

  /// Propuesta existente con 2+ vuelos y todo el costo en el primero: se
  /// muestra como precio total del itinerario.
  void _derivarPrecioTotalVuelos() {
    if (_vuelos.length < 2) return;
    final costos = _vuelos.map((v) => _parsePrice(v.costoCtrl.text)).toList();
    if (costos.first > 0 && costos.skip(1).every((c) => c == 0)) {
      _precioTotalVuelos = true;
      _totalVuelosCtrl.text = _vuelos.first.costoCtrl.text;
    }
  }

  void _setPrecioTotalVuelos(bool on) {
    setState(() {
      if (on) {
        final suma = _vuelos.fold<double>(
          0,
          (a, v) => a + _parsePrice(v.costoCtrl.text.trim()),
        );
        if (_totalVuelosCtrl.text.trim().isEmpty) {
          _totalVuelosCtrl.text = _formatPrice(suma);
        }
      } else if (_vuelos.isNotEmpty && _totalVuelos > 0) {
        // Conserva el valor en el primer tramo al volver al modo por vuelo.
        for (final v in _vuelos) {
          v.costoCtrl.clear();
        }
        _vuelos.first.costoCtrl.text = _totalVuelosCtrl.text;
      }
      _precioTotalVuelos = on;
    });
  }

  /// En una propuesta existente, deduce las fechas del viaje de lo ya guardado.
  void _derivarFechasViaje() {
    for (final v in _vuelos) {
      if (v.fecha == null) continue;
      if (v.tipoVuelo == 'ida') _fechaIda ??= v.fecha;
      if (v.tipoVuelo == 'vuelta') _fechaRegreso ??= v.fecha;
    }
    _fechaIda ??= _hoteles
        .map((h) => h.fechaEntrada)
        .whereType<DateTime>()
        .firstOrNull;
    _fechaRegreso ??= _hoteles
        .map((h) => h.fechaSalida)
        .whereType<DateTime>()
        .lastOrNull;
  }

  /// Cambia las fechas del viaje y las refleja en vuelos (ida/regreso) y
  /// hoteles (entrada/salida). Solo toca las fechas vacías o que seguían a la
  /// fecha anterior, para respetar ajustes manuales por vuelo u hotel.
  void _setFechasViaje({DateTime? ida, DateTime? regreso}) {
    final idaAnterior = _fechaIda;
    final regresoAnterior = _fechaRegreso;
    setState(() {
      if (ida != null) _fechaIda = ida;
      if (regreso != null) _fechaRegreso = regreso;
      // Si la nueva ida deja el regreso antes de ella, el regreso se descarta.
      if (ida != null &&
          _fechaRegreso != null &&
          _fechaRegreso!.isBefore(ida)) {
        _fechaRegreso = null;
      }
      for (final v in _vuelos) {
        final anterior = v.tipoVuelo == 'ida' ? idaAnterior : regresoAnterior;
        if (v.fecha == null || _mismoDia(v.fecha, anterior)) {
          v.fecha = _fechaDeVuelo(v.tipoVuelo) ?? v.fecha;
        }
      }
      for (final h in _hoteles) {
        if (h.fechaEntrada == null || _mismoDia(h.fechaEntrada, idaAnterior)) {
          h.fechaEntrada = _fechaIda ?? h.fechaEntrada;
        }
        if (h.fechaSalida == null ||
            _mismoDia(h.fechaSalida, regresoAnterior)) {
          h.fechaSalida = _fechaRegreso ?? h.fechaSalida;
        }
      }
    });
  }

  void _addVuelo() {
    final data = _VueloData()..fecha = _fechaIda;
    data.costoCtrl.addListener(_refreshResumen);
    data.numeroPasajerosCtrl.addListener(_refreshResumen);
    data.origenCtrl.addListener(_refreshResumen);
    data.destinoCtrl.addListener(_refreshResumen);
    setState(() {
      _vuelos.add(data);
      _selectedVuelos.add(data);
    });
  }

  void _refreshResumen() => setState(() {});

  void _removeVuelo(int i) {
    setState(() {
      final data = _vuelos[i];
      _selectedVuelos.remove(data);
      data.dispose();
      _vuelos.removeAt(i);
    });
  }

  void _addHotel() {
    final data = _HotelData()
      ..fechaEntrada = _fechaIda
      ..fechaSalida = _fechaRegreso;
    data.precioTotalCtrl.addListener(_refreshResumen);
    data.precioAdultoCtrl.addListener(_refreshResumen);
    data.nombreCtrl.addListener(_refreshResumen);
    setState(() {
      _hoteles.add(data);
      _selectedHoteles.add(data);
    });
  }

  /// Copia el hotel [i] (datos, fotos, fechas y precios) justo debajo, para
  /// ofrecer otra opción de alojamiento sin volver a digitar todo.
  void _duplicarHotel(int i) {
    final o = _hoteles[i];
    final data = _HotelData()
      ..fechaEntrada = o.fechaEntrada
      ..fechaSalida = o.fechaSalida
      ..mostrarDetalle = o.mostrarDetalle
      ..queIncluye.addAll(o.queIncluye)
      ..fotos.addAll(o.fotos);
    data.nombreCtrl.text = o.nombreCtrl.text;
    data.tipoHabitacionCtrl.text = o.tipoHabitacionCtrl.text;
    data.horaEntradaCtrl.text = o.horaEntradaCtrl.text;
    data.horaSalidaCtrl.text = o.horaSalidaCtrl.text;
    data.precioAdultoCtrl.text = o.precioAdultoCtrl.text;
    data.precioMenorCtrl.text = o.precioMenorCtrl.text;
    data.precioTotalCtrl.text = o.precioTotalCtrl.text;
    data.notasCtrl.text = o.notasCtrl.text;
    data.precioTotalCtrl.addListener(_refreshResumen);
    data.precioAdultoCtrl.addListener(_refreshResumen);
    data.nombreCtrl.addListener(_refreshResumen);
    setState(() {
      _hoteles.insert(i + 1, data);
      _selectedHoteles.add(data);
    });
    SaasSnackBar.showSuccess(context, 'Hotel duplicado como Opción ${i + 2}');
  }

  void _removeHotel(int i) {
    setState(() {
      final data = _hoteles[i];
      _selectedHoteles.remove(data);
      data.dispose();
      _hoteles.removeAt(i);
    });
  }

  void _addAdicional() {
    final data = _AdicionalData();
    data.precioCtrl.addListener(_refreshResumen);
    data.nombreCtrl.addListener(_refreshResumen);
    setState(() => _adicionales.add(data));
  }

  void _addAdicionalDefault({
    required String nombre,
    required String descripcion,
  }) {
    final data = _AdicionalData();
    data.nombreCtrl.text = nombre;
    data.descripcionCtrl.text = descripcion;
    data.esSeleccionable = false;
    data.precioCtrl.addListener(_refreshResumen);
    data.nombreCtrl.addListener(_refreshResumen);
    _adicionales.add(data);
  }

  void _addDia() => setState(() => _dias.add(_DiaItinerarioData()));

  void _removeDia(int i) {
    setState(() {
      _dias[i].dispose();
      _dias.removeAt(i);
    });
  }

  void _addDescripcion(_DiaItinerarioData dia) =>
      setState(() => dia.descripciones.add(TextEditingController()));

  void _removeDescripcion(_DiaItinerarioData dia, int i) {
    setState(() {
      dia.descripciones[i].dispose();
      dia.descripciones.removeAt(i);
    });
  }

  /// Día 1 del itinerario: fecha del vuelo de ida o, si no hay, del primer check-in.
  DateTime? get _inicioItinerario {
    for (final v in _vuelos) {
      if (v.tipoVuelo == 'ida' && v.fecha != null) return v.fecha;
    }
    for (final h in _hoteles) {
      if (h.fechaEntrada != null) return h.fechaEntrada;
    }
    return null;
  }

  void _removeAdicional(int i) {
    setState(() {
      _adicionales[i].dispose();
      _adicionales.removeAt(i);
    });
  }

  void _toggleIncluye(_HotelData hotel, String option) {
    setState(() {
      if (hotel.queIncluye.contains(option)) {
        hotel.queIncluye.remove(option);
      } else {
        hotel.queIncluye.add(option);
      }
    });
  }

  String get _fullTelefono => _telefonoCtrl.text.trim().isEmpty
      ? ''
      : '$_countryCode${_telefonoCtrl.text.trim()}';

  RespuestaCotizacion _buildCurrentRespuesta({bool esPublica = false}) {
    return RespuestaCotizacion(
      id: widget.respuesta?.id,
      cotizacionId:
          widget.respuesta?.cotizacionId ??
          widget.cotizacion?.id ??
          widget.duplicarDe?.cotizacionId,
      token: widget.respuesta?.token,
      nombreCliente: _nombreClienteCtrl.text.trim(),
      telefonoCliente: _fullTelefono,
      tituloViaje: _tituloCtrl.text.trim(),
      imagenesDestino: List.from(_imagenes),
      itemsIncluidos: List.from(_itemsIncluidos),
      itemsNoIncluidos: List.from(_itemsNoIncluidos),
      vuelos: _vuelos
          .map(
            (v) => VueloItinerario(
              tipo: v.tipoVuelo,
              aerolineaId: v.aerolineaId,
              aerolinea: v.aerolinea?.nombre ?? '',
              numeroVuelo: v.numeroVueloCtrl.text.trim(),
              origen: v.origenCtrl.text.trim(),
              destino: v.destinoCtrl.text.trim(),
              fecha: v.fecha != null
                  ? DateFormat('yyyy-MM-dd').format(v.fecha!)
                  : '',
              horaSalida: v.horaSalidaCtrl.text.trim(),
              horaLlegada: v.horaLlegadaCtrl.text.trim(),
              costo: _costoVuelo(v),
              numeroPasajeros:
                  int.tryParse(v.numeroPasajerosCtrl.text.trim()) ?? 1,
              escalas: v.escalas.map((e) => EscalaVuelo(
                aerolineaId: e.aerolineaId,
                aerolinea: e.aerolinea?.nombre ?? '',
                numeroVuelo: e.numeroVueloCtrl.text.trim(),
                origen: e.origenCtrl.text.trim(),
                destino: e.destinoCtrl.text.trim(),
                horaSalida: e.horaSalidaCtrl.text.trim(),
                horaLlegada: e.horaLlegadaCtrl.text.trim(),
                tiempoConexion: e.tiempoConexionCtrl.text.trim(),
              )).toList(),
            ),
          )
          .toList(),
      opcionesHotel: _hoteles
          .map(
            (h) => OpcionHotel(
              nombre: h.nombreCtrl.text.trim(),
              tipoHabitacion: h.tipoHabitacionCtrl.text.trim(),
              queIncluye: List.from(h.queIncluye),
              fechaEntrada: h.fechaEntrada != null
                  ? DateFormat('yyyy-MM-dd').format(h.fechaEntrada!)
                  : '',
              horaEntrada: h.horaEntradaCtrl.text.trim(),
              fechaSalida: h.fechaSalida != null
                  ? DateFormat('yyyy-MM-dd').format(h.fechaSalida!)
                  : '',
              horaSalida: h.horaSalidaCtrl.text.trim(),
              precioAdulto: _parsePrice(h.precioAdultoCtrl.text.trim()),
              precioMenor: _parsePrice(h.precioMenorCtrl.text.trim()),
              precioTotal: _parsePrice(h.precioTotalCtrl.text.trim()),
              fotos: List.from(h.fotos),
              notas: h.notasCtrl.text.trim(),
            ),
          )
          .toList(),
      adicionales: _adicionales
          .map(
            (a) => AdicionalViaje(
              nombre: a.nombreCtrl.text.trim(),
              descripcion: a.descripcionCtrl.text.trim(),
              precio: _parsePrice(a.precioCtrl.text.trim()),
              esSeleccionable: a.esSeleccionable,
            ),
          )
          .toList(),
      itinerario: _dias
          .map(
            (d) => DiaItinerario(
              titulo: d.tituloCtrl.text.trim(),
              descripciones: d.descripciones
                  .map((c) => c.text.trim())
                  .where((x) => x.isNotEmpty)
                  .toList(),
            ),
          )
          .where((d) => d.tieneContenido)
          .toList(),
      condicionesGenerales: _condicionesCtrl.text.trim(),
      anclada: widget.respuesta?.anclada ?? false,
      esPublica: esPublica,
      createdAt: DateTime.now(),
    );
  }

  Future<void> _downloadPdf(String token) async {
    setState(() => _downloadingPdf = true);
    try {
      final uri = Uri.parse('${ApiConstants.kBaseUrl}/v1/p/$token/pdf');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) SaasSnackBar.showError(context, 'No se pudo abrir el PDF');
      }
    } catch (_) {
      if (mounted) SaasSnackBar.showError(context, 'Error al generar el PDF');
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  // Vista previa en vivo de la propuesta. UI staged, pendiente de cablear a un
  // botón en la barra de acciones (ver ANALISIS_Y_PLAN_MEJORAS.md, Fase 4).
  // ignore: unused_element
  void _openPreview() {
    unawaited(showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (_) => _PropuestaPreviewDialog(
        respuesta: _buildCurrentRespuesta(),
        cotizacion: widget.cotizacion ?? _loadedCotizacion,
      ),
    ));
  }

  Future<void> _save({bool esPublica = false}) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    //validaciones — las de cliente no aplican para plantillas
    if (!esPublica && _nombreClienteCtrl.text.trim().isEmpty) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'El nombre del cliente es requerido');
      return;
    }
    if (_tituloCtrl.text.trim().isEmpty) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'El titulo es requerido');
      return;
    }

    //validamos que haya al menos una imagen
    if (_imagenes.isEmpty) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'La imagen principal es requerida');
      return;
    }
    //validamos si hay un hotel agregado debe tener como minimo, nombre, fecha entrada, fecha salida y precio total
    if (_hoteles.any((h) => h.nombreCtrl.text.trim().isEmpty)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'El nombre del hotel es requerido');
      return;
    }
    if (_hoteles.any((h) => h.fechaEntrada == null)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(
        context,
        'La fecha de entrada del hotel es requerida',
      );
      return;
    }
    if (_hoteles.any((h) => h.fechaSalida == null)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(
        context,
        'La fecha de salida del hotel es requerida',
      );
      return;
    }
    if (_hoteles.any((h) => h.horaEntradaCtrl.text.trim().isEmpty)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(
        context,
        'La hora de entrada del hotel es requerida',
      );
      return;
    }
    if (_hoteles.any((h) => h.horaSalidaCtrl.text.trim().isEmpty)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(
        context,
        'La hora de salida del hotel es requerida',
      );
      return;
    }
    if (_hoteles.any((h) => h.precioTotalCtrl.text.trim().isEmpty)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(
        context,
        'El precio total del hotel es requerido',
      );
      return;
    }
    //validamos si hay un vuelo agregado debe tener como minimo, origen, destino, fecha, aerolinea, costo, numero de pasajeros
    if (_vuelos.any((v) => v.origenCtrl.text.trim().isEmpty)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'El origen del vuelo es requerido');
      return;
    }
    if (_vuelos.any((v) => v.destinoCtrl.text.trim().isEmpty)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'El destino del vuelo es requerido');
      return;
    }
    if (_vuelos.any((v) => v.fecha == null)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'La fecha del vuelo es requerida');
      return;
    }
    if (_vuelos.any((v) => v.aerolineaId == null)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(context, 'La aerolinea del vuelo es requerida');
      return;
    }
    if (_vuelos.any((v) => v.numeroPasajerosCtrl.text.trim().isEmpty)) {
      setState(() => _saving = false);
      SaasSnackBar.showWarning(
        context,
        'El numero de pasajeros del vuelo es requerido',
      );
      return;
    }

    final respuesta = _buildCurrentRespuesta(esPublica: esPublica);

    try {
      final repo = sl<RespuestaCotizacionRepository>();
      if (widget.respuesta != null && !esPublica) {
        await repo.updateRespuesta(respuesta);
      } else {
        await repo.createRespuesta(respuesta);
      }
      if (!mounted) return;

      SaasSnackBar.showSuccess(
        context,
        esPublica
            ? 'Plantilla guardada y disponible para todos'
            : widget.respuesta != null
                ? 'Respuesta actualizada exitosamente'
                : 'Respuesta guardada exitosamente',
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      SaasSnackBar.showError(
        context,
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.saas.bgApp,
      body: Form(
        key: _formKey,
        child: CustomScrollView(
          slivers: [
            PremiumSliverAppBar(
              title: widget.respuesta != null
                  ? 'Editar Propuesta'
                  : widget.cotizacion != null
                  ? 'Responder Cotización'
                  : 'Nueva Propuesta de Viaje',
              actions: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 60),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (widget.cotizacion != null ||
                      _loadedCotizacion != null) ...[
                    _CotizacionBanner(
                      cotizacion: widget.cotizacion ?? _loadedCotizacion!,
                    ),
                    const SizedBox(height: 20),
                  ] else if (_loadingCotizacion) ...[
                    const SaasBannerSkeleton(),
                    const SizedBox(height: 20),
                  ],
                  if (widget.respuesta == null && _plantillas.isNotEmpty) ...[
                    _buildPlantillaSelector(),
                    const SizedBox(height: 20),
                  ],
                  _buildDatosGenerales(),
                  const SizedBox(height: 20),
                  _buildImagenesSection(),
                  const SizedBox(height: 20),
                  _buildItinerarioSection(),
                  const SizedBox(height: 20),
                  _buildItemsIncluidosSection(),
                  const SizedBox(height: 20),
                  _buildItemsNoIncluidosSection(),
                  const SizedBox(height: 20),
                  _buildVuelosSection(),
                  const SizedBox(height: 20),
                  _buildHotelesSection(),
                  const SizedBox(height: 20),
                  _buildAdicionalesSection(),
                  const SizedBox(height: 20),
                  _buildCondicionesGeneralesSection(),
                  const SizedBox(height: 20),
                  _buildResumenCostos(),
                  if (widget.respuesta?.token != null) ...[
                    const SizedBox(height: 20),
                    _buildLinkCard(widget.respuesta!.token!),
                  ],
                  if (widget.respuesta != null) ...[
                    const SizedBox(height: 20),
                    _buildVistasSection(),
                  ],
                  const SizedBox(height: 32),
                  PremiumActionButton(
                    label: widget.respuesta != null
                        ? 'ACTUALIZAR PROPUESTA'
                        : 'CREAR RESPUESTA',
                    icon: Icons.save_rounded,
                    isLoading: _saving,
                    onTap: _save,
                  ),
                  const SizedBox(height: 12),
                  _GuardarPlantillaButton(
                    isLoading: _saving,
                    onTap: () => _save(esPublica: true),
                  ),
                  const SizedBox(height: 12),

                  // Botón vista previa en vivo
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Datos generales ───────────────────────────────────────────────────────
  Widget _buildDatosGenerales() {
    return PremiumSectionCard(
      title: 'DATOS GENERALES',
      icon: Icons.travel_explore_rounded,
      children: [
        PremiumTextField(
          controller: _tituloCtrl,
          label: 'Título del viaje *',
          icon: Icons.title_rounded,
        ),
        const SizedBox(height: 12),
        PremiumTextField(
          controller: _nombreClienteCtrl,
          label: 'Nombre del cliente *',
          icon: Icons.person_rounded,
        ),
        const SizedBox(height: 12),
        PhoneFormField(
          controller: _telefonoCtrl,
          countryCode: _countryCode,
          onCountryCodeChanged: (v) => setState(() => _countryCode = v),
          label: 'Teléfono del cliente (opcional)',
          required: false,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (ctx, constraints) {
            final wide = constraints.maxWidth > 500;
            Future<void> elegirFechas() async {
              final r = await _pickDateRange(
                helpText: 'Fecha de ida y regreso',
                start: _fechaIda,
                end: _fechaRegreso,
              );
              if (r == null || !mounted) return;
              _setFechasViaje(ida: r.start, regreso: r.end);
            }

            final ida = _PickerField(
              label: 'Fecha de ida',
              value: _fechaIda != null ? _dateFmt.format(_fechaIda!) : null,
              icon: Icons.flight_takeoff_rounded,
              hint: 'Seleccionar fecha',
              onTap: elegirFechas,
            );
            final regreso = _PickerField(
              label: 'Fecha de regreso',
              value: _fechaRegreso != null
                  ? _dateFmt.format(_fechaRegreso!)
                  : null,
              icon: Icons.flight_land_rounded,
              hint: 'Seleccionar fecha',
              onTap: elegirFechas,
            );
            return wide
                ? Row(
                    children: [
                      Expanded(child: ida),
                      const SizedBox(width: 12),
                      Expanded(child: regreso),
                    ],
                  )
                : Column(children: [ida, const SizedBox(height: 12), regreso]);
          },
        ),
        const SizedBox(height: 6),
        Text(
          'Se aplican a los vuelos (ida/regreso) y a la entrada/salida de los hoteles; puedes ajustarlas en cada uno.',
          style: TextStyle(fontSize: 12, color: context.saas.textTertiary),
        ),
      ],
    );
  }

  // ── Imágenes ──────────────────────────────────────────────────────────────
  Widget _buildImagenesSection() {
    return PremiumSectionCard(
      title: 'IMÁGENES DEL DESTINO',
      icon: Icons.photo_library_rounded,
      children: [
        if (_imagenes.isNotEmpty) ...[
          // Imagen principal activa
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 160,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    key: ValueKey(_imagenes[_activeImageIndex]),
                    _imagenes[_activeImageIndex],
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, _) => Container(
                      color: context.saas.bgSubtle,
                      child: Center(
                        child: Icon(
                          Icons.broken_image_rounded,
                          color: context.saas.textTertiary,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '\${_activeImageIndex + 1} / \${_imagenes.length}',
                        style:  TextStyle(
                          color: context.saas.bgApp,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Thumbnails — todos visibles en fila horizontal
          SizedBox(
            height: 56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _imagenes.length,
              separatorBuilder: (_, i) => const SizedBox(width: 6),
              itemBuilder: (context, i) {
                final isActive = i == _activeImageIndex;
                return GestureDetector(
                  onTap: () => setState(() {
                    _activeImageIndex = i;
                    _imagenUrlCtrl.text = _imagenes[i];
                  }),
                  child: Stack(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isActive
                                ? context.saas.brand600
                                : context.saas.border,
                            width: isActive ? 2.5 : 1,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: IgnorePointer(
                            child: Image.network(
                              _imagenes[i],
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                color: context.saas.bgSubtle,
                                child: Icon(
                                  Icons.broken_image_rounded,
                                  color: context.saas.textTertiary,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Botón eliminar
                      Positioned(
                        top: 2,
                        right: 2,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _imagenes.removeAt(i);
                            if (_activeImageIndex >= _imagenes.length &&
                                _imagenes.isNotEmpty) {
                              _activeImageIndex = _imagenes.length - 1;
                            }
                          }),
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: context.saas.danger,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 11,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Divider(color: context.saas.border, height: 1),
          const SizedBox(height: 14),
        ],
        // Input URL
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: PremiumTextField(
                controller: _imagenUrlCtrl,
                label: 'URL de imagen',
                icon: Icons.link_rounded,
                validator: (_) => null,
              ),
            ),
            const SizedBox(width: 8),
            _GaleriaButton(
              onPressed: () async {
                final url = await GalleryPickerDialog.show(
                  context,
                  isAdmin: true,
                );
                if (url != null && mounted) {
                  setState(() {
                    if (!_imagenes.contains(url)) {
                      _imagenes.add(url);
                      _activeImageIndex = _imagenes.length - 1;
                    }
                    _imagenUrlCtrl.clear();
                  });
                }
              },
            ),
            const SizedBox(width: 8),
            _AddButton(label: 'Agregar', onTap: _addImagen),
          ],
        ),
        if (_imagenes.isEmpty) ...[
          const SizedBox(height: 12),
          const PremiumEmptyIndicator(
            msg:
                'Agrega URLs de imágenes para construir la galería del destino.',
            icon: Icons.photo_outlined,
          ),
        ],
      ],
    );
  }

  // ── Qué incluye ───────────────────────────────────────────────────────────
  Widget _buildItemsIncluidosSection() {
    return PremiumSectionCard(
      title: '¿QUÉ INCLUYE EL PAQUETE?',
      icon: Icons.checklist_rounded,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: PremiumTextField(
                controller: _itemCtrl,
                label: 'Ítem incluido (ej: Tiquetes aéreos, traslados)',
                icon: Icons.add_task_rounded,
                validator: (_) => null,
              ),
            ),
            const SizedBox(width: 12),
            _AddButton(label: 'Agregar', onTap: _addItem),
          ],
        ),
        if (_itemsIncluidos.isNotEmpty) ...[
          const SizedBox(height: 14),
          Column(
            children: _itemsIncluidos.asMap().entries.map((e) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: context.saas.success.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: context.saas.success.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: context.saas.success,
                      size: 16,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        e.value,
                        style: TextStyle(
                          color: context.saas.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _itemsIncluidos.removeAt(e.key)),
                      child: Icon(
                        Icons.close_rounded,
                        color: context.saas.textTertiary,
                        size: 16,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ] else ...[
          const SizedBox(height: 12),
          const PremiumEmptyIndicator(
            msg: 'Sin ítems aún. Agrega lo que incluye el paquete.',
            icon: Icons.list_alt_rounded,
          ),
        ],
      ],
    );
  }

  // ── Qué NO incluye ────────────────────────────────────────────────────────
  Widget _buildItemsNoIncluidosSection() {
    return PremiumSectionCard(
      title: '¿QUÉ NO INCLUYE?',
      icon: Icons.remove_circle_outline_rounded,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: PremiumTextField(
                controller: _itemNoIncluidoCtrl,
                label: 'Ítem NO incluido (ej: Gastos personales, propinas)',
                icon: Icons.block_rounded,
                validator: (_) => null,
              ),
            ),
            const SizedBox(width: 12),
            _AddButton(
              label: 'Agregar',
              onTap: () {
                final item = _itemNoIncluidoCtrl.text.trim();
                if (item.isEmpty) return;
                setState(() {
                  _itemsNoIncluidos.add(item);
                  _itemNoIncluidoCtrl.clear();
                });
              },
            ),
          ],
        ),
        if (_itemsNoIncluidos.isNotEmpty) ...[
          const SizedBox(height: 14),
          Column(
            children: _itemsNoIncluidos.asMap().entries.map((e) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: context.saas.danger.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: context.saas.danger.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.cancel_rounded,
                      color: context.saas.danger,
                      size: 16,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        e.value,
                        style: TextStyle(
                          color: context.saas.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () =>
                          setState(() => _itemsNoIncluidos.removeAt(e.key)),
                      child: Icon(
                        Icons.close_rounded,
                        color: context.saas.textTertiary,
                        size: 16,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ] else ...[
          const SizedBox(height: 12),
          const PremiumEmptyIndicator(
            msg: 'Sin ítems aún. Agrega lo que NO incluye el paquete.',
            icon: Icons.block_outlined,
          ),
        ],
      ],
    );
  }

  // ── Vuelos ────────────────────────────────────────────────────────────────
  Widget _buildVuelosSection() {
    return PremiumSectionCard(
      title: 'ITINERARIO DE VUELO',
      icon: Icons.flight_rounded,
      children: [
        if (_vuelos.isEmpty)
          const PremiumEmptyIndicator(
            msg: 'Sin vuelos. Agrega tramos del itinerario.',
            icon: Icons.flight_outlined,
          ),
        if (_vuelos.isNotEmpty) ...[
          _buildPrecioTotalVuelos(),
          const SizedBox(height: 12),
        ],
        ..._vuelos.asMap().entries.map((e) => _buildVueloCard(e.key, e.value)),
        const SizedBox(height: 8),
        _OutlineAddButton(
          label: 'Agregar Vuelo',
          icon: Icons.add_rounded,
          onTap: _addVuelo,
        ),
      ],
    );
  }

  Widget _buildPrecioTotalVuelos() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.saas.bgSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.saas.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Un solo valor total por todo el itinerario (ida y regreso)',
                  style: TextStyle(
                    color: context.saas.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Switch(
                value: _precioTotalVuelos,
                onChanged: _setPrecioTotalVuelos,
              ),
            ],
          ),
          if (_precioTotalVuelos) ...[
            const SizedBox(height: 10),
            PremiumTextField(
              controller: _totalVuelosCtrl,
              label: 'Valor total del itinerario de vuelo',
              icon: Icons.attach_money_rounded,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (_) => null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVueloCard(int index, _VueloData data) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.saas.bgSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.saas.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SectionBadge(
                label: 'Vuelo ${index + 1}',
                color: context.saas.brand600,
                icon: Icons.flight_rounded,
              ),
              const SizedBox(width: 10),
              _TipoVueloToggle(
                value: data.tipoVuelo,
                onChanged: (v) => setState(() {
                  final previa = _fechaDeVuelo(data.tipoVuelo);
                  data.tipoVuelo = v;
                  // Si la fecha era la del tipo anterior, pasa a la del nuevo.
                  if (data.fecha == null || _mismoDia(data.fecha, previa)) {
                    data.fecha = _fechaDeVuelo(v) ?? data.fecha;
                  }
                }),
              ),
              const Spacer(),
              _RemoveButton(onTap: () => _removeVuelo(index)),
            ],
          ),
          const SizedBox(height: 14),

          // Aerolínea picker
          const _FieldLabel(label: 'Aerolínea *'),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: _loadingAerolineas ? null : () => _openAerolineaPicker(data),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: context.saas.bgCanvas,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.saas.border),
              ),
              child: Row(
                children: [
                  if (data.aerolinea != null) ...[
                    _AerolineaLogo(aerolinea: data.aerolinea!, size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        data.aerolinea!.nombre,
                        style: TextStyle(
                          color: context.saas.textPrimary,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ] else ...[
                    Icon(
                      Icons.business_rounded,
                      color: context.saas.textTertiary.withValues(alpha: 0.5),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _loadingAerolineas
                            ? 'Cargando aerolíneas...'
                            : 'Seleccionar aerolínea',
                        style: TextStyle(
                          color: context.saas.textTertiary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: context.saas.textTertiary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          PremiumTextField(
            controller: data.numeroVueloCtrl,
            label: 'No. de Vuelo',
            icon: Icons.confirmation_number_rounded,
            validator: (_) => null,
          ),
          const SizedBox(height: 12),

          LayoutBuilder(
            builder: (ctx, constraints) {
              final wide = constraints.maxWidth > 500;
              return wide
                  ? Row(
                      children: [
                        Expanded(
                          child: PremiumTextField(
                            controller: data.origenCtrl,
                            label: 'Ciudad de Origen *',
                            icon: Icons.flight_takeoff_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: PremiumTextField(
                            controller: data.destinoCtrl,
                            label: 'Ciudad de Destino *',
                            icon: Icons.flight_land_rounded,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        PremiumTextField(
                          controller: data.origenCtrl,
                          label: 'Ciudad de Origen *',
                          icon: Icons.flight_takeoff_rounded,
                        ),
                        const SizedBox(height: 12),
                        PremiumTextField(
                          controller: data.destinoCtrl,
                          label: 'Ciudad de Destino *',
                          icon: Icons.flight_land_rounded,
                        ),
                      ],
                    );
            },
          ),
          const SizedBox(height: 12),

          LayoutBuilder(
            builder: (ctx, constraints) {
              final wide = constraints.maxWidth > 500;
              final dateField = _PickerField(
                label: 'Fecha del Vuelo',
                value: data.fecha != null ? _dateFmt.format(data.fecha!) : null,
                icon: Icons.calendar_today_rounded,
                hint: 'Seleccionar fecha',
                onTap: () async {
                  final d = await _pickDate(initial: data.fecha);
                  if (d != null) setState(() => data.fecha = d);
                },
              );
              final salidaField = PremiumTextField(
                controller: data.horaSalidaCtrl,
                label: 'Hora Salida (ej. 08:30)',
                icon: Icons.schedule_rounded,
                validator: (_) => null,
              );
              final llegadaField = PremiumTextField(
                controller: data.horaLlegadaCtrl,
                label: 'Hora Llegada (ej. 14:15)',
                icon: Icons.schedule_rounded,
                validator: (_) => null,
              );
              return wide
                  ? Row(
                      children: [
                        Expanded(child: dateField),
                        const SizedBox(width: 12),
                        Expanded(child: salidaField),
                        const SizedBox(width: 12),
                        Expanded(child: llegadaField),
                      ],
                    )
                  : Column(
                      children: [
                        dateField,
                        const SizedBox(height: 12),
                        salidaField,
                        const SizedBox(height: 12),
                        llegadaField,
                      ],
                    );
            },
          ),
          LayoutBuilder(
            builder: (ctx, constraints) {
              final wide = constraints.maxWidth > 400;
              final costoField = PremiumTextField(
                controller: data.costoCtrl,
                label: 'Costo del vuelo (opcional)',
                icon: Icons.attach_money_rounded,
                inputFormatters: [ThousandsSeparatorInputFormatter()],
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (_) => null,
              );
              final pasajerosField = PremiumTextField(
                controller: data.numeroPasajerosCtrl,
                label: 'Cant. pasajeros',
                icon: Icons.people_alt_rounded,
                keyboardType: TextInputType.number,
                validator: (_) => null,
              );
              if (_precioTotalVuelos) return pasajerosField;
              return wide
                  ? Row(
                      children: [
                        Expanded(child: costoField),
                        const SizedBox(width: 12),
                        SizedBox(width: 160, child: pasajerosField),
                      ],
                    )
                  : Column(
                      children: [
                        costoField,
                        const SizedBox(height: 12),
                        pasajerosField,
                      ],
                    );
            },
          ),
          const SizedBox(height: 12),

          // ── Escalas ──────────────────────────────────────────────────────
          Divider(color: context.saas.border, height: 24),
          Row(
            children: [
              Icon(
                Icons.connecting_airports_rounded,
                size: 16,
                color: context.saas.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'ESCALAS / CONEXIONES',
                  style: TextStyle(
                    color: context.saas.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => data.escalas.add(_EscalaData())),
                style: TextButton.styleFrom(
                  foregroundColor: context.saas.brand600,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text(
                  'Agregar escala',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (data.escalas.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                'Sin escalas — vuelo directo',
                style: TextStyle(
                  color: context.saas.textTertiary,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),
            )
          else
            ...data.escalas.asMap().entries.map((entry) {
              final idx = entry.key;
              final esc = entry.value;
              return _buildEscalaCard(idx, esc, data);
            }),
        ],
      ),
    );
  }

  // ── Escala card ───────────────────────────────────────────────────────────
  Widget _buildEscalaCard(int idx, _EscalaData esc, _VueloData vuelo) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.saas.brand600.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabecera de la escala
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 0),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: context.saas.brand600,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      '${idx + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Escala',
                  style: TextStyle(
                    color: context.saas.brand600,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => setState(() => vuelo.escalas.removeAt(idx)),
                  icon: Icon(Icons.delete_outline_rounded,
                      color: context.saas.danger, size: 18),
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(),
                  tooltip: 'Eliminar escala',
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: Column(
              children: [
                // Aerolínea
                GestureDetector(
                  onTap: () async {
                    final result = await showDialog<Aerolinea>(
                      context: context,
                      builder: (_) =>
                          _AerolineaPickerDialog(aerolineas: _aerolineas),
                    );
                    if (result != null && mounted) {
                      setState(() {
                        esc.aerolineaId = result.id;
                        esc.aerolinea = result;
                      });
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.saas.border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.flight_rounded,
                            size: 16,
                            color: context.saas.textTertiary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            esc.aerolinea?.nombre ?? 'Seleccionar aerolínea',
                            style: TextStyle(
                              color: esc.aerolinea != null
                                  ? context.saas.textPrimary
                                  : context.saas.textTertiary,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Icon(Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: context.saas.textTertiary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Número de vuelo + tiempo de conexión
                LayoutBuilder(builder: (_, c) {
                  final wide = c.maxWidth > 500;
                  final numVuelo = PremiumTextField(
                    controller: esc.numeroVueloCtrl,
                    label: 'Número de vuelo',
                    icon: Icons.tag_rounded,
                    validator: (_) => null,
                  );
                  final tiempoConexion = PremiumTextField(
                    controller: esc.tiempoConexionCtrl,
                    label: 'Tiempo de conexión (ej. 1h 30m)',
                    icon: Icons.timer_rounded,
                    validator: (_) => null,
                  );
                  return wide
                      ? Row(children: [
                          Expanded(child: numVuelo),
                          const SizedBox(width: 10),
                          Expanded(child: tiempoConexion),
                        ])
                      : Column(children: [
                          numVuelo,
                          const SizedBox(height: 10),
                          tiempoConexion,
                        ]);
                }),
                const SizedBox(height: 10),
                // Origen → Destino
                LayoutBuilder(builder: (_, c) {
                  final wide = c.maxWidth > 500;
                  final origen = PremiumTextField(
                    controller: esc.origenCtrl,
                    label: 'Ciudad origen',
                    icon: Icons.flight_takeoff_rounded,
                    validator: (_) => null,
                  );
                  final destino = PremiumTextField(
                    controller: esc.destinoCtrl,
                    label: 'Ciudad destino',
                    icon: Icons.flight_land_rounded,
                    validator: (_) => null,
                  );
                  return wide
                      ? Row(children: [
                          Expanded(child: origen),
                          const SizedBox(width: 10),
                          Expanded(child: destino),
                        ])
                      : Column(children: [
                          origen,
                          const SizedBox(height: 10),
                          destino,
                        ]);
                }),
                const SizedBox(height: 10),
                // Hora salida → Hora llegada
                LayoutBuilder(builder: (_, c) {
                  final wide = c.maxWidth > 500;
                  final salida = PremiumTextField(
                    controller: esc.horaSalidaCtrl,
                    label: 'Hora de salida',
                    icon: Icons.access_time_rounded,
                    validator: (_) => null,
                  );
                  final llegada = PremiumTextField(
                    controller: esc.horaLlegadaCtrl,
                    label: 'Hora de llegada',
                    icon: Icons.access_time_filled_rounded,
                    validator: (_) => null,
                  );
                  return wide
                      ? Row(children: [
                          Expanded(child: salida),
                          const SizedBox(width: 10),
                          Expanded(child: llegada),
                        ])
                      : Column(children: [
                          salida,
                          const SizedBox(height: 10),
                          llegada,
                        ]);
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Hoteles ───────────────────────────────────────────────────────────────
  Widget _buildHotelesSection() {
    return PremiumSectionCard(
      title: 'OPCIONES DE HOTEL',
      icon: Icons.hotel_rounded,
      children: [
        if (_hoteles.isEmpty)
          const PremiumEmptyIndicator(
            msg: 'Sin opciones. El cliente elegirá entre las que agregues.',
            icon: Icons.bed_outlined,
          ),
        ..._hoteles.asMap().entries.map((e) => _buildHotelCard(e.key, e.value)),
        const SizedBox(height: 8),
        _OutlineAddButton(
          label: 'Agregar Opción de Hotel',
          icon: Icons.add_rounded,
          onTap: _addHotel,
        ),
      ],
    );
  }

  Widget _buildHotelCard(int index, _HotelData data) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: context.saas.bgCanvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.saas.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Galería fotos del hotel (preview de la activa)
          if (data.fotos.isNotEmpty)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              child: SizedBox(
                height: 140,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      key: ValueKey(data.fotos[data.activeFotoIndex]),
                      data.fotos[data.activeFotoIndex],
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, e) => Container(
                        color: context.saas.bgSubtle,
                        child: Center(
                          child: Icon(
                            Icons.broken_image_rounded,
                            color: context.saas.textTertiary,
                            size: 36,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 6,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${data.activeFotoIndex + 1} / ${data.fotos.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _SectionBadge(
                      label: 'Opción ${index + 1}',
                      color: context.saas.warning,
                      icon: Icons.hotel_rounded,
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => _duplicarHotel(index),
                      icon: Icon(
                        Icons.copy_rounded,
                        color: context.saas.brand600,
                        size: 20,
                      ),
                      tooltip: 'Duplicar hotel',
                      splashRadius: 18,
                    ),
                    _RemoveButton(onTap: () => _removeHotel(index)),
                  ],
                ),
                const SizedBox(height: 14),

                PremiumTextField(
                  controller: data.nombreCtrl,
                  label: 'Nombre del Hotel *',
                  icon: Icons.hotel_rounded,
                ),
                const SizedBox(height: 12),

                PremiumTextField(
                  controller: data.tipoHabitacionCtrl,
                  label: 'Tipo de Habitación',
                  icon: Icons.bed_rounded,
                  validator: (_) => null,
                ),
                const SizedBox(height: 14),

                // Qué incluye — multi-select chips
                const _FieldLabel(label: 'Qué Incluye'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _incluyeOpciones.map((option) {
                    final sel = data.queIncluye.contains(option);
                    return GestureDetector(
                      onTap: () => _toggleIncluye(data, option),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: sel
                              ? context.saas.brand600
                              : context.saas.bgSubtle,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: sel
                                ? context.saas.brand600
                                : context.saas.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (sel) ...[
                              const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 13,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              option,
                              style: TextStyle(
                                color: sel
                                    ? Colors.white
                                    : context.saas.textSecondary,
                                fontSize: 12,
                                fontWeight: sel
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                if (data.queIncluye.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${data.queIncluye.length} seleccionado(s)',
                    style: TextStyle(
                      color: context.saas.brand600,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // Fechas
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final wide = constraints.maxWidth > 500;
                    Future<void> elegirFechas() async {
                      final r = await _pickDateRange(
                        helpText: 'Entrada y salida del hotel',
                        start: data.fechaEntrada,
                        end: data.fechaSalida,
                      );
                      if (r == null || !mounted) return;
                      setState(() {
                        data.fechaEntrada = r.start;
                        data.fechaSalida = r.end;
                      });
                    }

                    final entrada = _PickerField(
                      label: 'Fecha de Entrada',
                      value: data.fechaEntrada != null
                          ? _dateFmt.format(data.fechaEntrada!)
                          : null,
                      icon: Icons.login_rounded,
                      hint: 'Seleccionar fecha',
                      onTap: elegirFechas,
                    );
                    final salida = _PickerField(
                      label: 'Fecha de Salida',
                      value: data.fechaSalida != null
                          ? _dateFmt.format(data.fechaSalida!)
                          : null,
                      icon: Icons.logout_rounded,
                      hint: 'Seleccionar fecha',
                      onTap: elegirFechas,
                    );
                    return wide
                        ? Row(
                            children: [
                              Expanded(child: entrada),
                              const SizedBox(width: 12),
                              Expanded(child: salida),
                            ],
                          )
                        : Column(
                            children: [
                              entrada,
                              const SizedBox(height: 12),
                              salida,
                            ],
                          );
                  },
                ),
                const SizedBox(height: 12),

                // Horas entrada/salida
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final wide = constraints.maxWidth > 500;
                    final horaEntrada = PremiumTextField(
                      controller: data.horaEntradaCtrl,
                      label: 'Hora de Entrada *',
                      icon: Icons.access_time_rounded,
                    );
                    final horaSalida = PremiumTextField(
                      controller: data.horaSalidaCtrl,
                      label: 'Hora de Salida *',
                      icon: Icons.access_time_outlined,
                    );
                    return wide
                        ? Row(
                            children: [
                              Expanded(child: horaEntrada),
                              const SizedBox(width: 12),
                              Expanded(child: horaSalida),
                            ],
                          )
                        : Column(
                            children: [
                              horaEntrada,
                              const SizedBox(height: 12),
                              horaSalida,
                            ],
                          );
                  },
                ),
                const SizedBox(height: 12),

                // Precios
                PremiumTextField(
                  controller: data.precioTotalCtrl,
                  label: 'Precio total del paquete *',
                  icon: Icons.attach_money_rounded,
                  inputFormatters: [ThousandsSeparatorInputFormatter()],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
                const SizedBox(height: 8),
                // Toggle modo detallado
                GestureDetector(
                  onTap: () => setState(() {
                    data.mostrarDetalle = !data.mostrarDetalle;
                    if (!data.mostrarDetalle) {
                      data.precioAdultoCtrl.clear();
                      data.precioMenorCtrl.clear();
                    }
                  }),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        data.mostrarDetalle
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 16,
                        color: context.saas.brand600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        data.mostrarDetalle
                            ? 'Ocultar desglose por tipo de pasajero'
                            : 'Desglosar por tipo de pasajero (opcional)',
                        style: TextStyle(
                          color: context.saas.brand600,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (data.mostrarDetalle) ...[
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (ctx, constraints) {
                      final wide = constraints.maxWidth > 400;
                      final adultoField = PremiumTextField(
                        controller: data.precioAdultoCtrl,
                        label: 'Precio por Adulto',
                        icon: Icons.person_rounded,
                        inputFormatters: [ThousandsSeparatorInputFormatter()],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (_) => null,
                      );
                      final menorField = PremiumTextField(
                        controller: data.precioMenorCtrl,
                        label: 'Precio por Menor',
                        icon: Icons.child_care_rounded,
                        inputFormatters: [ThousandsSeparatorInputFormatter()],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (_) => null,
                      );
                      return wide
                          ? Row(
                              children: [
                                Expanded(child: adultoField),
                                const SizedBox(width: 12),
                                Expanded(child: menorField),
                              ],
                            )
                          : Column(
                              children: [
                                adultoField,
                                const SizedBox(height: 12),
                                menorField,
                              ],
                            );
                    },
                  ),
                ],
                const SizedBox(height: 12),

                PremiumTextField(
                  controller: data.notasCtrl,
                  label: 'Notas adicionales del hotel',
                  icon: Icons.notes_rounded,
                  maxLines: 2,
                  validator: (_) => null,
                ),
                const SizedBox(height: 12),

                // Fotos del hotel — galería multi-imagen
                const _FieldLabel(label: 'Fotos del Hotel'),
                const SizedBox(height: 8),
                if (data.fotos.isNotEmpty) ...[
                  SizedBox(
                    height: 52,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: data.fotos.length,
                      separatorBuilder: (_, i) => const SizedBox(width: 6),
                      itemBuilder: (context, i) {
                        final isActive = i == data.activeFotoIndex;
                        return GestureDetector(
                          onTap: () => setState(() {
                            data.activeFotoIndex = i;
                            data.fotoUrlCtrl.text = data.fotos[i];
                          }),
                          child: Stack(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color: isActive
                                        ? context.saas.warning
                                        : context.saas.border,
                                    width: isActive ? 2.5 : 1,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.network(
                                    data.fotos[i],
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, e) =>
                                        Container(
                                          color: context.saas.bgSubtle,
                                          child: Icon(
                                            Icons.broken_image_rounded,
                                            color: context.saas.textTertiary,
                                            size: 18,
                                          ),
                                        ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 1,
                                right: 1,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    data.fotos.removeAt(i);
                                    if (data.activeFotoIndex >=
                                            data.fotos.length &&
                                        data.fotos.isNotEmpty) {
                                      data.activeFotoIndex =
                                          data.fotos.length - 1;
                                    }
                                  }),
                                  child: Container(
                                    width: 15,
                                    height: 15,
                                    decoration: BoxDecoration(
                                      color: context.saas.danger,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white,
                                      size: 9,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: PremiumTextField(
                        controller: data.fotoUrlCtrl,
                        label: 'URL de foto',
                        icon: Icons.link_rounded,
                        validator: (_) => null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _GaleriaButton(
                      onPressed: () async {
                        final url = await GalleryPickerDialog.show(
                          context,
                          isAdmin: true,
                        );
                        if (url != null && mounted) {
                          setState(() {
                            if (!data.fotos.contains(url)) {
                              data.fotos.add(url);
                              data.activeFotoIndex = data.fotos.length - 1;
                            }
                            data.fotoUrlCtrl.clear();
                          });
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    _AddButton(
                      label: 'Agregar',
                      onTap: () {
                        final url = data.fotoUrlCtrl.text.trim();
                        if (url.isEmpty) return;
                        setState(() {
                          data.fotos.add(url);
                          data.activeFotoIndex = data.fotos.length - 1;
                          data.fotoUrlCtrl.clear();
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Adicionales ───────────────────────────────────────────────────────────
  Widget _buildAdicionalesSection() {
    return PremiumSectionCard(
      title: 'ADICIONALES',
      icon: Icons.add_circle_outline_rounded,
      children: [
        if (_adicionales.isEmpty)
          const PremiumEmptyIndicator(
            msg:
                'Sin adicionales. Agrega servicios o ítems extras con su precio.',
            icon: Icons.playlist_add_rounded,
          ),
        ..._adicionales.asMap().entries.map(
          (e) => _buildAdicionalCard(e.key, e.value),
        ),
        const SizedBox(height: 8),
        _OutlineAddButton(
          label: 'Agregar Adicional',
          icon: Icons.add_rounded,
          onTap: _addAdicional,
        ),
      ],
    );
  }

  Widget _buildAdicionalCard(int index, _AdicionalData data) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.saas.bgSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.saas.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SectionBadge(
                label: 'Adicional ${index + 1}',
                color: const Color(0xFF7C3AED),
                icon: Icons.extension_rounded,
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => setState(
                  () => data.esSeleccionable = !data.esSeleccionable,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: !data.esSeleccionable
                        ? context.saas.success.withValues(alpha: 0.12)
                        : context.saas.textTertiary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: !data.esSeleccionable
                          ? context.saas.success.withValues(alpha: 0.4)
                          : context.saas.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        !data.esSeleccionable
                            ? Icons.lock_rounded
                            : Icons.lock_open_rounded,
                        size: 10,
                        color: !data.esSeleccionable
                            ? context.saas.success
                            : context.saas.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        !data.esSeleccionable ? 'Incluido' : 'Seleccionable',
                        style: TextStyle(
                          color: !data.esSeleccionable
                              ? context.saas.success
                              : context.saas.textTertiary,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (data.esSeleccionable)
                _RemoveButton(onTap: () => _removeAdicional(index)),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (ctx, constraints) {
              final wide = constraints.maxWidth > 500;
              return wide
                  ? Row(
                      children: [
                        Expanded(
                          child: PremiumTextField(
                            controller: data.nombreCtrl,
                            label: 'Nombre *',
                            icon: Icons.label_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 180,
                          child: PremiumTextField(
                            controller: data.precioCtrl,
                            label: 'Precio *',
                            icon: Icons.attach_money_rounded,
                            inputFormatters: [
                              ThousandsSeparatorInputFormatter(),
                            ],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        PremiumTextField(
                          controller: data.nombreCtrl,
                          label: 'Nombre *',
                          icon: Icons.label_rounded,
                        ),
                        const SizedBox(height: 12),
                        PremiumTextField(
                          controller: data.precioCtrl,
                          label: 'Precio *',
                          icon: Icons.attach_money_rounded,
                          inputFormatters: [ThousandsSeparatorInputFormatter()],
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                      ],
                    );
            },
          ),
          const SizedBox(height: 12),
          PremiumTextField(
            controller: data.descripcionCtrl,
            label: 'Descripción',
            icon: Icons.notes_rounded,
            maxLines: 2,
            validator: (_) => null,
          ),
        ],
      ),
    );
  }

  // ── Itinerario ────────────────────────────────────────────────────────────
  Widget _buildItinerarioSection() {
    return PremiumSectionCard(
      title: 'ITINERARIO',
      icon: Icons.route_rounded,
      children: [
        if (_dias.isEmpty)
          const PremiumEmptyIndicator(
            msg:
                'Opcional. Agrega los días del viaje con un título y lo que se hace cada día.',
            icon: Icons.calendar_view_day_rounded,
          ),
        ..._dias.asMap().entries.map((e) => _buildDiaCard(e.key, e.value)),
        const SizedBox(height: 8),
        _OutlineAddButton(
          label: 'Agregar día',
          icon: Icons.add_rounded,
          onTap: _addDia,
        ),
      ],
    );
  }

  Widget _buildDiaCard(int index, _DiaItinerarioData dia) {
    final inicio = _inicioItinerario;
    final fecha = inicio == null
        ? null
        : DateFormat(
            'EEE d MMM yyyy',
            'es_CO',
          ).format(inicio.add(Duration(days: index)));
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.saas.bgSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.saas.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SectionBadge(
                label: 'Día ${index + 1}',
                color: const Color(0xFF0B2A6B),
                icon: Icons.today_rounded,
              ),
              if (fecha != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    fecha,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.saas.textTertiary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              _RemoveButton(onTap: () => _removeDia(index)),
            ],
          ),
          const SizedBox(height: 12),
          PremiumTextField(
            controller: dia.tituloCtrl,
            label: 'Título del día (ej. Llegada a El Cairo)',
            icon: Icons.title_rounded,
            validator: (_) => null,
          ),
          const SizedBox(height: 12),
          const _FieldLabel(label: 'Descripciones'),
          const SizedBox(height: 8),
          ...dia.descripciones.asMap().entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: PremiumTextField(
                      controller: e.value,
                      label: 'Descripción ${e.key + 1}',
                      icon: Icons.notes_rounded,
                      maxLines: 2,
                      validator: (_) => null,
                    ),
                  ),
                  if (dia.descripciones.length > 1)
                    _RemoveButton(onTap: () => _removeDescripcion(dia, e.key)),
                ],
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => _addDescripcion(dia),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Agregar descripción'),
          ),
        ],
      ),
    );
  }

  // ── Condiciones generales ─────────────────────────────────────────────────
  Widget _buildCondicionesGeneralesSection() {
    return PremiumSectionCard(
      title: 'CONDICIONES GENERALES',
      icon: Icons.gavel_rounded,
      children: [
        PremiumTextField(
          controller: _condicionesCtrl,
          label: 'Condiciones y términos del paquete',
          icon: Icons.article_rounded,
          maxLines: 6,
          validator: (_) => null,
        ),
      ],
    );
  }

  // ── Resumen de costos ─────────────────────────────────────────────────────
  Widget _buildResumenCostos() {
    final priceFmt = NumberFormat('#,##0', 'es_CO');

    // Vuelos con costo
    final vuelosConCosto = _vuelos.where((v) => _costoVuelo(v) > 0).toList();

    // Hoteles con costo
    final hotelesConCosto = _hoteles.where((h) {
      return _parsePrice(h.precioTotalCtrl.text.trim()) > 0;
    }).toList();

    // Filas de adicionales con precio (siempre incluidas)
    final adicionalRows = _adicionales
        .where((a) => _parsePrice(a.precioCtrl.text.trim()) > 0)
        .map((a) {
          final precio = _parsePrice(a.precioCtrl.text.trim());
          final nombre = a.nombreCtrl.text.trim();
          return _ResumenFila(
            icono: Icons.extension_rounded,
            color: const Color(0xFF7C3AED),
            label: nombre.isNotEmpty
                ? nombre
                : 'Adicional ${_adicionales.indexOf(a) + 1}',
            sublabel: null,
            valor: precio,
          );
        })
        .toList();

    // Total: solo items seleccionados + todos los adicionales
    double total = 0;
    for (final v in vuelosConCosto) {
      if (_selectedVuelos.contains(v)) {
        total += _costoVuelo(v);
      }
    }
    for (final h in hotelesConCosto) {
      if (_selectedHoteles.contains(h)) {
        total += _parsePrice(h.precioTotalCtrl.text.trim());
      }
    }
    for (final f in adicionalRows) {
      total += f.valor;
    }

    final hayDatos =
        vuelosConCosto.isNotEmpty ||
        hotelesConCosto.isNotEmpty ||
        adicionalRows.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: context.saas.bgCanvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.saas.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: context.saas.bgSubtle,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              border: Border(
                bottom: BorderSide(color: context.saas.border),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: context.saas.brand600.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.calculate_rounded,
                    color: context.saas.brand600,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'RESUMEN DE COSTOS',
                    style: TextStyle(
                      color: context.saas.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                Text(
                  'Selecciona los que incluir',
                  style: TextStyle(
                    color: context.saas.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),

          if (!hayDatos)
            const Padding(
              padding: EdgeInsets.all(24),
              child: PremiumEmptyIndicator(
                msg:
                    'Agrega costos en vuelos, hoteles o adicionales para ver el resumen.',
                icon: Icons.receipt_long_outlined,
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // Vuelos con checkbox
                  if (vuelosConCosto.isNotEmpty) ...[
                    const _ResumenGrupoHeader(
                      label: 'Vuelos',
                      icon: Icons.flight_rounded,
                    ),
                    const SizedBox(height: 8),
                    ...vuelosConCosto.map((v) {
                      final costo = _costoVuelo(v);
                      final pax =
                          int.tryParse(v.numeroPasajerosCtrl.text.trim()) ?? 1;
                      final origen = v.origenCtrl.text.trim();
                      final destino = v.destinoCtrl.text.trim();
                      final label = _precioTotalVuelos
                          ? 'Itinerario completo (ida y regreso)'
                          : origen.isNotEmpty && destino.isNotEmpty
                          ? '$origen → $destino'
                          : origen.isNotEmpty
                          ? origen
                          : 'Vuelo ${_vuelos.indexOf(v) + 1}';
                      final selected = _selectedVuelos.contains(v);
                      return _ResumenFilaSeleccionable(
                        fila: _ResumenFila(
                          icono: Icons.flight_rounded,
                          color: const Color(0xFF2563EB),
                          label: label,
                          sublabel: _precioTotalVuelos
                              ? '$pax pax'
                              : '$pax pax · ${v.tipoVuelo == 'ida' ? 'Ida' : 'Vuelta'}',
                          valor: costo,
                        ),
                        priceFmt: priceFmt,
                        selected: selected,
                        onChanged: (val) => setState(() {
                          if (val == true) {
                            _selectedVuelos.add(v);
                          } else {
                            _selectedVuelos.remove(v);
                          }
                        }),
                      );
                    }),
                    const SizedBox(height: 12),
                  ],
                  // Hoteles con checkbox
                  if (hotelesConCosto.isNotEmpty) ...[
                    const _ResumenGrupoHeader(
                      label: 'Hoteles',
                      icon: Icons.hotel_rounded,
                    ),
                    const SizedBox(height: 8),
                    ...hotelesConCosto.map((h) {
                      final valor = _parsePrice(h.precioTotalCtrl.text.trim());
                      final nombre = h.nombreCtrl.text.trim();
                      final selected = _selectedHoteles.contains(h);
                      return _ResumenFilaSeleccionable(
                        fila: _ResumenFila(
                          icono: Icons.hotel_rounded,
                          color: const Color(0xFFF59E0B),
                          label: nombre.isNotEmpty
                              ? nombre
                              : 'Hotel ${_hoteles.indexOf(h) + 1}',
                          sublabel: h.tipoHabitacionCtrl.text,
                          valor: valor,
                        ),
                        priceFmt: priceFmt,
                        selected: selected,
                        onChanged: (val) => setState(() {
                          if (val == true) {
                            _selectedHoteles.add(h);
                          } else {
                            _selectedHoteles.remove(h);
                          }
                        }),
                      );
                    }),
                    const SizedBox(height: 12),
                  ],
                  // Adicionales (siempre incluidos, sin checkbox)
                  if (adicionalRows.isNotEmpty) ...[
                    const _ResumenGrupoHeader(
                      label: 'Adicionales',
                      icon: Icons.extension_rounded,
                    ),
                    const SizedBox(height: 8),
                    ...adicionalRows.map(
                      (f) => _ResumenFilaWidget(fila: f, priceFmt: priceFmt),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Total
                  Divider(color: context.saas.border, height: 1),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: context.saas.brand600,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.receipt_rounded,
                          color: Colors.white,
                          size: 15,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'COSTO TOTAL',
                          style: TextStyle(
                            color: context.saas.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Text(
                        '\$ ${priceFmt.format(total)}',
                        style: TextStyle(
                          color: context.saas.brand600,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Vistas de la propuesta ────────────────────────────────────────────────
  Widget _buildVistasSection() {
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a', 'es_CO');

    return Container(
      decoration: BoxDecoration(
        color: context.saas.bgCanvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.saas.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: context.saas.bgSubtle,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              border: Border(bottom: BorderSide(color: context.saas.border)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: context.saas.brand600.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.visibility_rounded,
                    color: context.saas.brand600,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'VISTAS DE LA PROPUESTA',
                    style: TextStyle(
                      color: context.saas.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                if (_loadingVistas)
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.saas.brand600,
                    ),
                  )
                else if (_totalVistas != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: context.saas.brand600.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$_totalVistas vista${_totalVistas != 1 ? 's' : ''}',
                      style: TextStyle(
                        color: context.saas.brand600,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: _loadingVistas
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.saas.brand600,
                      ),
                    ),
                  )
                : _vistas.isEmpty
                    ? Column(
                        children: [
                          if (_ultimaVista != null || _primeraVista != null) ...[
                            _buildVistasStats(dateFmt),
                            const SizedBox(height: 16),
                          ],
                          const PremiumEmptyIndicator(
                            msg: 'Esta propuesta aún no ha sido vista por el cliente.',
                            icon: Icons.visibility_off_outlined,
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          _buildVistasStats(dateFmt),
                          const SizedBox(height: 16),
                          ..._vistas.map((v) => _buildVistaRow(v, dateFmt)),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildVistasStats(DateFormat dateFmt) {
    return Row(
      children: [
        if (_primeraVista != null)
          Expanded(
            child: _VistaStatChip(
              icon: Icons.first_page_rounded,
              label: 'Primera vista',
              value: dateFmt.format(_primeraVista!.toLocal()),
              color: context.saas.textSecondary,
            ),
          ),
        if (_primeraVista != null && _ultimaVista != null)
          const SizedBox(width: 12),
        if (_ultimaVista != null)
          Expanded(
            child: _VistaStatChip(
              icon: Icons.access_time_rounded,
              label: 'Última vista',
              value: dateFmt.format(_ultimaVista!.toLocal()),
              color: context.saas.success,
            ),
          ),
      ],
    );
  }

  Widget _buildVistaRow(VistaRespuesta v, DateFormat dateFmt) {
    final ua = v.userAgent.toLowerCase();
    final isPhone = ua.contains('iphone') || ua.contains('android') || ua.contains('mobile');
    final deviceIcon = isPhone ? Icons.phone_android_rounded : Icons.computer_rounded;
    final deviceLabel = isPhone ? 'Móvil' : 'Escritorio';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.saas.bgSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.saas.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: context.saas.brand600.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(deviceIcon, color: context.saas.brand600, size: 14),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateFmt.format(v.createdAt.toLocal()),
                  style: TextStyle(
                    color: context.saas.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 11, color: context.saas.textTertiary),
                    const SizedBox(width: 3),
                    Text(
                      v.ip,
                      style: TextStyle(
                        color: context.saas.textTertiary,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.devices_rounded, size: 11, color: context.saas.textTertiary),
                    const SizedBox(width: 3),
                    Text(
                      deviceLabel,
                      style: TextStyle(
                        color: context.saas.textTertiary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Link para compartir ───────────────────────────────────────────────────
  Widget _buildLinkCard(String token) {
    final link = ApiConstants.propuestaUrl(token);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.saas.brand50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.saas.brand600.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: context.saas.brand600.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.link_rounded,
                  color: context.saas.brand600,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'ENLACE PARA COMPARTIR',
                style: TextStyle(
                  color: context.saas.brand600,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: context.saas.bgCanvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.saas.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    link,
                    style: TextStyle(
                      color: context.saas.textSecondary,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: link));

                    SaasSnackBar.showSuccess(
                      context,
                      'Enlace copiado al portapapeles',
                    );
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: context.saas.brand600,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_rounded, color: Colors.white, size: 14),
                        SizedBox(width: 5),
                        Text(
                          'Copiar',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () async {
              final uri = Uri.parse(link);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            borderRadius: BorderRadius.circular(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.open_in_new_rounded,
                  color: context.saas.brand600,
                  size: 14,
                ),
                const SizedBox(width: 5),
                Text(
                  'Abrir en navegador',
                  style: TextStyle(
                    color: context.saas.brand600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Divider(color: context.saas.border, height: 1),
          const SizedBox(height: 10),
          InkWell(
            onTap: _downloadingPdf ? null : () => _downloadPdf(token),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFDC2626).withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_downloadingPdf)
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFDC2626),
                      ),
                    )
                  else
                    const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Color(0xFFDC2626),
                      size: 16,
                    ),
                  const SizedBox(width: 8),
                  Text(
                    _downloadingPdf ? 'Generando PDF...' : 'Descargar PDF',
                    style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Resumen de costos helpers ─────────────────────────────────────────────────

class _ResumenFila {
  final IconData icono;
  final Color color;
  final String label;
  final String? sublabel;
  final double valor;
  const _ResumenFila({
    required this.icono,
    required this.color,
    required this.label,
    required this.sublabel,
    required this.valor,
  });
}

class _ResumenGrupoHeader extends StatelessWidget {
  final String label;
  final IconData icon;
  const _ResumenGrupoHeader({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13, color: context.saas.textTertiary),
        const SizedBox(width: 6),
        Text(
          label.toUpperCase(),
          style: TextStyle(
            color: context.saas.textTertiary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }
}

class _ResumenFilaWidget extends StatelessWidget {
  final _ResumenFila fila;
  final NumberFormat priceFmt;
  const _ResumenFilaWidget({required this.fila, required this.priceFmt});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: fila.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(fila.icono, color: fila.color, size: 13),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fila.label,
                  style: TextStyle(
                    color: context.saas.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (fila.sublabel != null)
                  Text(
                    fila.sublabel!,
                    style: TextStyle(
                      color: context.saas.textTertiary,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '\$ ${priceFmt.format(fila.valor)}',
            style: TextStyle(
              color: context.saas.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResumenFilaSeleccionable extends StatelessWidget {
  final _ResumenFila fila;
  final NumberFormat priceFmt;
  final bool selected;
  final ValueChanged<bool?> onChanged;
  const _ResumenFilaSeleccionable({
    required this.fila,
    required this.priceFmt,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: () => onChanged(!selected),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? fila.color.withValues(alpha: 0.06)
                : context.saas.bgSubtle,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? fila.color.withValues(alpha: 0.3)
                  : context.saas.border,
            ),
          ),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: onChanged,
                activeColor: fila.color,
                side: BorderSide(color: fila.color.withValues(alpha: 0.5)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: fila.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(fila.icono, color: fila.color, size: 13),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fila.label,
                      style: TextStyle(
                        color: selected
                            ? context.saas.textPrimary
                            : context.saas.textTertiary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (fila.sublabel != null && fila.sublabel!.isNotEmpty)
                      Text(
                        fila.sublabel!,
                        style: TextStyle(
                          color: context.saas.textTertiary,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '\$ ${priceFmt.format(fila.valor)}',
                style: TextStyle(
                  color: selected
                      ? context.saas.textPrimary
                      : context.saas.textTertiary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  decoration: selected ? null : TextDecoration.lineThrough,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared helper widgets ─────────────────────────────────────────────────────

class _GuardarPlantillaButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback onTap;

  const _GuardarPlantillaButton({
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedOpacity(
        opacity: isLoading ? 0.5 : 1.0,
        duration: const Duration(milliseconds: 200),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: context.saas.bgCanvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: context.saas.brand600.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                color: context.saas.brand600,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(
                'GUARDAR COMO PLANTILLA',
                style: TextStyle(
                  color: context.saas.brand600,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VistaStatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _VistaStatChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.saas.bgSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.saas.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: context.saas.textTertiary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CotizacionBanner extends StatelessWidget {
  final Cotizacion cotizacion;
  const _CotizacionBanner({required this.cotizacion});

  @override
  Widget build(BuildContext context) {
    final c = cotizacion;
    final fmt = DateFormat('dd MMM yyyy', 'es_CO');

    String? fmtDate(String? d) {
      if (d == null || d.isEmpty) return null;
      try {
        return fmt.format(DateTime.parse(d));
      } catch (_) {
        return d;
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: context.saas.brand50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.saas.brand600.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: context.saas.brand600.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: context.saas.brand600.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.request_quote_rounded,
                    color: context.saas.brand600,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'COTIZACIÓN A RESPONDER',
                  style: TextStyle(
                    color: context.saas.brand600,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      AppRouter.cotizacionCreate,
                      arguments: c,
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: context.saas.brand600,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: context.saas.brand600.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.visibility_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Ver Original',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.saas.brand600.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: context.saas.brand600),
                  ),
                  child: Text(
                    '#${c.id}',
                    style: TextStyle(
                      color: context.saas.brand600,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nombre
                _BannerRow(
                  icon: Icons.person_rounded,
                  label: 'Cliente',
                  value: c.nombreCompleto,
                ),
                if (c.correoElectronico != null &&
                    c.correoElectronico!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _BannerRow(
                    icon: Icons.email_rounded,
                    label: 'Correo',
                    value: c.correoElectronico!,
                  ),
                ],
                const SizedBox(height: 10),
                _BannerRow(
                  icon: Icons.phone_android_rounded,
                  label: 'WhatsApp',
                  value: c.chatId,
                ),
                if (c.asesorNombre != null && c.asesorNombre!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _BannerRow(
                    icon: Icons.support_agent_rounded,
                    label: 'Asesor',
                    value: c.asesorNombre!,
                    valueColor: context.saas.brand600,
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Divider(color: context.saas.border, height: 1),
                ),
                // Detalles plan
                _BannerRow(
                  icon: Icons.map_rounded,
                  label: 'Plan',
                  value: c.detallesPlan,
                  maxLines: 3,
                ),
                if ((c.origen != null && c.origen!.isNotEmpty) ||
                    (c.destino != null && c.destino!.isNotEmpty)) ...[
                  const SizedBox(height: 10),
                  _BannerRow(
                    icon: Icons.route_rounded,
                    label: 'Ruta',
                    value: [c.origen ?? '—', c.destino ?? '—'].join(' → '),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Divider(color: context.saas.border, height: 1),
                ),
                // Fechas y pasajeros en fila
                Row(
                  children: [
                    Expanded(
                      child: _BannerRow(
                        icon: Icons.flight_takeoff_rounded,
                        label: 'Salida',
                        value: fmtDate(c.fechaSalida) ?? '—',
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _BannerRow(
                        icon: Icons.flight_land_rounded,
                        label: 'Regreso',
                        value: fmtDate(c.fechaRegreso) ?? '—',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _BannerRow(
                        icon: Icons.people_alt_rounded,
                        label: 'Pasajeros',
                        value: '${c.numeroPasajeros}',
                      ),
                    ),
                    if (c.edadesMenores != null &&
                        c.edadesMenores!.isNotEmpty) ...[
                      const SizedBox(width: 16),
                      Expanded(
                        child: _BannerRow(
                          icon: Icons.child_care_rounded,
                          label: 'Edades menores',
                          value: c.edadesMenores!,
                        ),
                      ),
                    ],
                  ],
                ),
                if (c.especificaciones != null &&
                    c.especificaciones!.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Divider(color: context.saas.border, height: 1),
                  ),
                  _BannerRow(
                    icon: Icons.notes_rounded,
                    label: 'Notas / Especificaciones',
                    value: c.especificaciones!,
                    maxLines: 4,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final int maxLines;
  final Color? valueColor;

  const _BannerRow({
    required this.icon,
    required this.label,
    required this.value,
    this.maxLines = 1,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: maxLines > 1
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 14, color: context.saas.brand600),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  color: context.saas.textTertiary,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: valueColor ?? context.saas.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String label;
  const _FieldLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: context.saas.textSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
    );
  }
}

class _SectionBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  const _SectionBadge({
    required this.label,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RemoveButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(
        Icons.delete_outline_rounded,
        color: context.saas.danger,
        size: 20,
      ),
      tooltip: 'Eliminar',
      splashRadius: 18,
    );
  }
}

class _GaleriaButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _GaleriaButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: context.saas.brand600),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.photo_library_rounded,
              color: context.saas.brand600,
              size: 16,
            ),
            const SizedBox(width: 5),
            Text(
              'Galería',
              style: TextStyle(
                color: context.saas.brand600,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _AddButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: context.saas.brand600,
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: context.saas.brand600.withValues(alpha: 0.2),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _OutlineAddButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _OutlineAddButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: context.saas.brand600.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: context.saas.brand600.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: context.saas.brand600, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: context.saas.brand600,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerField extends StatelessWidget {
  final String label;
  final String? value;
  final IconData icon;
  final String hint;
  final VoidCallback onTap;

  const _PickerField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.hint = 'Seleccionar...',
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: context.saas.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: context.saas.bgCanvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.saas.border),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: hasValue
                      ? context.saas.brand600
                      : context.saas.textTertiary,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasValue ? value! : hint,
                    style: TextStyle(
                      color: hasValue
                          ? context.saas.textPrimary
                          : context.saas.textTertiary,
                      fontSize: 14,
                    ),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: context.saas.textTertiary,
                  size: 18,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Aerolínea picker dialog ───────────────────────────────────────────────────

class _AerolineaPickerDialog extends StatefulWidget {
  final List<Aerolinea> aerolineas;
  const _AerolineaPickerDialog({required this.aerolineas});

  @override
  State<_AerolineaPickerDialog> createState() => _AerolineaPickerDialogState();
}

class _AerolineaPickerDialogState extends State<_AerolineaPickerDialog> {
  final _searchCtrl = TextEditingController();
  List<Aerolinea> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = widget.aerolineas;
    _searchCtrl.addListener(_onSearch);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearch() {
    final q = _searchCtrl.text.toLowerCase();
    setState(() {
      _filtered = widget.aerolineas
          .where(
            (a) =>
                a.nombre.toLowerCase().contains(q) ||
                a.codigoIata.toLowerCase().contains(q),
          )
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            color: context.saas.bgApp,
            constraints: const BoxConstraints(maxHeight: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: context.saas.border),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.business_rounded,
                        color: context.saas.brand600,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Seleccionar Aerolínea',
                          style: TextStyle(
                            color: context.saas.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: context.saas.textTertiary,
                        ),
                        onPressed: () => Navigator.pop(context),
                        splashRadius: 18,
                      ),
                    ],
                  ),
                ),
                // Search
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: _searchCtrl,
                    style: TextStyle(
                      color: context.saas.textPrimary,
                      fontSize: 14,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Buscar por nombre o código IATA...',
                      hintStyle: TextStyle(
                        color: context.saas.textTertiary,
                        fontSize: 13,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: context.saas.brand600,
                        size: 20,
                      ),
                      filled: true,
                      fillColor: context.saas.bgSubtle,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                // List
                Flexible(
                  child: _filtered.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(40),
                          child: PremiumEmptyIndicator(
                            msg: 'No se encontraron aerolíneas',
                            icon: Icons.search_off_rounded,
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _filtered.length,
                          itemBuilder: (context, i) {
                            final a = _filtered[i];
                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => Navigator.pop(context, a),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: context.saas.border,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      _AerolineaLogo(aerolinea: a, size: 40),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              a.nombre,
                                              style: TextStyle(
                                                color: context.saas.textPrimary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14,
                                              ),
                                            ),
                                            Text(
                                              a.pais ?? 'Internacional',
                                              style: TextStyle(
                                                color:
                                                    context.saas.textSecondary,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: context.saas.brand50,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          a.codigoIata,
                                          style: TextStyle(
                                            color: context.saas.brand600,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Aerolínea logo ────────────────────────────────────────────────────────────

class _AerolineaLogo extends StatelessWidget {
  final Aerolinea aerolinea;
  final double size;
  const _AerolineaLogo({required this.aerolinea, this.size = 36});

  @override
  Widget build(BuildContext context) {
    final inner = size - 12;
    final hasLogo = aerolinea.logoUrl != null && aerolinea.logoUrl!.isNotEmpty;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: context.saas.bgApp,
        borderRadius: BorderRadius.circular(size * 0.22),
        border: Border.all(color: context.saas.border),
      ),
      child: hasLogo
          ? ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: buildPlatformNetworkImage(
                aerolinea.logoUrl!,
                height: inner,
                fit: BoxFit.contain,
              ),
            )
          : _IataBadge(iata: aerolinea.codigoIata, size: inner),
    );
  }
}

class _TipoVueloToggle extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _TipoVueloToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.saas.bgSubtle,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.saas.border),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _btn(context, 'ida', Icons.flight_takeoff_rounded, 'Ida'),
          _btn(context, 'vuelta', Icons.flight_land_rounded, 'Vuelta'),
        ],
      ),
    );
  }

  Widget _btn(BuildContext context, String tipo, IconData icon, String label) {
    final sel = value == tipo;
    return GestureDetector(
      onTap: () => onChanged(tipo),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: sel ? context.saas.brand600 : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: sel ? Colors.white : context.saas.textTertiary,
              size: 13,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: sel ? Colors.white : context.saas.textTertiary,
                fontSize: 11,
                fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Live preview dialog ───────────────────────────────────────────────────────

class _PreviewItinerario extends StatelessWidget {
  final RespuestaCotizacion respuesta;
  const _PreviewItinerario({required this.respuesta});

  /// Día 1 = fecha del vuelo de ida o, si no hay, del primer check-in.
  DateTime? get _inicio {
    final ida = respuesta.vuelos.where(
      (v) => v.tipo == 'ida' && v.fecha.isNotEmpty,
    );
    if (ida.isNotEmpty) return DateTime.tryParse(ida.first.fecha);
    final hotel = respuesta.opcionesHotel.where(
      (h) => h.fechaEntrada.isNotEmpty,
    );
    return hotel.isNotEmpty
        ? DateTime.tryParse(hotel.first.fechaEntrada)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final inicio = _inicio;
    final fmt = DateFormat('EEE d MMM', 'es_CO');
    final dias = respuesta.itinerario;
    return Column(
      children: [
        for (var i = 0; i < dias.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == dias.length - 1 ? 0 : 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B2A6B),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'DÍA',
                        style: TextStyle(
                          color: Color(0xFFF7B928),
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                      Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (inicio != null)
                        Text(
                          fmt
                              .format(inicio.add(Duration(days: i)))
                              .toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xFF3AAEE5),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      if (dias[i].titulo.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 4),
                          child: Text(
                            dias[i].titulo.trim(),
                            style: const TextStyle(
                              color: Color(0xFF1E3A5F),
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      for (final d in dias[i].descripciones)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 6, right: 8),
                                child: CircleAvatar(
                                  radius: 3,
                                  backgroundColor: Color(0xFF3AAEE5),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  d,
                                  style: const TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PropuestaPreviewDialog extends StatefulWidget {
  final RespuestaCotizacion respuesta;
  final Cotizacion? cotizacion;
  const _PropuestaPreviewDialog({required this.respuesta, this.cotizacion});

  @override
  State<_PropuestaPreviewDialog> createState() =>
      _PropuestaPreviewDialogState();
}

class _PropuestaPreviewDialogState extends State<_PropuestaPreviewDialog> {
  int _imgIndex = 0;
  static final _priceFmt = NumberFormat('#,##0', 'es_CO');
  static final _dateFmt = DateFormat('dd MMM yyyy', 'es_CO');

  String? _fmtDate(String? d) {
    if (d == null || d.isEmpty) return null;
    try {
      return _dateFmt.format(DateTime.parse(d));
    } catch (_) {
      return d;
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.respuesta;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: 700,
            maxHeight: MediaQuery.of(context).size.height * 0.92,
          ),
          color: const Color(0xFFF8FAFC),
          child: Column(
            children: [
              // Top bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF1E3A5F), Color(0xFF2563EB)],
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.preview_rounded,
                      color: Colors.white70,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'VISTA PREVIA DE LA PROPUESTA',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      splashRadius: 16,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                  ],
                ),
              ),
              // Content
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (r.imagenesDestino.isNotEmpty) _buildHero(r),
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (r.tituloViaje.isNotEmpty) ...[
                              Text(
                                r.tituloViaje,
                                style: const TextStyle(
                                  color: Color(0xFF1E3A5F),
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            if (widget.cotizacion != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Para: ${widget.cotizacion!.nombreCompleto}',
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (r.itinerario.isNotEmpty) ...[
                              _PreviewSectionTitle(
                                title:
                                    'ITINERARIO · ${r.itinerario.length} DÍA${r.itinerario.length > 1 ? 'S' : ''}',
                                icon: Icons.route_rounded,
                              ),
                              const SizedBox(height: 12),
                              _PreviewItinerario(respuesta: r),
                              const SizedBox(height: 24),
                            ],
                            if (r.itemsIncluidos.isNotEmpty) ...[
                              const _PreviewSectionTitle(
                                title: '¿QUÉ INCLUYE?',
                                icon: Icons.checklist_rounded,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: r.itemsIncluidos
                                    .map(
                                      (item) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFF10B981,
                                          ).withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: const Color(
                                              0xFF10B981,
                                            ).withValues(alpha: 0.3),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              color: Color(0xFF10B981),
                                              size: 13,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              item,
                                              style: const TextStyle(
                                                color: Color(0xFF065F46),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                              const SizedBox(height: 24),
                            ],
                            if (r.itemsNoIncluidos.isNotEmpty) ...[
                              const _PreviewSectionTitle(
                                title: '¿QUÉ NO INCLUYE?',
                                icon: Icons.remove_circle_outline_rounded,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: r.itemsNoIncluidos
                                    .map(
                                      (item) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFFEF4444,
                                          ).withValues(alpha: 0.07),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          border: Border.all(
                                            color: const Color(
                                              0xFFEF4444,
                                            ).withValues(alpha: 0.3),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.cancel_rounded,
                                              color: Color(0xFFEF4444),
                                              size: 13,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              item,
                                              style: const TextStyle(
                                                color: Color(0xFF7F1D1D),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                              const SizedBox(height: 24),
                            ],
                            if (r.vuelos.isNotEmpty) ...[
                              const _PreviewSectionTitle(
                                title: 'ITINERARIO DE VUELO',
                                icon: Icons.flight_rounded,
                              ),
                              const SizedBox(height: 12),
                              ...r.vuelos.map(_buildVueloTile),
                              const SizedBox(height: 24),
                            ],
                            if (r.opcionesHotel.isNotEmpty) ...[
                              const _PreviewSectionTitle(
                                title: 'OPCIONES DE HOTEL',
                                icon: Icons.hotel_rounded,
                              ),
                              const SizedBox(height: 12),
                              ...r.opcionesHotel.asMap().entries.map(
                                (e) => _buildHotelCard(e.key, e.value),
                              ),
                              const SizedBox(height: 24),
                            ],
                            if (r.adicionales.isNotEmpty) ...[
                              const _PreviewSectionTitle(
                                title: 'SERVICIOS ADICIONALES',
                                icon: Icons.add_circle_outline_rounded,
                              ),
                              const SizedBox(height: 12),
                              ...r.adicionales.map(_buildAdicionalTile),
                              const SizedBox(height: 24),
                            ],
                            if (r.condicionesGenerales.isNotEmpty) ...[
                              const _PreviewSectionTitle(
                                title: 'CONDICIONES GENERALES',
                                icon: Icons.gavel_rounded,
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Text(
                                  r.condicionesGenerales,
                                  style: const TextStyle(
                                    color: Color(0xFF475569),
                                    fontSize: 13,
                                    height: 1.6,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                            ],
                            if (r.tituloViaje.isEmpty &&
                                r.itemsIncluidos.isEmpty &&
                                r.vuelos.isEmpty &&
                                r.opcionesHotel.isEmpty)
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 48,
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.edit_note_rounded,
                                        color: Colors.grey.shade300,
                                        size: 64,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Completa el formulario para\nver la vista previa',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.grey.shade400,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero(RespuestaCotizacion r) {
    return Stack(
      children: [
        SizedBox(
          height: 220,
          width: double.infinity,
          child: Image.network(
            r.imagenesDestino[_imgIndex],
            fit: BoxFit.cover,
            errorBuilder: (context, error, _) => Container(
              color: const Color(0xFF1E3A5F),
              child: const Center(
                child: Icon(
                  Icons.broken_image_rounded,
                  color: Colors.white30,
                  size: 48,
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0x99000000)],
              ),
            ),
          ),
        ),
        if (r.imagenesDestino.length > 1)
          Positioned(
            bottom: 10,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: r.imagenesDestino.asMap().entries.map((e) {
                final active = e.key == _imgIndex;
                return GestureDetector(
                  onTap: () => setState(() => _imgIndex = e.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: active ? Colors.white : Colors.white38,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildVueloTile(VueloItinerario v) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              v.tipo == 'ida'
                  ? Icons.flight_takeoff_rounded
                  : Icons.flight_land_rounded,
              color: const Color(0xFF2563EB),
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      v.origen.isNotEmpty ? v.origen : '—',
                      style: const TextStyle(
                        color: Color(0xFF1E293B),
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    Text(
                      v.destino.isNotEmpty ? v.destino : '—',
                      style: const TextStyle(
                        color: Color(0xFF1E293B),
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (v.aerolinea.isNotEmpty)
                      Text(
                        v.aerolinea,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    if (v.aerolinea.isNotEmpty && v.numeroVuelo.isNotEmpty)
                      Text(
                        ' · ${v.numeroVuelo}',
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 12,
                        ),
                      ),
                    if (v.fecha.isNotEmpty) ...[
                      if (v.aerolinea.isNotEmpty)
                        const Text(
                          '  ·  ',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 12,
                          ),
                        ),
                      Text(
                        _fmtDate(v.fecha) ?? v.fecha,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
                if (v.horaSalida.isNotEmpty || v.horaLlegada.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${v.horaSalida.isNotEmpty ? v.horaSalida : '--:--'} → ${v.horaLlegada.isNotEmpty ? v.horaLlegada : '--:--'}',
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11,
                    ),
                  ),
                ],
                if (v.costo > 0 || v.numeroPasajeros > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (v.costo > 0) ...[
                        const Icon(
                          Icons.attach_money_rounded,
                          size: 13,
                          color: Color(0xFF10B981),
                        ),
                        Text(
                          _priceFmt.format(v.costo),
                          style: const TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (v.numeroPasajeros > 0) ...[
                        const Icon(
                          Icons.people_alt_rounded,
                          size: 13,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${v.numeroPasajeros} pax',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: v.tipo == 'ida'
                  ? const Color(0xFF2563EB).withValues(alpha: 0.1)
                  : const Color(0xFF7C3AED).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              v.tipo == 'ida' ? 'Ida' : 'Vuelta',
              style: TextStyle(
                color: v.tipo == 'ida'
                    ? const Color(0xFF2563EB)
                    : const Color(0xFF7C3AED),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHotelCard(int index, OpcionHotel h) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (h.fotos.isNotEmpty)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              child: SizedBox(
                height: 140,
                width: double.infinity,
                child: Image.network(
                  h.fotos.first,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, _) => Container(
                    color: const Color(0xFFF1F5F9),
                    child: const Center(
                      child: Icon(
                        Icons.hotel_rounded,
                        color: Color(0xFFCBD5E1),
                        size: 40,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        h.nombre.isNotEmpty ? h.nombre : 'Hotel ${index + 1}',
                        style: const TextStyle(
                          color: Color(0xFF1E293B),
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        h.tipoHabitacion,
                        style: const TextStyle(
                          color: Color(0xFFB45309),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                if (h.fechaEntrada.isNotEmpty || h.fechaSalida.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 13,
                        color: Color(0xFF94A3B8),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${_fmtDate(h.fechaEntrada) ?? '—'} → ${_fmtDate(h.fechaSalida) ?? '—'}',
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
                if (h.queIncluye.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: h.queIncluye
                        .map(
                          (q) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              q,
                              style: const TextStyle(
                                color: Color(0xFF065F46),
                                fontSize: 11,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (h.precioAdulto > 0 || h.precioTotal > 0) ...[
                  const SizedBox(height: 12),
                  const Divider(color: Color(0xFFE2E8F0), height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (h.precioAdulto > 0)
                        Expanded(
                          child: _PriceChip(
                            label: 'Por adulto',
                            price: h.precioAdulto,
                            fmt: _priceFmt,
                          ),
                        ),
                      if (h.precioMenor > 0) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _PriceChip(
                            label: 'Por menor',
                            price: h.precioMenor,
                            fmt: _priceFmt,
                          ),
                        ),
                      ],
                      if (h.precioTotal > 0) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _PriceChip(
                            label: 'Total',
                            price: h.precioTotal,
                            fmt: _priceFmt,
                            highlight: true,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdicionalTile(AdicionalViaje a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.extension_rounded,
              color: Color(0xFF7C3AED),
              size: 16,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.nombre,
                  style: const TextStyle(
                    color: Color(0xFF1E293B),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                if (a.descripcion.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    a.descripcion,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (a.precio > 0)
            Text(
              '\$ ${_priceFmt.format(a.precio)}',
              style: const TextStyle(
                color: Color(0xFF1E3A5F),
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
        ],
      ),
    );
  }
}

class _PreviewSectionTitle extends StatelessWidget {
  final String title;
  final IconData icon;
  const _PreviewSectionTitle({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF1E3A5F).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: const Color(0xFF1E3A5F), size: 15),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF1E3A5F),
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
      ],
    );
  }
}

class _PriceChip extends StatelessWidget {
  final String label;
  final double price;
  final NumberFormat fmt;
  final bool highlight;
  const _PriceChip({
    required this.label,
    required this.price,
    required this.fmt,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFF1E3A5F) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? const Color(0xFF1E3A5F) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: highlight ? Colors.white70 : const Color(0xFF94A3B8),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '\$ ${fmt.format(price)}',
            style: TextStyle(
              color: highlight ? Colors.white : const Color(0xFF1E3A5F),
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _IataBadge extends StatelessWidget {
  final String iata;
  final double size;
  const _IataBadge({required this.iata, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.saas.brand50,
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: Text(
        iata,
        style: TextStyle(
          color: context.saas.brand600,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
          letterSpacing: -0.5,
        ),
      ),
    );
  }
}
