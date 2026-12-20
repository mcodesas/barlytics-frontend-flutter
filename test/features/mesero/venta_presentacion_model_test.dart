import 'package:flutter_test/flutter_test.dart';
import 'package:barlytics_frontend/features/precios/data/models/precios_response_model.dart';
import 'package:barlytics_frontend/features/productos/data/models/productos_response_model.dart';
import 'package:barlytics_frontend/features/mesero/data/models/mesero_models.dart';

void main() {
  test('solo se ofrece la presentación del precio activo que coincide con el producto', () {
    final precio = PreciosResponseModel.fromJson({
      'prodId': 7, 'sucuId': 1, 'precEstado': 1, 'precValorVenta': 3000,
      'precValorVentaPresentacion': 65000, 'precNombrePresentacion': 'Canasta',
      'precCantidadPresentacion': 24,
    });
    const producto = ProductosResponseModel(
      prodId: 7, sucuId: 1, prodCompraPorCantidad: 1,
      prodCantidadCompra: 24, prodPresentacionCompra: 'Canasta',
      precioVigenteId: 10, precioVentaVigente: 3000, precioVentaPresentacionVigente: 65000,
    );
    expect(precio.precioPresentacionPara(producto), 65000);
    final listado = PreciosResponseModel.desdeProducto(producto);
    expect(listado.precioPresentacionPara(producto), 65000);
    expect(listado.precValorVenta, 3000);
    for (final cambios in [
      {'precCantidadPresentacion': 30},
      {'precNombrePresentacion': 'Caja'},
      {'precEstado': 0},
      {'sucuId': 2},
      {'precValorVentaPresentacion': 0},
    ]) {
      final otro = PreciosResponseModel.fromJson({...precio.toJson(), ...cambios});
      expect(otro.precioPresentacionPara(producto), isNull);
    }
    expect(validarVentaPresentacion(65000, 1.5), isNotNull);
    expect(validarVentaPresentacion(65000.5, 24), isNotNull);
    expect(validarVentaPresentacion(65000, 24), isNull);
  });

  test('una unidad y una canasta son opciones distintas del mismo producto', () {
    final producto = MeseroProductoModel.fromJson({
      'prodId': 7, 'precId': 10, 'nombre': 'Cerveza',
      'precioVenta': 3000, 'precioVentaPresentacion': 65000,
      'cantidadPresentacion': 24, 'nombrePresentacion': 'Canasta',
    });
    final canasta = producto.opcionPresentacion!;
    expect(canasta.prodId, producto.prodId);
    expect(canasta.precId, producto.precId);
    final cesta = {producto: 3.0, canasta: 1.0};
    expect(cesta.length, 2);
    expect(cesta.entries.fold<double>(0, (s, e) => s + e.key.unidadesBase(e.value)), 27);
    expect(cesta.entries.fold<double>(0, (s, e) => s + e.key.precioVenta! * e.value), 74000);
    expect(MeseroLineaPedido(producto: canasta, cantidad: 1).toJson(), {
      'prodId': 7, 'precId': 10, 'cantidad': 1, 'porPresentacion': true,
    });
    expect(MeseroLineaPedido(producto: producto, cantidad: 3).toJson(), {
      'prodId': 7, 'precId': 10, 'cantidad': 3,
    });
    expect(() => MeseroLineaPedido(producto: canasta, cantidad: 1.5).toJson(), throwsArgumentError);
    expect(canasta.precioVenta, 65000);
    expect(canasta.porPresentacion, isTrue);
    expect(canasta.nombre, contains('Canasta x24'));
    expect(producto.porPresentacion, isFalse);
  });

  test('el detalle presenta cantidades y precios comerciales sin perder unidades base', () {
    final detalle = MeseroDetalleProductoModel.fromJson({
      'productoId': 7, 'productoNombre': 'Cerveza', 'cantidad': 48,
      'valorUnitario': 3000, 'cantidadPresentacion': 24,
      'nombrePresentacion': 'Canasta', 'precioPresentacion': 65000,
      'subtotal': 130000,
    });
    expect(detalle.cantidad, 2);
    expect(detalle.cantidadBase, 48);
    expect(detalle.valorUnitario, 65000);
    expect(detalle.subtotal, 130000);
    expect(detalle.productoNombre, contains('Canasta x24'));
  });

  test('el catálogo y las ventas antiguas permanecen por unidad', () {
    final producto = MeseroProductoModel.fromJson({'prodId': 7, 'precioVenta': 3000});
    expect(producto.opcionPresentacion, isNull);
    final detalle = MeseroDetalleProductoModel.fromJson({'cantidad': 3, 'valorUnitario': 3000});
    expect(detalle.cantidad, 3);
    expect(detalle.cantidadBase, 3);
    expect(detalle.porPresentacion, isFalse);
  });
}
