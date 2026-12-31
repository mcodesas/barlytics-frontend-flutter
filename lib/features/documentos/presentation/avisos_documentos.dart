import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_palette.dart';
import '../../../core/branch/branch_scope_provider.dart';
import '../data/documentos_api.dart';
import '../domain/documento.dart';

/// Solo ocupa espacio cuando hay una alerta pendiente en la sucursal activa.
class AvisosDocumentos extends ConsumerWidget {
  const AvisosDocumentos({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sucursal = ref.watch(branchScopeProvider.select((s) => s.activeBranchId));
    if (sucursal == null) return const SizedBox.shrink();
    final avisos = ref.watch(avisosDocumentosProvider(sucursal));
    return avisos.when(
      loading: () => const SizedBox.shrink(),
      error: (error, _) {
        // El menú de un rol de otra sede no concede acceso a la sede actual.
        if (sinPermisoDocumentos(error)) return const SizedBox.shrink();
        return TextButton.icon(
          onPressed: () => ref.invalidate(avisosDocumentosProvider(sucursal)),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Reintentar consulta de vencimientos'),
        );
      },
      data: (pendientes) => pendientes.isEmpty
          ? const SizedBox.shrink()
          : TarjetaAvisoDocumento(
              key: ValueKey(sucursal),
              avisos: pendientes,
              abrir: () => context.go('/documentos?avisos=1'),
              leido: (aviso) async {
                try {
                  await ref.read(documentosApiProvider(sucursal)).marcarLeido(aviso);
                } finally {
                  if (context.mounted) ref.invalidate(avisosDocumentosProvider(sucursal));
                }
              },
            ),
    );
  }
}

class TarjetaAvisoDocumento extends StatefulWidget {
  const TarjetaAvisoDocumento({
    super.key,
    required this.avisos,
    required this.abrir,
    required this.leido,
  });
  final List<AvisoDocumento> avisos;
  final VoidCallback abrir;
  final Future<void> Function(AvisoDocumento) leido;

  @override
  State<TarjetaAvisoDocumento> createState() => _TarjetaAvisoDocumentoState();
}

class _TarjetaAvisoDocumentoState extends State<TarjetaAvisoDocumento> {
  bool _ocupado = false;

  Future<void> _confirmar(AvisoDocumento aviso) async {
    setState(() => _ocupado = true);
    try {
      await widget.leido(aviso);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorDocumento(e))));
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final aviso = widget.avisos.first;
    final cantidad = widget.avisos.length;
    return Consumer(builder: (context, ref, _) {
      final paleta = ref.watch(selectedAppPaletteProvider);
      final color = aviso.vigencia.vencido ? paleta.danger : paleta.warning;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: widget.abrir,
                child: Padding(
                  padding: paleta.panelPadding(14),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: color.withValues(alpha: .13),
                      child: Icon(Icons.event_busy_rounded, color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(cantidad == 1 ? 'Vencimiento de documento' : '$cantidad documentos por revisar',
                            style: Theme.of(context).textTheme.labelMedium),
                        Text(aviso.nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium),
                        Text('${aviso.vigencia.etiqueta} · ${fechaDocumento(aviso.vencimiento)}',
                            style: TextStyle(color: color, fontWeight: FontWeight.w800)),
                        Wrap(spacing: 6, children: [
                          TextButton(
                            onPressed: widget.abrir,
                            child: Text(cantidad == 1 ? 'Ver documento' : 'Ver documentos'),
                          ),
                          TextButton(
                            onPressed: _ocupado ? null : () => _confirmar(aviso),
                            child: const Text('Marcar como leído'),
                          ),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
