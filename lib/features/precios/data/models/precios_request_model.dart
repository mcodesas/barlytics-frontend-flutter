/// Modelo de request para crear o actualizar registros del módulo Precios.
class PreciosRequestModel {
  const PreciosRequestModel({
    this.precEstado,
    this.precFechaInicia,
    this.precValorCompra,
    this.precValorVenta,
    this.precValorVentaPresentacion,
    this.ventaPorPresentacion,
    this.prodId,
    this.sucuId,
    this.precFechaFinaliza,
    this.precAplicaImpuesto,
    this.precPorcentajeImpuesto,
    this.precValorImpuesto,
    this.prodCompraPorCantidad,
    this.prodCantidadCompra,
    this.prodPresentacionCompra,
  });

  final int? precEstado;
  final String? precFechaInicia;
  final double? precValorCompra;
  final double? precValorVenta;
  final double? precValorVentaPresentacion;
  final bool? ventaPorPresentacion;
  final int? prodId;
  final int? sucuId;
  final String? precFechaFinaliza;
  final int? precAplicaImpuesto;
  final double? precPorcentajeImpuesto;
  final double? precValorImpuesto;
  final int? prodCompraPorCantidad;
  final double? prodCantidadCompra;
  final String? prodPresentacionCompra;

  factory PreciosRequestModel.fromJson(Map<String, dynamic> json) => PreciosRequestModel(
        precEstado: (json['precEstado'] as num?)?.toInt(),
        precFechaInicia: json['precFechaInicia']?.toString(),
        precValorCompra: (json['precValorCompra'] as num?)?.toDouble(),
        precValorVenta: (json['precValorVenta'] as num?)?.toDouble(),
        precValorVentaPresentacion: (json['precValorVentaPresentacion'] as num?)?.toDouble(),
        ventaPorPresentacion: json['ventaPorPresentacion'] as bool?,
        prodId: (json['prodId'] as num?)?.toInt(),
        sucuId: (json['sucuId'] as num?)?.toInt(),
        precFechaFinaliza: json['precFechaFinaliza']?.toString(),
        precAplicaImpuesto: (json['precAplicaImpuesto'] as num?)?.toInt(),
        precPorcentajeImpuesto: (json['precPorcentajeImpuesto'] as num?)?.toDouble(),
        precValorImpuesto: (json['precValorImpuesto'] as num?)?.toDouble(),
        prodCompraPorCantidad: (json['prodCompraPorCantidad'] as num?)?.toInt(),
        prodCantidadCompra: (json['prodCantidadCompra'] as num?)?.toDouble(),
        prodPresentacionCompra: json['prodPresentacionCompra']?.toString(),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (precEstado != null) 'precEstado': precEstado,
        if (precFechaInicia != null) 'precFechaInicia': precFechaInicia,
        if (precValorCompra != null) 'precValorCompra': precValorCompra,
        if (precValorVenta != null) 'precValorVenta': precValorVenta,
        if (precValorVentaPresentacion != null) 'precValorVentaPresentacion': precValorVentaPresentacion,
        if (ventaPorPresentacion != null) 'ventaPorPresentacion': ventaPorPresentacion,
        if (prodId != null) 'prodId': prodId,
        if (sucuId != null) 'sucuId': sucuId,
        if (precFechaFinaliza != null) 'precFechaFinaliza': precFechaFinaliza,
        if (precAplicaImpuesto != null) 'precAplicaImpuesto': precAplicaImpuesto,
        if (precPorcentajeImpuesto != null) 'precPorcentajeImpuesto': precPorcentajeImpuesto,
        if (precValorImpuesto != null) 'precValorImpuesto': precValorImpuesto,
        if (prodCompraPorCantidad != null)
          'prodCompraPorCantidad': prodCompraPorCantidad,
        if (prodCantidadCompra != null) 'prodCantidadCompra': prodCantidadCompra,
        if (prodPresentacionCompra != null)
          'prodPresentacionCompra': prodPresentacionCompra,
      };
}
