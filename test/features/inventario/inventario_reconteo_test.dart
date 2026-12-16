import 'dart:async';

import 'package:barlytics_frontend/core/network/api_client.dart';
import 'package:barlytics_frontend/features/inventario/presentation/providers/inventario_conteo_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Recontar un producto sincronizado crea otro ID y no altera stock', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
    final methods = <String>[];
    final reads = <String>[];
    final today = DateTime.now().toIso8601String();
    final old = <String, dynamic>{
      'invtId': 100,
      'prodId': 5,
      'sucuId': 7,
      'invtCantidad': 3,
      'invtCantidadEsperada': 3,
      'invtFecha': today,
      'invtOrigen': 'CONTEO_FISICO',
    };
    var nextId = 101;
    var reinicioId = 0;
    var corte = 0;
    final records = <Map<String, dynamic>>[old];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      Object? data;
      if (options.method == 'GET') reads.add(options.path);
      if (options.method == 'GET' && options.path.endsWith('/productos/page')) {
        data = {
          'content': [
            {'prodId': 5, 'sucuId': 7, 'inventarioActual': 29},
          ],
          'last': true,
        };
      } else if (options.method == 'GET' &&
          options.path.endsWith('/inventario/sucursal/7/resumen-conteo')) {
        data = {'reinicio_id': reinicioId, 'ultimo_conteo_id': corte,
          'stockActual': 29, 'registros': [
            {...records.last, 'estado': records.last['invtId'] == 100 ? 'SINCRONIZADO' : 'PENDIENTE'}
          ]};
      } else if (options.path.contains('/reinicio-conteo')) {
        if (options.method == 'POST') {
          reinicioId++;
          corte = nextId - 1;
        }
        data = {'reinicio_id': reinicioId, 'ultimo_conteo_id': corte};
      } else if (options.method == 'POST' && options.path == '/api/v1/inventario') {
        methods.add(options.method);
        final body = Map<String, dynamic>.from(options.data as Map);
        expect(body['reinicioId'], reinicioId);
        final nuevo = <String, dynamic>{
          ...body,
          'invtId': nextId++,
          'invtOrigen': 'CONTEO_FISICO',
          'invtCantidadEsperada': 29,
        };
        records.add(nuevo);
        data = nuevo;
      } else {
        methods.add(options.method);
        handler.reject(DioException(requestOptions: options));
        return;
      }
      handler.resolve(Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: <String, dynamic>{'success': true, 'data': data},
      ));
    }));
    final notifier = InventarioConteoNotifier(ApiClient(dio), 7);
    addTearDown(() {
      notifier.dispose();
      dio.close();
    });
    final loaded = Completer<void>();
    late InventarioConteoState latest;
    final remove = notifier.addListener((state) {
      latest = state;
      if (!state.loading && state.productos.isNotEmpty && !loaded.isCompleted) {
        loaded.complete();
      }
    });
    await loaded.future.timeout(const Duration(seconds: 5));
    addTearDown(remove);
    final product = latest.productos.single;
    expect(latest.registrosHoy[5]?.invtId, 100);
    reads.clear();
    final refreshed = await notifier.refrescarProducto(product);
    expect(refreshed?.inventarioActual, 29);
    expect(reads, ['/api/v1/inventario/sucursal/7/resumen-conteo']);
    expect(await notifier.registrarConteo(producto: product, cantidad: 29), isTrue);
    expect(latest.registrosHoy[5]?.invtId, 101);
    expect(latest.registrosHoy[5]?.invtCantidadEsperada, 29);
    expect(latest.conteosPendientes, isEmpty);
    expect(await notifier.registrarConteo(producto: product, cantidad: 28), isTrue);
    expect(latest.registrosHoy[5]?.invtId, 102);
    expect(latest.ultimosConteos[5]?.invtId, 102);
    expect(latest.conteosPendientes[5]?.invtId, 102);
    expect(latest.productos.single.inventarioActual, 29);
    expect(old['invtCantidad'], 3);
    expect(methods, ['POST', 'POST']);
    expect(await notifier.iniciarNuevoConteo(), isTrue);
    expect(latest.reinicioId, 1);
    expect(latest.corteReinicio, 102);
    expect(latest.registrosHoy, isEmpty);
    expect(latest.conteosPendientes, isEmpty);
    expect(latest.ultimosConteos[5]?.invtId, 102);
    expect(latest.productos.single.inventarioActual, 29);
    await notifier.load();
    expect(latest.registrosHoy, isEmpty);
    expect(await notifier.registrarConteo(producto: product, cantidad: 29, reinicioEsperado: 0), isFalse);
    expect(await notifier.registrarConteo(producto: product, cantidad: 29), isTrue);
    expect(latest.registrosHoy[5]?.invtId, 103);
    expect(records.length, 4);
  });
}
