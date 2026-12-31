import 'package:intl/intl.dart';

import '../../../core/utils/currency_utils.dart';

enum EstadoDocumento { vigente, porVencer, hoy, vencido, sinVencimiento }

class Vigencia {
  const Vigencia(this.estado, this.dias);

  factory Vigencia.fromJson(Map<String, dynamic> json) {
    final estado = switch (json['etapa']) {
      'VIGENTE' => EstadoDocumento.vigente,
      'POR_VENCER' => EstadoDocumento.porVencer,
      'HOY' => EstadoDocumento.hoy,
      'VENCIDO' => EstadoDocumento.vencido,
      'SIN_VENCIMIENTO' => EstadoDocumento.sinVencimiento,
      _ => throw const FormatException('Vigencia desconocida'),
    };
    return Vigencia(estado, json['dias'] as int?);
  }

  final EstadoDocumento estado;
  final int? dias;

  String get etiqueta => switch (estado) {
    EstadoDocumento.vigente => 'Vigente',
    EstadoDocumento.sinVencimiento => 'Sin vencimiento',
    EstadoDocumento.hoy => 'Vence hoy',
    EstadoDocumento.porVencer => dias == 1 ? 'Vence mañana' : 'Vence en $dias días',
    EstadoDocumento.vencido => dias == -1 ? 'Venció ayer' : 'Venció hace ${dias!.abs()} días',
  };

  bool get proximo => estado == EstadoDocumento.porVencer || estado == EstadoDocumento.hoy;
  bool get vencido => estado == EstadoDocumento.vencido;
  bool get requiereAtencion => vencido || proximo;
}

String fechaDocumento(DateTime fecha) => DateFormat('dd/MM/yyyy').format(fecha);
String fechaApi(DateTime fecha) => DateFormat('yyyy-MM-dd').format(fecha);

class AvisoDocumento {
  AvisoDocumento.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        revision = json['revision'] as int,
        nombre = json['nombre'] as String,
        vencimiento = DateTime.parse(json['vencimiento'] as String),
        etapa = json['vigencia']['etapa'] as String,
        vigencia = Vigencia.fromJson(json['vigencia'] as Map<String, dynamic>);

  final int id;
  final int revision;
  final String nombre;
  final DateTime vencimiento;
  final String etapa;
  final Vigencia vigencia;
}

class Documento {
  Documento.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        revision = json['revision'] as int,
        nombre = json['nombre'] as String,
        entidad = json['entidad'] as String?,
        numero = json['numero'] as String?,
        expedicion = DateTime.tryParse(json['expedicion'] as String? ?? ''),
        vencimiento = DateTime.tryParse(json['vencimiento'] as String? ?? ''),
        diasAviso = json['diasAviso'] as int,
        costo = (json['costo'] as num?)?.toInt(),
        notas = json['notas'] as String?,
        tipoArchivo = json['tipoArchivo'] as String?,
        estado = json['estado'] as String,
        vigencia = Vigencia.fromJson(json['vigencia'] as Map<String, dynamic>);

  final int id;
  final int revision;
  final String nombre;
  final String? entidad;
  final String? numero;
  final DateTime? expedicion;
  final DateTime? vencimiento;
  final int diasAviso;
  final int? costo;
  final String? notas;
  final String? tipoArchivo;
  final String estado;
  final Vigencia vigencia;

  bool get activo => estado == 'ACTIVO';
  bool get archivado => estado == 'ARCHIVADO';
  String get costoTexto => costo == null
      ? 'Costo sin registrar'
      : costo == 0 ? 'Sin costo' : CurrencyUtils.format(costo);

  String get extension => switch (tipoArchivo) {
    'application/pdf' => 'pdf',
    'image/png' => 'png',
    'image/jpeg' => 'jpg',
    _ => throw const FormatException('Formato desconocido'),
  };

  bool coincide(String texto) => [nombre, entidad, numero].any(
      (valor) => valor?.toLowerCase().contains(texto.trim().toLowerCase()) ?? false);
}
