import 'package:barlytics_frontend/core/branch/branch_scope_provider.dart';
import 'package:barlytics_frontend/core/network/api_client.dart';
import 'package:barlytics_frontend/core/providers/core_providers.dart';
import 'package:barlytics_frontend/features/precios/presentation/pages/precios_list_page.dart';
import 'package:barlytics_frontend/features/productos/presentation/pages/productos_form_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Sucursal extends BranchScopeNotifier {
  _Sucursal(super.ref);

  @override
  Future<void> load({bool silent = false}) async {
    state = const BranchScopeState(activeBranchId: 1);
  }
}

const _producto = {
  'prodId': 7, 'sucuId': 1, 'prodNombre': 'Cerveza', 'prodDescripcion': 'Botella',
  'prodCompraPorCantidad': 1, 'prodCantidadCompra': 24, 'prodPresentacionCompra': 'Canasta',
  'prodTipoControl': 'NORMAL', 'prodUnidadBase': 'UND', 'tpprId': 1, 'mrcaId': 1,
  'precioVigenteId': 10, 'precioVentaVigente': 3000, 'precioCompraVigente': 52000,
  'precioVentaPresentacionVigente': 65000, 'prodStockMinimo': 0,
};
const _precio = {
  'prodId': 7, 'sucuId': 1, 'precEstado': 1, 'precId': 10, 'precValorVenta': 3000,
  'precValorCompra': 52000, 'precValorVentaPresentacion': 65000,
  'precCantidadPresentacion': 24, 'precNombrePresentacion': 'Canasta',
};

Future<List<Map<String, dynamic>>> _abrir(WidgetTester tester, Widget pagina, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final guardados = <Map<String, dynamic>>[];
  final dio = Dio();
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    Object data = const [];
    final path = options.path;
    if (path.endsWith('/productos/page')) {
      data = {'content': [_producto], 'totalElements': 1, 'totalPages': 1, 'page': 0, 'size': 12};
    } else if (path.endsWith('/productos/7')) {
      // Otra sucursal usa el mismo código con un empaque diferente.
      data = options.method == 'GET' && options.queryParameters['sucursalId'] != 1
          ? {..._producto, 'sucuId': 2, 'prodCantidadCompra': 6}
          : _producto;
    } else if (path.endsWith('/gastro')) {
      data = {'tipoControl': 'NORMAL', 'unidadBase': 'UND'};
    } else if (path.contains('/precios/producto/')) {
      data = [_precio];
    } else if (path.endsWith('/precios') && options.method == 'POST') {
      final body = Map<String, dynamic>.from(options.data as Map);
      guardados.add(body);
      data = {..._precio, ...body};
    } else if (path.contains('/tipoproducto')) {
      data = [{'tpprId': 1, 'tpprNombre': 'Bebidas'}];
    } else if (path.contains('/marca')) {
      data = [{'mrcaId': 1, 'mrcaNombre': 'Marca'}];
    } else if (path.contains('/sucursales')) {
      data = [{'sucuId': 1, 'sucuNombre': 'Principal'}];
    }
    handler.resolve(Response(requestOptions: options, statusCode: 200,
        data: <String, dynamic>{'success': true, 'code': '200', 'data': data}));
  }));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      branchScopeProvider.overrideWith((ref) => _Sucursal(ref)),
      apiClientProvider.overrideWithValue(ApiClient(dio)),
    ],
    child: MaterialApp(home: Scaffold(body: pagina)),
  ));
  await tester.pumpAndSettle();
  return guardados;
}

Future<void> _pulsar(WidgetTester tester, String label) async {
  final boton = find.text(label).first;
  await tester.ensureVisible(boton);
  await tester.pumpAndSettle();
  await tester.tap(boton);
  await tester.pumpAndSettle();
}

Finder _campo(String texto) => find.byWidgetPredicate(
    (widget) => widget is TextField && widget.controller?.text == texto);

void main() {
  testWidgets('Precios conserva el precio de la canasta en tarjetas y tabla', (tester) async {
    final enviados = await _abrir(tester, const PreciosListPage(), const Size(1366, 960));
    expect(_campo('65000'), findsOneWidget);
    await _pulsar(tester, 'Tabla');
    expect(_campo('65000'), findsOneWidget);
    expect(_campo('3000'), findsOneWidget);
    await tester.enterText(_campo('65000'), '63000');
    await tester.pumpAndSettle();
    await _pulsar(tester, 'Guardar todo');
    expect(enviados.single['precValorVentaPresentacion'], 63000);
    expect(enviados.single['precValorVenta'], 3000);
    expect(enviados.single['ventaPorPresentacion'], true);
  });

  for (final nuevoPrecio in ['62000', '']) {
    testWidgets('Modificar producto ${nuevoPrecio.isEmpty ? 'desactiva' : 'edita'} el empaque sin cambiar la unidad', (tester) async {
      final enviados = await _abrir(tester, const ProductosFormPage(id: '7'), const Size(390, 844));
      await _pulsar(tester, 'Siguiente');
      expect(_campo('65000'), findsOneWidget);
      expect(_campo('3000'), findsOneWidget);
      await tester.ensureVisible(_campo('65000'));
      await tester.enterText(_campo('65000'), nuevoPrecio);
      await tester.pumpAndSettle();
      await _pulsar(tester, 'Siguiente');
      await _pulsar(tester, 'Revisar y confirmar');
      // El botón muestra progreso hasta que el usuario cierre la confirmación.
      await tester.tap(find.text('Confirmar y guardar'));
      final confirmacion = find.text('Producto actualizado');
      for (var i = 0; i < 30 && confirmacion.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(confirmacion, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(enviados.single['ventaPorPresentacion'], nuevoPrecio.isNotEmpty);
      expect(enviados.single['precValorVentaPresentacion'], int.tryParse(nuevoPrecio));
      expect(enviados.single['precValorVenta'], 3000);
      expect(tester.takeException(), isNull);
    });
  }
}
