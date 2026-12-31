import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../domain/documento.dart';

final documentosApiProvider = Provider.autoDispose.family<DocumentosApi, int>(
  (ref, sucursal) => DocumentosApi(ref.watch(dioProvider), sucursal),
);

typedef ConsultaDocumentos = ({int sucursal, bool historial});

final documentosProvider = FutureProvider.autoDispose
    .family<List<Documento>, ConsultaDocumentos>((ref, consulta) {
  if (!consulta.historial) _renovarAlCambiarDia(ref);
  return ref.watch(documentosApiProvider(consulta.sucursal)).listar(consulta.historial);
});

final avisosDocumentosProvider = FutureProvider.autoDispose
    .family<List<AvisoDocumento>, int>((ref, sucursal) {
  _renovarAlCambiarDia(ref);
  return ref.watch(documentosApiProvider(sucursal)).avisos();
});

// Igual que el servidor, el día de operación cambia a medianoche en Bogotá.
void _renovarAlCambiarDia(Ref ref) {
  final ahora = DateTime.now().toUtc().subtract(const Duration(hours: 5));
  final siguiente = DateTime.utc(ahora.year, ahora.month, ahora.day + 1, 0, 0, 2);
  final timer = Timer(siguiente.difference(ahora), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
}

class DocumentosApi {
  const DocumentosApi(this._dio, this.sucursal);
  final Dio _dio;
  final int sucursal;
  static const _ruta = '/api/v1/documentos';

  Future<List<Documento>> listar(bool historial) async {
    final response = await _dio.get<List<dynamic>>(_ruta,
        queryParameters: {'sucursalId': sucursal, 'historial': historial});
    return response.data!.map((e) => Documento.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<AvisoDocumento>> avisos() async {
    final response = await _dio.get<List<dynamic>>('$_ruta/avisos',
        queryParameters: {'sucursalId': sucursal});
    return response.data!.map((e) => AvisoDocumento.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> marcarLeido(AvisoDocumento aviso) async {
    await _dio.post<void>('$_ruta/${aviso.id}/leido', queryParameters: {
      'sucursalId': sucursal, 'revision': aviso.revision, 'etapa': aviso.etapa,
    });
  }

  Future<void> guardar({
    required Map<String, String> campos,
    required Documento? original,
    required bool renovar,
    Uint8List? archivo,
  }) async {
    final ruta = original == null ? _ruta
        : renovar ? '$_ruta/${original.id}/renovar' : '$_ruta/${original.id}';
    final formulario = FormData.fromMap({
      ...campos,
      if (archivo != null) 'archivo': MultipartFile.fromBytes(archivo, filename: 'documento'),
    });
    await _dio.request<dynamic>(
      ruta,
      data: formulario,
      queryParameters: {
        'sucursalId': sucursal,
        if (original != null) 'revision': original.revision,
      },
      options: Options(
        method: original == null || renovar ? 'POST' : 'PUT',
        sendTimeout: const Duration(seconds: 90),
      ),
    );
  }

  Future<void> archivar(Documento doc) async {
    await _dio.post<void>('$_ruta/${doc.id}/archivar', queryParameters: {
      'sucursalId': sucursal, 'revision': doc.revision, 'restaurar': doc.archivado,
    });
  }

  Future<Uint8List> archivo(Documento doc) async {
    final response = await _dio.get<List<int>>(
      '$_ruta/${doc.id}/archivo',
      queryParameters: {'sucursalId': sucursal, 'revision': doc.revision},
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  }
}

String errorDocumento(Object error) {
  if (error is DioException) {
    return switch (error.response?.statusCode) {
      400 => 'Revisa los datos y el formato del adjunto. Se admite PDF, JPG o PNG.',
      403 || 422 => 'Verifica la sucursal activa y el permiso de Documentos.',
      404 || 409 => 'El documento cambió. Actualiza la lista antes de continuar.',
      413 => 'El archivo supera los 8 MB permitidos.',
      _ => 'No se pudo completar la solicitud. Revisa la conexión e inténtalo de nuevo.',
    };
  }
  return 'No se pudo procesar el documento. Vuelve a intentarlo.';
}
bool sinPermisoDocumentos(Object error) => error is DioException &&
    (error.response?.statusCode == 403 || error.response?.statusCode == 422);
