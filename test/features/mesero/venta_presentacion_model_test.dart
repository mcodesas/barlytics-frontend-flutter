import 'package:flutter_test/flutter_test.dart';
import '../../../lib/features/mesero/data/models/mesero_models.dart';

void main() {
  test('una unidad y una canasta son opciones distintas del mismo producto', () {
    final producto = MeseroProductoModel.fromJson({
      'prodId': 7, 'precId': 10, 'nombre': 'Cerveza',
      'precioVenta': 3000, 'precioVentaPresentacion': 65000,
      'cantidadPresentacion': 24, 'nombrePresentacion': 'Canasta',
    });
    final canasta = producto.opcionPresentacion!;
    expect(canasta.prodId, producto.prodId);
    expect(canasta.selectionId, isNot(producto.selectionId));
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
