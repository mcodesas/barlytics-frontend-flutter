import '../../../productos/data/models/productos_response_model.dart';

String? validarVentaPresentacion(double? valor, double? unidades) {
  if (valor == null || !valor.isFinite || valor <= 0 || valor % 1 != 0 || valor >= 1e15) {
    return 'Ingresa un precio entero positivo para la presentación.';
  }
  if (unidades == null || !unidades.isFinite || unidades <= 1 || unidades % 1 != 0 || unidades >= 1e10) {
    return 'La presentación debe contener unidades enteras, al menos 2.';
  }
  return null;
}

/// Modelo de respuesta del módulo Precios basado en la colección Postman.
class PreciosResponseModel {
  const PreciosResponseModel({
    this.precId,
    this.prodId,
    this.sucuId,
    this.precEstado,
    this.precValorVenta,
    this.precValorVentaPresentacion,
    this.precCantidadPresentacion,
    this.precNombrePresentacion,
    this.precValorCompra,
    this.precFechaInicia,
    this.precFechaFinaliza,
    this.precAplicaImpuesto,
    this.precPorcentajeImpuesto,
    this.precValorImpuesto,
    this.precRegistradoPor,
    this.precFechaCambio,
  });

  final int? precId;
  final int? prodId;
  final int? sucuId;
  final int? precEstado;
  final double? precValorVenta;
  final double? precValorVentaPresentacion;
  final double? precCantidadPresentacion;
  final String? precNombrePresentacion;
  final double? precValorCompra;
  final String? precFechaInicia;
  final String? precFechaFinaliza;
  final int? precAplicaImpuesto;
  final double? precPorcentajeImpuesto;
  final double? precValorImpuesto;
  final String? precRegistradoPor;
  final String? precFechaCambio;

  factory PreciosResponseModel.desdeProducto(ProductosResponseModel product) => PreciosResponseModel(
      precId: product.precioVigenteId,
      prodId: product.prodId,
      sucuId: product.sucuId,
      precEstado: 1,
      precValorVenta: product.precioVentaVigente,
      precValorVentaPresentacion: product.precioVentaPresentacionVigente,
      precCantidadPresentacion: product.precioVentaPresentacionVigente == null ? null : product.prodCantidadCompra,
      precNombrePresentacion: product.precioVentaPresentacionVigente == null ? null : product.prodPresentacionCompra,
      precValorCompra: product.precioCompraVigente,
      precAplicaImpuesto: product.precioAplicaImpuesto,
      precPorcentajeImpuesto: product.precioPorcentajeImpuesto,
    );

  factory PreciosResponseModel.fromJson(Map<String, dynamic> json) => PreciosResponseModel(
        precId: (json['precId'] as num?)?.toInt(),
        prodId: (json['prodId'] as num?)?.toInt(),
        sucuId: (json['sucuId'] as num?)?.toInt(),
        precEstado: (json['precEstado'] as num?)?.toInt(),
        precValorVenta: (json['precValorVenta'] as num?)?.toDouble(),
        precValorVentaPresentacion: (json['precValorVentaPresentacion'] as num?)?.toDouble(),
        precCantidadPresentacion: (json['precCantidadPresentacion'] as num?)?.toDouble(),
        precNombrePresentacion: json['precNombrePresentacion']?.toString(),
        precValorCompra: (json['precValorCompra'] as num?)?.toDouble(),
        precFechaInicia: json['precFechaInicia']?.toString(),
        precFechaFinaliza: json['precFechaFinaliza']?.toString(),
        precAplicaImpuesto: (json['precAplicaImpuesto'] as num?)?.toInt(),
        precPorcentajeImpuesto: (json['precPorcentajeImpuesto'] as num?)?.toDouble(),
        precValorImpuesto: (json['precValorImpuesto'] as num?)?.toDouble(),
        precRegistradoPor: json['precRegistradoPor']?.toString(),
        precFechaCambio: json['precFechaCambio']?.toString(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'precId': precId,
        'prodId': prodId,
        'sucuId': sucuId,
        'precEstado': precEstado,
        'precValorVenta': precValorVenta,
        'precValorVentaPresentacion': precValorVentaPresentacion,
        'precCantidadPresentacion': precCantidadPresentacion,
        'precNombrePresentacion': precNombrePresentacion,
        'precValorCompra': precValorCompra,
        'precFechaInicia': precFechaInicia,
        'precFechaFinaliza': precFechaFinaliza,
        'precAplicaImpuesto': precAplicaImpuesto,
        'precPorcentajeImpuesto': precPorcentajeImpuesto,
        'precValorImpuesto': precValorImpuesto,
        'precRegistradoPor': precRegistradoPor,
        'precFechaCambio': precFechaCambio,
      };

  double? precioPresentacionPara(ProductosResponseModel? producto) {
    if (producto == null || precEstado != 1 ||
        prodId != producto.prodId || sucuId != producto.sucuId ||
        producto.prodCompraPorCantidad != 1 ||
        (producto.prodTipoControl ?? 'NORMAL').toUpperCase() != 'NORMAL' ||
        (producto.prodUnidadBase ?? 'UND').toUpperCase() != 'UND' ||
        precCantidadPresentacion != producto.prodCantidadCompra ||
        (precNombrePresentacion ?? 'Paquete') !=
            ((producto.prodPresentacionCompra ?? '').trim().isEmpty ? 'Paquete' : producto.prodPresentacionCompra!.trim()) ||
        validarVentaPresentacion(precValorVentaPresentacion, precCantidadPresentacion) != null) {
      return null;
    }
    return precValorVentaPresentacion;
  }

  Object? get id => precId;

  String label() {
    final values = <Object?>[precId, prodId, sucuId, precEstado];
    return values.where((e) => e != null && e.toString().isNotEmpty).join(' · ');
  }
}
