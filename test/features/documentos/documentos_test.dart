import 'dart:convert';
import 'dart:typed_data';

import 'package:barlytics_frontend/app/theme/app_theme.dart';
import 'package:barlytics_frontend/core/network/api_interceptor.dart';
import 'package:barlytics_frontend/features/documentos/data/documentos_api.dart';
import 'package:barlytics_frontend/features/documentos/domain/documento.dart';
import 'package:barlytics_frontend/features/documentos/presentation/avisos_documentos.dart';
import 'package:barlytics_frontend/features/documentos/presentation/documento_form.dart';
import 'package:barlytics_frontend/features/documentos/presentation/documentos_page.dart';
import 'package:barlytics_frontend/features/documentos/presentation/soporte_documento.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> ejemplo({
  int id = 1,
  String nombre = 'Certificado de Bomberos',
  int? costo = 75000,
  String etapa = 'POR_VENCER',
  int? dias = 5,
}) => {
  'id': id, 'revision': 2, 'nombre': nombre, 'costo': costo,
  'expedicion': '2026-01-05', 'vencimiento': dias == null ? null : '2027-01-05',
  'diasAviso': 30, 'tipoArchivo': 'application/pdf', 'estado': 'ACTIVO',
  'vigencia': {'etapa': etapa, 'dias': dias}, 'numero': 'BC-542',
  'entidad': 'Entidad de prueba',
};

void tamano(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget listado(List<Documento> docs) {
  return ProviderScope(
    overrides: [
      documentosApiProvider.overrideWith((ref, sucursal) => DocumentosApi(Dio(), sucursal)),
      documentosProvider.overrideWith((ref, consulta) async => consulta.historial ? <Documento>[] : docs),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      debugShowCheckedModeBanner: false,
      home: const DocumentosSucursal(sucursal: 7, nombre: 'Sucursal Centro'),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Distingue soporte gratuito, costo desconocido, fechas y avisos', () {
    final doc = Documento.fromJson(ejemplo(costo: 0));
    expect(doc.costoTexto, 'Sin costo');
    expect(doc.vigencia.etiqueta, 'Vence en 5 días');
    expect(doc.coincide('bc-54'), isTrue);
    expect(fechaApi(doc.vencimiento!), '2027-01-05');
    final permanente = Documento.fromJson(ejemplo(costo: null, dias: null, etapa: 'SIN_VENCIMIENTO'));
    expect(permanente.vigencia.requiereAtencion, isFalse);
    expect(permanente.costoTexto, 'Costo sin registrar');
    expect(permanente.vencimiento, isNull);
    expect(const Vigencia(EstadoDocumento.hoy, 0).etiqueta, 'Vence hoy');
    expect(const Vigencia(EstadoDocumento.vencido, -1).etiqueta, 'Venció ayer');
    expect(const Vigencia(EstadoDocumento.vencido, -7).etiqueta, 'Venció hace 7 días');
  });

  test('Rechaza vacíos, archivos no reconocidos y mayores a 8 MB', () {
    for (final datos in [Uint8List(0), Uint8List(10), Uint8List(maximoSoporte + 1)]) {
      expect(() => detectarTipo(datos), throwsFormatException);
    }
  });

  test('Dos fotos producen un PDF y una conserva su imagen', () async {
    final foto = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');
    expect(detectarTipo((await AdjuntoDocumento.desdeFotos([foto])).bytes), 'png');
    final adjunto = await AdjuntoDocumento.desdeFotos([foto, foto]);
    expect(detectarTipo(adjunto.bytes), 'pdf');
    expect(adjunto.fotos, hasLength(2));
  });

  test('Envía la sede y la revisión correctas sin convertir el formulario en JSON', () async {
    final dio = Dio();
    final peticiones = <RequestOptions>[];
    dio.interceptors.add(ApiInterceptor());
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      peticiones.add(options);
      handler.resolve(Response(requestOptions: options, statusCode: 200, data: {'id': 3}));
    }));
    final api = DocumentosApi(dio, 7);
    final doc = Documento.fromJson(ejemplo());
    for (final renovar in [false, true]) {
      await api.guardar(campos: {'nombre': doc.nombre, 'diasAviso': '15'},
          original: doc, renovar: renovar, archivo: Uint8List.fromList([1, 2]));
    }
    expect(peticiones.first.method, 'PUT');
    expect(peticiones.last.method, 'POST');
    expect(peticiones.last.path, '/api/v1/documentos/1/renovar');
    for (final peticion in peticiones) {
      expect(peticion.queryParameters, {'sucursalId': 7, 'revision': 2});
      expect(peticion.contentType, isNot('application/json'));
      final form = peticion.data as FormData;
      expect(form.files.single.key, 'archivo');
      expect(Map.fromEntries(form.fields)['diasAviso'], '15');
    }
  });

  for (final size in [const Size(320, 568), const Size(1280, 800)]) {
    testWidgets('Lista, filtro, historial y formulario en $size', (tester) async {
      tamano(tester, size);
      await tester.pumpWidget(listado([
        Documento.fromJson(ejemplo(nombre: 'Certificado de inspección y seguridad contra incendios')),
        Documento.fromJson(ejemplo(id: 2, nombre: 'Póliza', etapa: 'VENCIDO', dias: -1)),
      ]));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Vencidos (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vencidos (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Póliza'), findsOneWidget);
      expect(find.textContaining('inspección'), findsNothing);
      await tester.ensureVisible(find.text('Historial'));
      await tester.pumpAndSettle();
      expect(find.text('Historial').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Historial'));
      await tester.pumpAndSettle();
      expect(find.text('Volver a activos'), findsOneWidget);
      await tester.tap(find.text('Volver a activos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nuevo documento'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentoForm), findsOneWidget);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe el nombre del documento.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('notas')));
      await tester.pumpAndSettle();
      expect(find.text('Cancelar'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentoForm), findsNothing);
    });
  }

  testWidgets('Renovación no copia archivo, número, vigencia ni cobro anterior', (tester) async {
    tamano(tester, const Size(360, 650));
    Map<String, String>? resultado;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        child: const Text('Abrir'),
        onPressed: () => showDialog<bool>(
          context: context,
          builder: (_) => DocumentoForm(
            sucursal: 'Centro', original: Documento.fromJson(ejemplo()), renovar: true,
            guardar: (campos, archivo) async {
              expect(archivo, isNull);
              resultado = campos;
            },
          ),
        ),
      ))),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Sin vencimiento'), findsOneWidget);
    await tester.tap(find.text('Renovar'));
    await tester.pumpAndSettle();
    expect(resultado, {'nombre': 'Certificado de Bomberos', 'entidad': 'Entidad de prueba', 'diasAviso': '30'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('Edita costos y conserva la fecha y el adjunto si no se sustituyen', (tester) async {
    tamano(tester, const Size(390, 760));
    Map<String, String>? datos;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => showDialog<bool>(
          context: context,
          builder: (_) => DocumentoForm(
            sucursal: 'Centro', original: Documento.fromJson(ejemplo()),
            guardar: (campos, archivo) async {
              expect(archivo, isNull);
              datos = campos;
            },
          ),
        ),
        child: const Text('Editar'),
      ))),
    ));
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Se conservará el archivo'), findsOneWidget);
    expect(find.text('05/01/2027'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('diasAviso')), '366');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Elige entre 0 y 365 días.'), findsOneWidget);
    expect(datos, isNull);
    await tester.enterText(find.byKey(const ValueKey('diasAviso')), '15');
    await tester.enterText(find.byKey(const ValueKey('costo')), '92000');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(datos?['costo'], '92000');
    expect(datos?['vencimiento'], '2027-01-05');
    expect(datos?['diasAviso'], '15');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inicio permite leer solo el aviso visible en pantalla pequeña', (tester) async {
    tamano(tester, const Size(320, 568));
    int? leido;
    await tester.pumpWidget(ProviderScope(child: MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(body: TarjetaAvisoDocumento(
        avisos: [AvisoDocumento.fromJson(ejemplo()), AvisoDocumento.fromJson(ejemplo(id: 2))],
        abrir: () {}, leido: (aviso) async { leido = aviso.id; },
      )),
    )));
    await tester.pumpAndSettle();
    expect(find.text('2 documentos por revisar'), findsOneWidget);
    await tester.tap(find.text('Marcar como leído'));
    await tester.pumpAndSettle();
    expect(leido, 1);
    expect(tester.takeException(), isNull);
  });
}
