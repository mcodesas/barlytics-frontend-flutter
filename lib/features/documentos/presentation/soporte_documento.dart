import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/utils/file_download_helper.dart';
import '../domain/documento.dart';

const maximoSoporte = 8 * 1024 * 1024;

void _validarTamano(int size) {
  if (size <= 0) throw const FormatException('El archivo está vacío.');
  if (size > maximoSoporte) {
    throw const FormatException('El documento supera los 8 MB. Usa un archivo más pequeño.');
  }
}

String detectarTipo(Uint8List bytes) {
  _validarTamano(bytes.length);
  bool comienza(List<int> firma) => bytes.length >= firma.length &&
      firma.asMap().entries.every((e) => bytes[e.key] == e.value);
  if (comienza('%PDF-'.codeUnits)) return 'pdf';
  if (comienza(const [255, 216, 255])) return 'jpg';
  if (comienza(const [137, 80, 78, 71, 13, 10, 26, 10])) return 'png';
  throw const FormatException('Elige un PDF, JPG o PNG válido.');
}

class AdjuntoDocumento {
  const AdjuntoDocumento(this.bytes, this.nombre, {this.fotos = const []});
  final Uint8List bytes;
  final String nombre;
  final List<Uint8List> fotos;

  static Future<AdjuntoDocumento?> seleccionar() async {
    final resultado = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
      withData: kIsWeb,
    );
    if (resultado == null) return null;
    final archivo = resultado.files.single;
    _validarTamano(archivo.size);
    final datos = archivo.bytes ?? await archivo.xFile.readAsBytes();
    detectarTipo(datos);
    return AdjuntoDocumento(datos, archivo.name);
  }

  static Future<AdjuntoDocumento?> fotografiar(List<Uint8List> anteriores) async {
    final foto = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2200,
      maxHeight: 2200,
      imageQuality: 86,
      requestFullMetadata: false,
    );
    if (foto == null) return null;
    _validarTamano(await foto.length());
    final datos = await foto.readAsBytes();
    if (detectarTipo(datos) == 'pdf') throw const FormatException('Se esperaba una foto.');
    return desdeFotos([...anteriores, datos]);
  }

  static Future<AdjuntoDocumento> desdeFotos(List<Uint8List> fotos) async {
    _validarTamano(fotos.fold<int>(0, (total, foto) => total + foto.length));
    if (fotos.length == 1) {
      return AdjuntoDocumento(fotos.first, 'Foto del documento', fotos: fotos);
    }
    final pdf = pw.Document();
    for (final foto in fotos) {
      final imagen = pw.MemoryImage(foto);
      pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(12),
        build: (_) => pw.Center(child: pw.Image(imagen, fit: pw.BoxFit.contain)),
      ));
    }
    final bytes = await pdf.save();
    _validarTamano(bytes.length);
    return AdjuntoDocumento(bytes, 'PDF de ${fotos.length} páginas', fotos: fotos);
  }
}

Future<void> verSoporte(BuildContext context, Uint8List bytes, String nombre, {Documento? documento}) {
  final tipo = detectarTipo(bytes);
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 6, right: 4, bottom: 6),
            child: Row(children: [
              Expanded(child: Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium)),
              if (documento != null)
                IconButton(
                  tooltip: 'Descargar',
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: () async {
                    try {
                      final guardado = await downloadBytesFile(
                        fileName: 'documento-${documento.id}.$tipo',
                        bytes: bytes,
                        mimeType: documento.tipoArchivo!,
                      );
                      if (guardado && context.mounted) Navigator.pop(context);
                    } catch (_) {
                      if (!context.mounted) return;
                      await showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          scrollable: true,
                          content: const Text('No se pudo guardar el archivo en este dispositivo.'),
                          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
                        ),
                      );
                    }
                  },
                ),
              IconButton(
                tooltip: 'Cerrar',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: tipo == 'pdf'
                ? PdfPreview(
                    build: (_) => bytes,
                    useActions: false,
                    canDebug: false,
                    allowSharing: false,
                    allowPrinting: false,
                    onError: (_, error) => const Center(
                      child: Text('Vista previa no disponible.', textAlign: TextAlign.center),
                    ),
                  )
                : InteractiveViewer(
                    maxScale: 6,
                    child: Center(child: Image.memory(bytes, fit: BoxFit.contain,
                        errorBuilder: (_, error, stack) => const Text('No se pudo abrir la imagen.'))),
                  ),
          ),
        ]),
      ),
    ),
  );
}
