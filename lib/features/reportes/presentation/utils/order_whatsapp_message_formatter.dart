import 'package:intl/intl.dart';

/// Solo construye el texto del pedido para WhatsApp, sin modificar el pedido.
class OrderWhatsappMessageFormatter {
  const OrderWhatsappMessageFormatter._();

  static final NumberFormat _quantityFormat = NumberFormat.decimalPattern('es_CO')
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = 3;

  static final NumberFormat _moneyFormat =
      NumberFormat.currency(locale: 'es_CO', symbol: r'$', decimalDigits: 0);

  static String _singleLine(Object? value, {String fallback = ''}) {
    final clean = (value?.toString() ?? '')
        .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .replaceAll('*', '')
        .replaceAll('_', '')
        .trim();
    return clean.isEmpty ? fallback : clean;
  }

  static double _asNumber(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw == null) return 0;
    return double.tryParse(raw.toString()) ?? 0;
  }

  static String _formatQuantity(double amount) => _quantityFormat.format(amount);

  /// Un artículo comprado por cantidad (p. ej. un paquete de 12 unidades)
  /// se pide por presentaciones, no por unidades sueltas. Algunos productos
  /// antiguos guardaron la presentación como "Unidad" o "Presentación" aun
  /// teniendo más de una unidad por compra.
  static String _purchasePresentationLabel(
    Map<String, dynamic> row,
    double presentations,
    double units,
  ) {
    final configured = _singleLine(row['presentacion_compra']);
    final unitsPerPresentation = _asNumber(row['unidades_por_presentacion']);
    final ratio = unitsPerPresentation > 0
        ? unitsPerPresentation
        : (presentations > 0 ? units / presentations : 0.0);
    final grouped = ratio > 1.0001;

    if (!grouped) {
      return _presentationLabel(
        configured.isEmpty ? 'unidad' : configured,
        presentations,
      );
    }

    // "Unidad" es el valor heredado del catálogo; no debe convertir
    // 2 paquetes de 12 en un pedido de 2 unidades.
    final legacyUnit = RegExp(
      r'^(?:unidad(?:es)?|unds?|presentaci[oó]n(?:es)?)(?:\s|$)',
      caseSensitive: false,
    ).hasMatch(configured);
    final generic = configured.isEmpty || legacyUnit ||
        const <String>{
          'unidad',
          'unidades',
          'und',
          'unds',
          'presentacion',
          'presentación',
          'paquete',
          'paquetes',
          'pack',
          'packs',
        }.contains(configured.toLowerCase());

    if (generic) {
      return _presentationLabel(
        'paquete x ${_formatQuantity(ratio)}',
        presentations,
      );
    }

    // Respetar cajas, bultos, bolsas y otras presentaciones específicas.
    // Evitar duplicar "x 24" cuando la descripción ya lo contiene.
    final hasQuantity = RegExp(r'\b(?:x|de|por)\s*\d', caseSensitive: false)
        .hasMatch(configured);
    return _presentationLabel(
      hasQuantity ? configured : '$configured x ${_formatQuantity(ratio)}',
      presentations,
    );
  }

  /// Texto legible de la unidad de compra para los selectores, el resumen
  /// y el mensaje al proveedor. La cantidad siempre es de presentaciones,
  /// mientras que las unidades físicas solo se usan para calcular inventario.
  static String purchaseQuantityLabel(
    Map<String, dynamic> product, {
    num? presentations,
    num? units,
  }) {
    final presentationCount =
        presentations?.toDouble() ?? _asNumber(product['presentaciones_pedir']);
    final unitCount = units?.toDouble() ?? _asNumber(product['unidades_pedir']);
    if (product['pedido_por_unidades'] == true && unitCount > 0) {
      final factor = _asNumber(product['unidades_por_presentacion']);
      final presentationLabel = _purchasePresentationLabel(
          product, 1, factor > 0 ? factor : 1);
      if (factor <= 1) {
        return '${_formatQuantity(unitCount)} ${_presentationLabel('unidad', unitCount)}';
      }
      final whole = (unitCount / factor).floor();
      final remainder = unitCount - whole * factor;
      if (whole == 0 && (remainder - factor / 2).abs() < .0001) {
        return '½ $presentationLabel (${_formatQuantity(unitCount)} unidades)';
      }
      if (whole == 0) {
        return '${_formatQuantity(unitCount)} unidades sueltas '
            '(de $presentationLabel)';
      }
      if (remainder.abs() < .0001) {
        return _purchasePresentationLabel(product, whole.toDouble(), unitCount)
            .replaceFirst(RegExp(r'^'), '${_formatQuantity(whole.toDouble())} ');
      }
      return '${_formatQuantity(whole.toDouble())} '
          '${_purchasePresentationLabel(product, whole.toDouble(), whole * factor)}'
          ' + ${_formatQuantity(remainder)} unidades sueltas';
    }
    if (presentationCount <= 0) {
      return '${_formatQuantity(unitCount)} ${_presentationLabel('unidad', unitCount)}';
    }
    return '${_formatQuantity(presentationCount)} ${_purchasePresentationLabel(product, presentationCount, unitCount)}';
  }

  static String _presentationLabel(String label, double quantity) {
    final trimmed = _singleLine(label, fallback: 'unidad');
    
    final match =
        RegExp(r'^([A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+)(.*)$').firstMatch(trimmed);
    if (match == null) return trimmed;
    final first = match.group(1)!;
    final rest = match.group(2)!;
    if (quantity == 1) {
      const standard = {'unidad', 'caja', 'paquete', 'botella', 'bolsa', 'bulto', 'docena', 'lata', 'sixpack', 'pack', 'canasta', 'bandeja', 'saco'};
      return standard.contains(first.toLowerCase()) ? first.toLowerCase() + rest : trimmed;
    }
    final plural = switch (first.toLowerCase()) {
      'unidad' => 'unidades',
      'caja' => 'cajas',
      'paquete' => 'paquetes',
      'botella' => 'botellas',
      'bolsa' => 'bolsas',
      'bulto' => 'bultos',
      'docena' => 'docenas',
      'lata' => 'latas',
      'sixpack' => 'sixpacks',
      'pack' => 'packs',
      'canasta' => 'canastas',
      'bandeja' => 'bandejas',
      'saco' => 'sacos',
      _ => first,
    };
    return plural + rest;
  }

  /// Usa cantidades y subtotales confirmados; omite precios no disponibles.
  static String format({
    required List<Map<String, dynamic>> products,
    required String companyName,
    required String branchName,
    required DateTime date,
    int? orderId,
    String? supplierName,
    String? observation,
  }) {
    final company = _singleLine(companyName, fallback: 'Empresa');
    final branch = _singleLine(branchName, fallback: 'Sucursal');
    final supplier = _singleLine(supplierName);
    final note = (observation ?? '').trim().replaceAll('\r\n', '\n');

    final buffer = StringBuffer()
      ..writeln('*PEDIDO DE COMPRA' +
          (orderId == null ? '' : ' #' + orderId.toString()) + '*')
      ..writeln()
      ..writeln('*Empresa:* ' + company)
      ..writeln('*Sucursal:* ' + branch);
    if (supplier.isNotEmpty) buffer.writeln('*Proveedor:* ' + supplier);
    buffer
      ..writeln('*Fecha:* ' + DateFormat('dd/MM/yyyy HH:mm').format(date))
      ..writeln()
      ..writeln('Hola, buen día. Por favor confírmanos la disponibilidad del siguiente pedido:')
      ..writeln()
      ..writeln('*PRODUCTOS SOLICITADOS (' + products.length.toString() + ')*');

    var estimatedTotal = 0.0;
    var knownPrices = 0;

    for (final row in products) {
      final presentations = _asNumber(row['presentaciones_pedir']);
      final units = _asNumber(row['unidades_pedir']);
      final quantityLabel = purchaseQuantityLabel(
        row,
        presentations: presentations,
        units: units,
      );
      final product = _singleLine(row['producto'], fallback: 'Producto sin nombre');
      final description = _singleLine(
          row['descripcion'] ?? row['producto_descripcion'] ?? row['prodDescripcion']);

      buffer
        ..writeln()
        ..writeln('• *' + quantityLabel + '* — ' + product);

      if (description.isNotEmpty &&
          description.toLowerCase() != product.toLowerCase()) {
        buffer.writeln('  ' + description);
      }
      if (presentations > 0 && units > 0 &&
          (units - presentations).abs() > 0.0001) {
        buffer.writeln('  Equivalente: ' + _formatQuantity(units) + ' unidades');
      }

      final value = _asNumber(row['costo_pedido_estimado']);
      if (value > 0) {
        knownPrices++;
        estimatedTotal += value;
        buffer.writeln('  Valor estimado: ' + _moneyFormat.format(value));
      }
    }

    if (knownPrices > 0) {
      buffer
        ..writeln()
        ..writeln((knownPrices == products.length
                ? '*TOTAL ESTIMADO:* '
                : '*TOTAL ESTIMADO PARCIAL:* ') +
            _moneyFormat.format(estimatedTotal));
    }

    if (note.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('*OBSERVACIONES:*')
        ..writeln(note);
    }

    buffer
      ..writeln()
      ..writeln('Muchas gracias. Quedamos atentos a tu confirmación.')
      ..write('_Pedido generado desde BarLytics_');
    return buffer.toString();
  }
}
