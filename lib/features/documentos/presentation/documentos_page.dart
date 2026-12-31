import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_palette.dart';
import '../../../core/branch/branch_scope_provider.dart';
import '../../../core/widgets/app_empty_view.dart';
import '../../../core/widgets/app_error_view.dart';
import '../../../core/widgets/app_loader.dart';
import '../../../core/widgets/tech_background.dart';
import '../../navigation/presentation/providers/user_menu_provider.dart';
import '../data/documentos_api.dart';
import '../domain/documento.dart';
import 'documento_form.dart';
import 'soporte_documento.dart';

class DocumentosPage extends ConsumerWidget {
  const DocumentosPage({super.key, this.soloAvisos = false});
  final bool soloAvisos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sede = ref.watch(branchScopeProvider);
    final permisos = ref.watch(userMenuProvider);
    final id = sede.activeBranchId;
    if (permisos.isLoading || (sede.loading && id == null)) return const AppLoader();
    if (permisos.hasError) {
      return AppErrorView(message: 'No se pudieron consultar tus permisos.',
          onRetry: () => ref.invalidate(userMenuProvider));
    }
    if (!permisos.requireValue.any((item) => item.keyName == 'documentos')) {
      return const AppEmptyView(message: 'Tu rol no tiene acceso a los documentos.');
    }
    if (id == null) return const AppEmptyView(message: 'Selecciona una sucursal para consultar sus documentos.');
    return DocumentosSucursal(
      key: ValueKey((id, soloAvisos)),
      sucursal: id,
      nombre: sede.activeBranch?.sucuNombre ?? 'Sucursal activa',
      soloAvisos: soloAvisos,
    );
  }
}

enum _Filtro { todos, proximos, vencidos, avisos }

class DocumentosSucursal extends ConsumerStatefulWidget {
  const DocumentosSucursal({
    super.key,
    required this.sucursal,
    required this.nombre,
    this.soloAvisos = false,
  });

  final int sucursal;
  final String nombre;
  final bool soloAvisos;

  @override
  ConsumerState<DocumentosSucursal> createState() => _DocumentosSucursalState();
}

class _DocumentosSucursalState extends ConsumerState<DocumentosSucursal> {
  final _buscar = TextEditingController();
  late _Filtro _filtro;
  bool _historial = false;
  int? _ocupado;
  ConsultaDocumentos get _consulta => (sucursal: widget.sucursal, historial: _historial);

  @override
  void initState() {
    super.initState();
    _filtro = widget.soloAvisos ? _Filtro.avisos : _Filtro.todos;
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  void _mensaje(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto), behavior: SnackBarBehavior.floating));
  }

  void _actualizar() {
    ref.invalidate(documentosProvider((sucursal: widget.sucursal, historial: false)));
    ref.invalidate(documentosProvider((sucursal: widget.sucursal, historial: true)));
    ref.invalidate(avisosDocumentosProvider(widget.sucursal));
  }

  void _cambiarVista(bool historial) {
    setState(() {
      _historial = historial;
      _buscar.clear();
      _filtro = _Filtro.todos;
    });
  }

  Future<void> _editar({Documento? doc, bool renovar = false}) async {
    final api = ref.read(documentosApiProvider(widget.sucursal));
    final guardado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DocumentoForm(
        sucursal: widget.nombre,
        original: doc,
        renovar: renovar,
        guardar: (campos, archivo) => api.guardar(
          campos: campos, archivo: archivo, original: doc, renovar: renovar,
        ),
      ),
    );
    if (mounted && guardado == true) {
      _cambiarVista(false);
      _actualizar();
      _mensaje(renovar ? 'Documento renovado. Puedes consultar la vigencia anterior en Historial.'
          : 'Documento guardado.');
    }
  }

  Future<void> _archivar(Documento doc) async {
    final accion = doc.archivado ? 'Restaurar' : 'Archivar';
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('$accion documento'),
        content: Text(doc.archivado
            ? '“${doc.nombre}” volverá a la lista de documentos activos.'
            : '“${doc.nombre}” dejará de generar avisos. Podrás consultarlo y restaurarlo en Historial.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(accion)),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    setState(() => _ocupado = doc.id);
    try {
      await ref.read(documentosApiProvider(widget.sucursal)).archivar(doc);
      if (!mounted) return;
      _actualizar();
      _mensaje(doc.archivado ? 'Documento restaurado.' : 'Documento archivado.');
    } catch (e) {
      if (mounted) _mensaje(errorDocumento(e));
    } finally {
      if (mounted) setState(() => _ocupado = null);
    }
  }

  Future<void> _ver(Documento doc) async {
    if (_ocupado != null) return;
    setState(() => _ocupado = doc.id);
    try {
      final bytes = await ref.read(documentosApiProvider(widget.sucursal)).archivo(doc);
      if (mounted) await verSoporte(context, bytes, doc.nombre, documento: doc);
    } catch (e) {
      if (mounted) _mensaje(errorDocumento(e));
    } finally {
      if (mounted) setState(() => _ocupado = null);
    }
  }

  bool _visible(Documento doc) {
    if (!doc.coincide(_buscar.text)) return false;
    return switch (_filtro) {
      _Filtro.todos => true,
      _Filtro.proximos => doc.vigencia.proximo,
      _Filtro.vencidos => doc.vigencia.vencido,
      _Filtro.avisos => doc.vigencia.requiereAtencion,
    };
  }

  Widget _cabecera(AppPalette paleta) {
    final titulo = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_historial ? 'Historial de documentos' : 'Documentos del establecimiento',
          style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 4),
      Text(widget.nombre, style: TextStyle(color: paleta.textSecondary)),
    ]);
    final acciones = Wrap(spacing: 8, runSpacing: 6, children: [
      OutlinedButton.icon(
        onPressed: () => _cambiarVista(!_historial),
        icon: Icon(_historial ? Icons.arrow_back : Icons.history_rounded),
        label: Text(_historial ? 'Volver a activos' : 'Historial'),
      ),
      if (!_historial)
        FilledButton.icon(
          onPressed: () => _editar(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Nuevo documento'),
        ),
    ]);
    return LayoutBuilder(builder: (context, caja) => caja.maxWidth < 860
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            titulo, const SizedBox(height: 14), acciones,
          ])
        : Row(children: [Expanded(child: titulo), const SizedBox(width: 12), acciones]));
  }

  Widget _filtros(List<Documento> docs, AppPalette paleta, double ancho) {
    final compacto = ancho < 500;
    final proximos = docs.where((d) => d.vigencia.proximo).length;
    final vencidos = docs.where((d) => d.vigencia.vencido).length;
    Widget filtro(_Filtro opcion, String texto) => ChoiceChip(
      selected: _filtro == opcion,
      label: Text(texto),
      showCheckmark: !compacto,
      selectedColor: paleta.actionColor,
      checkmarkColor: paleta.onAction,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w800,
        color: _filtro == opcion ? paleta.onAction : paleta.textPrimary,
        fontSize: compacto ? 13 : 14,
      ),
      labelPadding: compacto ? const EdgeInsets.symmetric(horizontal: 3) : null,
      padding: compacto ? const EdgeInsets.symmetric(horizontal: 5, vertical: 5) : null,
      onSelected: (_) => setState(() => _filtro = opcion),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _buscar,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: compacto ? 'Buscar documentos' : 'Buscar por nombre, entidad o número',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _buscar.text.isEmpty ? null : IconButton(
            tooltip: 'Limpiar búsqueda',
            onPressed: () => setState(_buscar.clear),
            icon: const Icon(Icons.close_rounded),
          ),
        ),
      ),
      if (!_historial) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 4, children: [
          filtro(_Filtro.todos, 'Todos (${docs.length})'),
          if (_filtro == _Filtro.avisos) filtro(_Filtro.avisos, 'Con aviso (${proximos + vencidos})'),
          filtro(_Filtro.proximos, 'Por vencer ($proximos)'),
          filtro(_Filtro.vencidos, 'Vencidos ($vencidos)'),
        ]),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final paleta = ref.watch(selectedAppPaletteProvider);
    final listado = ref.watch(documentosProvider(_consulta));
    final docs = listado.asData?.value ?? const <Documento>[];
    final visibles = docs.where(_visible).toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: TechBackground(
        padding: EdgeInsets.zero,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: RefreshIndicator(
              color: paleta.secondary,
              onRefresh: () async {
                try {
                  ref.invalidate(documentosProvider(_consulta));
                  await ref.read(documentosProvider(_consulta).future);
                } catch (_) {
                  // El estado de error permite reintentar desde el listado.
                }
              },
              child: ListView.builder(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: paleta.pagePadding,
                itemCount: visibles.isEmpty ? 2 : visibles.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _cabecera(paleta),
                        if (docs.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          LayoutBuilder(builder: (_, caja) => _filtros(docs, paleta, caja.maxWidth)),
                        ],
                        if (listado.isRefreshing) const LinearProgressIndicator(),
                      ]),
                    );
                  }
                  if (listado.hasError) {
                    return AppErrorView(
                      message: errorDocumento(listado.error!),
                      onRetry: _actualizar,
                    );
                  }
                  if (listado.isLoading && docs.isEmpty) return const AppLoader();
                  if (visibles.isEmpty) {
                    return AppEmptyView(message: docs.isNotEmpty
                        ? 'No hay documentos con estos filtros.'
                        : _historial ? 'Aquí verás las versiones anteriores y los documentos archivados.'
                        : 'Aún no hay documentos. Agrega el primero para llevar el control de sus fechas y costos.');
                  }
                  final doc = visibles[index - 1];
                  return Padding(
                    key: ValueKey(doc.id),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _TarjetaDocumento(
                      doc: doc,
                      paleta: paleta,
                      ocupado: _ocupado == doc.id,
                      ver: () => _ver(doc),
                      editar: () => _editar(doc: doc),
                      renovar: () => _editar(doc: doc, renovar: true),
                      archivar: () => _archivar(doc),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
class _TarjetaDocumento extends StatelessWidget {
  const _TarjetaDocumento({
    required this.doc,
    required this.paleta,
    required this.ocupado,
    required this.ver,
    required this.editar,
    required this.renovar,
    required this.archivar,
  });

  final Documento doc;
  final AppPalette paleta;
  final bool ocupado;
  final VoidCallback ver;
  final VoidCallback editar;
  final VoidCallback renovar;
  final VoidCallback archivar;

  Color get _color {
    if (!doc.activo) return paleta.textSecondary;
    return switch (doc.vigencia.estado) {
      EstadoDocumento.vencido => paleta.danger,
      EstadoDocumento.porVencer || EstadoDocumento.hoy => paleta.warning,
      EstadoDocumento.vigente => paleta.success,
      EstadoDocumento.sinVencimiento => paleta.info,
    };
  }

  Widget _dato(IconData icono, String texto) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icono, size: 17, color: paleta.textSecondary),
    const SizedBox(width: 6),
    Flexible(child: Text(texto, style: TextStyle(color: paleta.textPrimary))),
  ]);

  @override
  Widget build(BuildContext context) {
    final archivo = doc.tipoArchivo != null;
    final etiqueta = doc.activo ? doc.vigencia.etiqueta : doc.archivado ? 'Archivado' : 'Renovado';
    final detalle = [
      if (doc.entidad != null) doc.entidad!,
      if (doc.numero != null) 'N.º ${doc.numero}',
    ].join(' · ');
    return Card(
      child: Padding(
        padding: paleta.panelPadding(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              backgroundColor: paleta.secondary.withValues(alpha: .12),
              foregroundColor: paleta.secondary,
              child: Icon(!archivo ? Icons.description_outlined
                  : doc.extension == 'pdf' ? Icons.picture_as_pdf_outlined : Icons.image_outlined),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(doc.nombre, style: Theme.of(context).textTheme.titleMedium),
              if (detalle.isNotEmpty) Text(detalle, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              DecoratedBox(
                decoration: BoxDecoration(color: _color.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(paleta.radius(10))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  child: Text(etiqueta, style: TextStyle(color: _color, fontWeight: FontWeight.w800)),
                ),
              ),
            ])),
            if (doc.activo)
              PopupMenuButton<String>(
                tooltip: 'Opciones de ${doc.nombre}',
                enabled: !ocupado,
                onSelected: (opcion) => opcion == 'editar' ? editar() : archivar(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'editar', child: Text('Editar documento')),
                  PopupMenuItem(value: 'archivar', child: Text('Archivar')),
                ],
              ),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 22, runSpacing: 10, children: [
            if (doc.expedicion != null)
              _dato(Icons.event_available_outlined, 'Expedición · ${fechaDocumento(doc.expedicion!)}'),
            if (doc.vencimiento != null)
              _dato(Icons.event_outlined, 'Vencimiento · ${fechaDocumento(doc.vencimiento!)}'),
            _dato(Icons.payments_outlined, (doc.costo ?? 0) > 0 ? 'Costo · ${doc.costoTexto}' : doc.costoTexto),
          ]),
          if (doc.vencimiento != null && doc.activo) ...[
            const SizedBox(height: 8),
            Text(doc.diasAviso == 0 ? 'Aviso el día del vencimiento'
                : 'Aviso ${doc.diasAviso} ${doc.diasAviso == 1 ? 'día' : 'días'} antes',
                style: Theme.of(context).textTheme.bodySmall),
          ],
          if (doc.notas != null) ...[
            const SizedBox(height: 10),
            Text(doc.notas!, style: Theme.of(context).textTheme.bodyMedium),
          ],
          if (ocupado) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (archivo)
              OutlinedButton.icon(
                onPressed: ocupado ? null : ver,
                icon: const Icon(Icons.visibility_outlined),
                label: Text(doc.extension == 'pdf' ? 'Ver PDF' : 'Ver imagen'),
              )
            else if (doc.activo)
              OutlinedButton.icon(
                onPressed: ocupado ? null : editar,
                icon: const Icon(Icons.attach_file_rounded),
                label: const Text('Adjuntar archivo'),
              )
            else
              const Text('Sin archivo adjunto'),
            if (doc.activo)
              TextButton.icon(
                onPressed: ocupado ? null : renovar,
                icon: const Icon(Icons.autorenew_rounded),
                label: const Text('Renovar'),
              ),
            if (doc.archivado)
              TextButton.icon(
                onPressed: ocupado ? null : archivar,
                icon: const Icon(Icons.unarchive_outlined),
                label: const Text('Restaurar'),
              ),
          ]),
        ]),
      ),
    );
  }
}
