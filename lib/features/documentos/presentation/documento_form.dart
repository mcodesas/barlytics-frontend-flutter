import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/documentos_api.dart';
import '../domain/documento.dart';
import 'soporte_documento.dart';

class DocumentoForm extends StatefulWidget {
  const DocumentoForm({
    super.key,
    required this.sucursal,
    required this.guardar,
    this.original,
    this.renovar = false,
  });

  final String sucursal;
  final Documento? original;
  final bool renovar;
  final Future<void> Function(Map<String, String>, Uint8List?) guardar;

  @override
  State<DocumentoForm> createState() => _DocumentoFormState();
}

class _DocumentoFormState extends State<DocumentoForm> {
  final _form = GlobalKey<FormState>();
  final _campos = <String, String>{};
  final _scroll = ScrollController();
  DateTime? _expedicion;
  DateTime? _vencimiento;
  AdjuntoDocumento? _adjunto;
  bool _guardando = false;
  bool _leyendo = false;
  String? _error;
  String? _errorArchivo;

  bool get _ocupado => _guardando || _leyendo;
  bool get _camara => kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (!widget.renovar) {
      _expedicion = widget.original?.expedicion;
      _vencimiento = widget.original?.vencimiento;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha(bool vence) async {
    FocusScope.of(context).unfocus();
    final fecha = await showDatePicker(
      context: context,
      helpText: vence ? 'Fecha de vencimiento' : 'Fecha de expedición',
      initialDate: (vence ? _vencimiento : _expedicion) ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
    );
    if (!mounted || fecha == null) return;
    _actualizarFecha(vence, fecha);
  }

  void _actualizarFecha(bool vence, DateTime? nueva) {
    setState(() {
      if (vence) {
        _vencimiento = nueva;
      } else {
        _expedicion = nueva;
      }
      _error = null;
    });
  }

  Future<void> _leer(Future<AdjuntoDocumento?> Function() seleccionar) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _leyendo = true;
      _errorArchivo = null;
    });
    try {
      final elegido = await seleccionar();
      if (elegido != null && mounted) setState(() => _adjunto = elegido);
    } on FormatException catch (error) {
      if (mounted) setState(() => _errorArchivo = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _errorArchivo = 'No se pudo leer el archivo. Revisa el formato y los permisos.');
      }
    } finally {
      if (mounted) setState(() => _leyendo = false);
    }
  }

  Future<void> _guardar() async {
    if (_ocupado) return;
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) {
      setState(() => _error = 'Revisa los campos señalados.');
      return;
    }
    final vence = _vencimiento;
    final expedicion = _expedicion;
    if (expedicion != null && vence != null && vence.isBefore(expedicion)) {
      setState(() => _error = 'El vencimiento debe ser igual o posterior a la expedición.');
      return;
    }
    _campos.clear();
    _form.currentState!.save();
    if (expedicion != null) _campos['expedicion'] = fechaApi(expedicion);
    if (vence != null) {
      _campos['vencimiento'] = fechaApi(vence);
    } else {
      _campos['diasAviso'] = '30';
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.guardar(Map.of(_campos), _adjunto?.bytes);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = errorDocumento(error);
        });
      }
    }
  }

  Widget _campo(String clave, String titulo, String? valor, int limite, {
    String? ejemplo,
    String? ayuda,
    int lineas = 1,
    bool numerico = false,
  }) {
    return TextFormField(
      key: ValueKey(clave),
      initialValue: valor,
      maxLength: limite,
      maxLines: lineas,
      enabled: !_guardando,
      keyboardType: numerico ? TextInputType.number : null,
      inputFormatters: numerico ? [FilteringTextInputFormatter.digitsOnly] : null,
      decoration: InputDecoration(
        labelText: titulo,
        hintText: ejemplo,
        counterText: '',
        helperText: ayuda,
        helperMaxLines: 3,
        errorMaxLines: 3,
      ),
      validator: (value) {
        final texto = value?.trim() ?? '';
        if (clave == 'nombre' && texto.isEmpty) return 'Escribe el nombre del documento.';
        if (clave == 'diasAviso' && (int.tryParse(texto) ?? 366) > 365) {
          return 'Elige entre 0 y 365 días.';
        }
        return null;
      },
      onSaved: (value) {
        if (value != null && value.trim().isNotEmpty) _campos[clave] = value.trim();
      },
    );
  }

  Widget _fecha(bool vence) {
    final valor = vence ? _vencimiento : _expedicion;
    final titulo = vence ? 'Vencimiento' : 'Expedición';
    return InkWell(
      onTap: _ocupado ? null : () => _elegirFecha(vence),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: titulo,
          prefixIcon: const Icon(Icons.calendar_month_outlined),
          suffixIcon: valor == null ? null : IconButton(
            tooltip: 'Quitar fecha de ${titulo.toLowerCase()}',
            onPressed: _ocupado ? null : () => _actualizarFecha(vence, null),
            icon: const Icon(Icons.clear_rounded),
          ),
        ),
        child: Text(valor != null ? fechaDocumento(valor) : vence ? 'Sin vencimiento' : 'Sin registrar'),
      ),
    );
  }

  Widget _par(Widget primero, Widget segundo) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < 540
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [primero, const SizedBox(height: 16), segundo])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: primero), const SizedBox(width: 14), Expanded(child: segundo),
          ]),
  );

  Widget _soporte() {
    final archivo = _adjunto;
    final fotos = archivo?.fotos ?? const <Uint8List>[];
    final conserva = widget.original?.tipoArchivo != null && !widget.renovar;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Documento escaneado', style: Theme.of(context).textTheme.titleMedium),
      Text('PDF, JPG o PNG de hasta 8 MB.', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      if (archivo != null)
        Row(children: [
          Expanded(child: Text(archivo.nombre, maxLines: 2, overflow: TextOverflow.ellipsis)),
          IconButton(
            tooltip: 'Vista previa',
            onPressed: _ocupado ? null : () => verSoporte(context, archivo.bytes, archivo.nombre),
            icon: const Icon(Icons.visibility_outlined),
          ),
          IconButton(
            tooltip: fotos.length > 1 ? 'Quitar última página' : 'Quitar selección',
            onPressed: _ocupado ? null : () {
              if (fotos.length > 1) {
                _leer(() => AdjuntoDocumento.desdeFotos(fotos.sublist(0, fotos.length - 1)));
              } else {
                setState(() {
                  _adjunto = null;
                  _errorArchivo = null;
                });
              }
            },
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
        ])
      else if (conserva)
        const Text('Se conservará el archivo actual si no eliges otro.'),
      if (_leyendo) const LinearProgressIndicator(),
      if (_errorArchivo != null)
        Row(children: [
          Expanded(child: _mensaje(_errorArchivo!)),
          IconButton(
            tooltip: 'Descartar intento de adjuntar',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _errorArchivo = null),
          ),
        ]),
      Wrap(spacing: 8, runSpacing: 4, children: [
        OutlinedButton.icon(
          onPressed: _ocupado ? null : () => _leer(AdjuntoDocumento.seleccionar),
          icon: const Icon(Icons.attach_file_rounded),
          label: Text(conserva || archivo != null ? 'Reemplazar' : 'Adjuntar archivo'),
        ),
        if (_camara)
          OutlinedButton.icon(
            onPressed: _ocupado ? null : () => _leer(() => AdjuntoDocumento.fotografiar(fotos)),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(fotos.isEmpty ? 'Tomar foto' : 'Añadir página'),
          ),
      ]),
    ]);
  }

  Widget _mensaje(String mensaje) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(mensaje, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );

  @override
  Widget build(BuildContext context) {
    final doc = widget.original;
    final renovar = widget.renovar;
    final titulo = renovar ? 'Renovar documento' : doc == null ? 'Nuevo documento' : 'Editar documento';
    final campos = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(titulo, style: Theme.of(context).textTheme.titleLarge),
      Text(widget.sucursal, style: Theme.of(context).textTheme.bodySmall),
      if (renovar) ...[
        const SizedBox(height: 12),
        const Text('La vigencia anterior, su costo y su archivo quedarán en el historial.'),
      ],
      const SizedBox(height: 20),
      _campo('nombre', 'Nombre del documento *', doc?.nombre, 120, ejemplo: 'Ej. Certificado de Bomberos'),
      const SizedBox(height: 16),
      _par(_campo('entidad', 'Entidad que lo expide', doc?.entidad, 120),
          _campo('numero', 'Número o referencia', renovar ? null : doc?.numero, 80)),
      const SizedBox(height: 16),
      _par(_fecha(false), _fecha(true)),
      if (_vencimiento != null) ...[
        const SizedBox(height: 16),
        _campo('diasAviso', 'Avisar con anticipación (días)', (doc?.diasAviso ?? 30).toString(), 3,
            numerico: true, ayuda: 'De 0 a 365 días. Con 0 se avisa el día del vencimiento.'),
      ],
      const SizedBox(height: 16),
      _campo('costo', 'Costo del trámite (COP)', renovar ? null : doc?.costo?.toString(), 12,
          numerico: true, ayuda: 'Deja en blanco si no conoces el valor. Escribe 0 si fue gratis.'),
      const SizedBox(height: 16),
      _soporte(),
      const SizedBox(height: 16),
      _campo('notas', 'Observaciones', renovar ? null : doc?.notas, 1000, lineas: 3),
    ]);
    final acciones = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error != null) _mensaje(_error!),
      const SizedBox(height: 8),
      Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 4, children: [
        TextButton(onPressed: _ocupado ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton.icon(
          onPressed: _ocupado || _errorArchivo != null ? null : _guardar,
          icon: _guardando
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.check_rounded),
          label: Text(renovar ? 'Renovar' : 'Guardar'),
        ),
      ]),
    ]);

    return PopScope(
      canPop: !_guardando,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              child: LayoutBuilder(builder: (context, caja) {
                final compacto = caja.maxHeight < 360;
                return Column(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(children: [campos, if (compacto) acciones]),
                    ),
                  ),
                  if (!compacto) acciones,
                ]);
              }),
            ),
          ),
        ),
      ),
    );
  }
}
