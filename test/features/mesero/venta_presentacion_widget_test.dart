import 'package:barlytics_frontend/features/mesero/data/models/mesero_models.dart';
import 'package:barlytics_frontend/features/mesero/presentation/pages/mesero_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final directa in [false, true]) {
    for (final ancho in [360.0, 680.0]) {
      testWidgets('${directa ? 'Directa' : 'Mesa'} de $ancho px combina empaque y unidad en la misma ficha', (tester) async {
        await tester.binding.setSurfaceSize(Size(ancho, ancho == 360 ? 720 : 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        Map<MeseroProductoModel, double>? enviado;
        await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: PanelAgregarProductos(
                cuenta: const MeseroCuentaModel(cuentaId: 1, numero: 1),
                productos: const [
                  MeseroProductoModel(
                    prodId: 7, precId: 10, nombre: 'Cerveza', precioVenta: 3000,
                    tipoProductoNombre: 'Bebidas', cantidadPresentacion: 24,
                    nombrePresentacion: 'Canasta', precioVentaPresentacion: 65000,
                  ),
                  MeseroProductoModel(prodId: 8, precId: 11, nombre: 'Agua', precioVenta: 2000),
                ],
                cantidadesPedidasHoy: const {},
                ventaDirectaRapida: directa,
                ventaId: 1,
                onConfirmar: (cantidad) async { enviado = cantidad; return false; },
                onConfirmarRapido: (cantidad, cobrar) async {
                  expect(cobrar, isTrue);
                  enviado = cantidad;
                  return false;
                },
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Cerveza'), findsOneWidget);
        expect(find.text('Canasta x24'), findsOneWidget);
        expect(find.byKey(const ValueKey('cantidad-8-presentacion')), findsNothing);
        for (final opcion in ['unidad', 'presentacion']) {
          final mas = find.descendant(
            of: find.byKey(ValueKey('cantidad-7-$opcion')),
            matching: find.byIcon(Icons.add_rounded),
          );
          await tester.ensureVisible(mas);
          await tester.pumpAndSettle();
          await tester.tap(mas);
          await tester.pumpAndSettle();
        }
        expect(find.text('1 producto · 25 unidades'), findsOneWidget);
        expect(find.textContaining('68.000'), findsWidgets);
        await tester.tap(find.text(directa ? 'Agregar y cobrar' : 'Agregar a Cuenta 1'));
        await tester.pumpAndSettle();
        expect(enviado?.length, 2);
        expect(enviado!.keys.map((p) => p.porPresentacion), [false, true]);
        expect(enviado!.values, [1.0, 1.0]);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
