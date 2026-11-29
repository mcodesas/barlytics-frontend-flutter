import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/branch/branch_scope_provider.dart';
import '../../../../core/errors/error_mapper.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../productos/data/models/productos_response_model.dart';
import '../../data/models/inventario_response_model.dart';

class InventarioConteoState {
  const InventarioConteoState({
    this.productos = const <ProductosResponseModel>[],
    this.registrosHoy = const <int, InventarioResponseModel>{},
    this.ultimosConteos = const <int, InventarioResponseModel>{},
    this.conteosPendientes = const <int, InventarioResponseModel>{},
    this.ultimoConteoEn,
    this.guardandoProductos = const <int>{},
    this.loading = false,
    this.failure,
    this.sucursalId,
    this.actualizadoEn,
    this.reinicioId = 0,
    this.corteReinicio = 0,
  });

  final List<ProductosResponseModel> productos;
  final Map<int, InventarioResponseModel> registrosHoy;
  final Map<int, InventarioResponseModel> ultimosConteos;
  final Map<int, InventarioResponseModel> conteosPendientes;
  final DateTime? ultimoConteoEn;
  final Set<int> guardandoProductos;
  final bool loading;
  final Failure? failure;
  final int? sucursalId;
  final DateTime? actualizadoEn;
  final int reinicioId;
  final int corteReinicio;

  InventarioConteoState copyWith({
    List<ProductosResponseModel>? productos,
    Map<int, InventarioResponseModel>? registrosHoy,
    Map<int, InventarioResponseModel>? ultimosConteos,
    Map<int, InventarioResponseModel>? conteosPendientes,
    DateTime? ultimoConteoEn,
    Set<int>? guardandoProductos,
    bool? loading,
    Failure? failure,
    bool clearFailure = false,
    int? sucursalId,
    DateTime? actualizadoEn,
    int? reinicioId,
    int? corteReinicio,
  }) {
    return InventarioConteoState(
      productos: productos ?? this.productos,
      registrosHoy: registrosHoy ?? this.registrosHoy,
      ultimosConteos: ultimosConteos ?? this.ultimosConteos,
      conteosPendientes: conteosPendientes ?? this.conteosPendientes,
      ultimoConteoEn: ultimoConteoEn ?? this.ultimoConteoEn,
      guardandoProductos: guardandoProductos ?? this.guardandoProductos,
      loading: loading ?? this.loading,
      failure: clearFailure ? null : (failure ?? this.failure),
      sucursalId: sucursalId ?? this.sucursalId,
      actualizadoEn: actualizadoEn ?? this.actualizadoEn,
      reinicioId: reinicioId ?? this.reinicioId,
      corteReinicio: corteReinicio ?? this.corteReinicio,
    );
  }
}

class InventarioConteoNotifier extends StateNotifier<InventarioConteoState> {
  InventarioConteoNotifier(this._apiClient, this._initialSucursalId)
      : super(InventarioConteoState(sucursalId: _initialSucursalId)) {
    load(sucursalId: _initialSucursalId);
  }

  final ApiClient _apiClient;
  final int? _initialSucursalId;
  int _loadGeneration = 0;

  Future<void> load({int? sucursalId}) async {
    final generation = ++_loadGeneration;
    final selectedSucursalId =
        sucursalId ?? state.sucursalId ?? _initialSucursalId;

    if (selectedSucursalId == null) {
      state = const InventarioConteoState(
        failure: ValidationFailure(
          'Selecciona una sucursal antes de iniciar el conteo de inventario.',
        ),
      );
      return;
    }

    final branchChanged = state.sucursalId != selectedSucursalId;
    state = branchChanged
        ? InventarioConteoState(
            loading: true,
            sucursalId: selectedSucursalId,
          )
        : state.copyWith(
            loading: true,
            sucursalId: selectedSucursalId,
            clearFailure: true,
          );

    try {
      final productos = await _loadAllProducts(selectedSucursalId);
      final registros = await _loadInventoryRecords(selectedSucursalId);
      final estadosConciliacion =
          await _loadReconciliationStatuses(selectedSucursalId);
      final reinicio = await _loadReinicio(selectedSucursalId);
      final corte = reinicio.$2;
      final registrosHoy = _latestRecordsToday(registros.where((r) => (r.invtId ?? 0) > corte).toList());
      final ultimosConteos = _latestPhysicalCounts(registros);
      // Solo el stock real del catálogo determina la diferencia vigente.
      // La cantidad esperada histórica puede corresponder al momento previo
      // a la recepción de un pedido, por lo que no reemplaza al catálogo.
      final stockActual = <int, double>{
        for (final item in productos)
          if (item.prodId != null)
            item.prodId!: item.inventarioActual ?? 0,
      };
      final conteosPendientes = <int, InventarioResponseModel>{
        for (final entry in ultimosConteos.entries)
          if ((entry.value.invtId ?? 0) > corte &&
              entry.value.invtOrigen == 'CONTEO_FISICO' &&
              stockActual.containsKey(entry.key) &&
              ((entry.value.invtCantidad ?? 0) -
                      stockActual[entry.key]!).abs() > 0.0001 &&
              estadosConciliacion[entry.value.invtId] == 'PENDIENTE')
            entry.key: entry.value,
      };
      final ultimoConteoEn = _latestCountDate(ultimosConteos.values);
      if (!mounted || generation != _loadGeneration) return;

      state = InventarioConteoState(
        productos: productos,
        registrosHoy: registrosHoy,
        ultimosConteos: ultimosConteos,
        conteosPendientes: conteosPendientes,
        ultimoConteoEn: ultimoConteoEn,
        sucursalId: selectedSucursalId,
        actualizadoEn: DateTime.now(),
        reinicioId: reinicio.$1,
        corteReinicio: corte,
      );
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      state = state.copyWith(
        loading: false,
        failure: ErrorMapper.map(error),
      );
    }
  }

  Future<(int, int)> _loadReinicio(int sucursalId) async {
    final response = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/inventario/sucursal/$sucursalId/reinicio-conteo',
      (json) => Map<String, dynamic>.from(json as Map),
    );
    final data = response.data;
    if (data == null) throw StateError('No se pudo consultar la jornada de conteo.');
    return ((data['reinicio_id'] as num).toInt(), (data['ultimo_conteo_id'] as num).toInt());
  }

  Future<bool> iniciarNuevoConteo() async {
    final sucursalId = state.sucursalId;
    if (sucursalId == null || state.loading || state.guardandoProductos.isNotEmpty) return false;
    final esperado = state.reinicioId;
    state = state.copyWith(loading: true, clearFailure: true);
    try {
      await _apiClient.post<Object?>(
        '/api/v1/inventario/sucursal/$sucursalId/reinicio-conteo',
        <String, dynamic>{},
        (json) => json,
        queryParameters: {'reinicioEsperado': esperado},
      );
      if (!mounted) return false;
      await load(sucursalId: sucursalId);
      return mounted && state.failure == null;
    } catch (error) {
      if (mounted) state = state.copyWith(loading: false, failure: ErrorMapper.map(error));
      return false;
    }
  }

  Future<bool> registrarConteo({
    required ProductosResponseModel producto,
    required double cantidad,
    int? reinicioEsperado,
  }) async {
    final productId = producto.prodId;
    final sucursalId = state.sucursalId ?? producto.sucuId;
    if (productId == null || sucursalId == null || !cantidad.isFinite || cantidad < 0) return false;
    if (state.loading || state.guardandoProductos.contains(productId)) return false;
    if (reinicioEsperado != null && reinicioEsperado != state.reinicioId) {
      state = state.copyWith(failure: const ValidationFailure('Se inició un nuevo conteo. Actualiza la lista.'));
      return false;
    }

    if (producto.sucuId != null && producto.sucuId != sucursalId) {
      state = state.copyWith(
        failure: const ValidationFailure(
          'El producto no pertenece a la sucursal activa. Actualiza la lista e inténtalo nuevamente.',
        ),
      );
      return false;
    }

    state = state.copyWith(
      guardandoProductos: {...state.guardandoProductos, productId},
      clearFailure: true,
    );

    try {
      // Cada observación física es independiente, incluso el mismo día.
      // No actualizar un ID anterior: puede estar conciliado y auditado.
      final payload = <String, dynamic>{
        'prodId': productId,
        'sucuId': sucursalId,
        'invtCantidad': cantidad,
        'reinicioId': reinicioEsperado ?? state.reinicioId,
        'invtFecha': DateTime.now().toIso8601String(),
      };
      final response = await _apiClient.post<InventarioResponseModel>(
        '/api/v1/inventario',
        payload,
        (json) => InventarioResponseModel.fromJson(
          Map<String, dynamic>.from(json as Map),
        ),
      );
      final saved = response.data;
      if (saved == null || saved.invtId == null) {
        final saving = {...state.guardandoProductos}..remove(productId);
        state = state.copyWith(
          guardandoProductos: saving,
          failure: const ValidationFailure(
            'No se confirmó el nuevo conteo. Actualiza la lista antes de reintentar.',
          ),
        );
        return false;
      }

      final updatedRecords = <int, InventarioResponseModel>{
        ...state.registrosHoy,
        productId: saved,
      };
      final updatedLastCounts = <int, InventarioResponseModel>{
        ...state.ultimosConteos,
        productId: saved,
      };
      final updatedPending = <int, InventarioResponseModel>{
        ...state.conteosPendientes,
      };
      // Guardar un conteo no cambia las existencias. Comparar contra
      // inventarioActual (no contra el esperado histórico del conteo).
      if (saved.invtOrigen == 'CONTEO_FISICO' &&
          ((saved.invtCantidad ?? 0) -
                  (producto.inventarioActual ?? 0)).abs() > 0.0001) {
        updatedPending[productId] = saved;
      } else {
        updatedPending.remove(productId);
      }

      // Nunca simular una sincronización modificando inventarioActual.
      final updatedProducts = state.productos;
      final saving = {...state.guardandoProductos}..remove(productId);
      final savedDate = DateTime.tryParse(saved.invtFecha ?? '');

      state = state.copyWith(
        productos: updatedProducts,
        registrosHoy: updatedRecords,
        ultimosConteos: updatedLastCounts,
        conteosPendientes: updatedPending,
        ultimoConteoEn: savedDate ?? state.ultimoConteoEn,
        guardandoProductos: saving,
        actualizadoEn: DateTime.now(),
        clearFailure: true,
      );
      return true;
    } catch (error) {
      final saving = {...state.guardandoProductos}..remove(productId);
      state = state.copyWith(
        guardandoProductos: saving,
        failure: ErrorMapper.map(error),
      );
      return false;
    }
  }

  Future<bool> sincronizarDiferencias({
    required List<InventarioResponseModel> registros,
    required String motivo,
    required String observacion,
  }) async {
    if (registros.isEmpty) return true;
    state = state.copyWith(loading: true, clearFailure: true);
    try {
      for (final registro in registros) {
        if (registro.invtId == null) continue;
        await _apiClient.post<Object?>(
          '/api/v1/inventario/sincronizar-conteo',
          <String, dynamic>{
            'invtId': registro.invtId,
            'motivo': motivo,
            'observacion': observacion,
          },
          (json) => json,
        );
      }
      await load(sucursalId: state.sucursalId);
      return true;
    } catch (error) {
      state = state.copyWith(loading: false, failure: ErrorMapper.map(error));
      return false;
    }
  }

  Future<List<ProductosResponseModel>> _loadAllProducts(int sucursalId) async {
    final items = <ProductosResponseModel>[];
    var page = 0;
    var last = false;

    while (!last) {
      final response = await _apiClient.get<ProductosPageResponseModel>(
        '/api/v1/productos/page',
        (json) => ProductosPageResponseModel.fromJson(
          Map<String, dynamic>.from(json as Map),
        ),
        queryParameters: <String, dynamic>{
          'page': page,
          'size': 100,
          'sucursalId': sucursalId,
          'sortBy': 'nombre',
          'direction': 'ASC',
        },
      );
      final result = response.data ?? const ProductosPageResponseModel();
      items.addAll(
        result.content.where(
          (product) => product.sucuId == null || product.sucuId == sucursalId,
        ),
      );
      last = result.last || result.content.isEmpty;
      page += 1;
      if (page > 100) break;
    }

    items.sort(
      (a, b) => (a.prodNombre ?? '').toLowerCase().compareTo(
            (b.prodNombre ?? '').toLowerCase(),
          ),
    );
    return items;
  }

  Future<List<InventarioResponseModel>> _loadInventoryRecords(
    int sucursalId,
  ) async {
    final response = await _apiClient.get<List<InventarioResponseModel>>(
      '/api/v1/inventario/sucursal/$sucursalId',
      (json) => (json as List? ?? const <Object>[])
          .whereType<Map>()
          .map(
            (item) => InventarioResponseModel.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((item) => item.sucuId == null || item.sucuId == sucursalId)
          .toList(growable: false),
    );
    return response.data ?? const <InventarioResponseModel>[];
  }

  Future<Map<int, String>> _loadReconciliationStatuses(
    int sucursalId,
  ) async {
    final response = await _apiClient.get<List<Map<String, dynamic>>>(
      '/api/v1/inventario/administracion',
      (json) => (json as List? ?? const <Object>[])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false),
      queryParameters: <String, dynamic>{
        'sucursalId': sucursalId,
      },
    );

    final result = <int, String>{};
    for (final row in response.data ?? const <Map<String, dynamic>>[]) {
      final rawId = row['conteo_id'];
      final id = rawId is num
          ? rawId.toInt()
          : int.tryParse(rawId?.toString() ?? '');
      if (id == null) continue;
      result[id] = (row['estado']?.toString() ?? '').trim().toUpperCase();
    }
    return result;
  }

  Map<int, InventarioResponseModel> _latestPhysicalCounts(
    List<InventarioResponseModel> records,
  ) {
    final result = <int, InventarioResponseModel>{};

    for (final record in records) {
      if (!(record.invtOrigen ?? '').startsWith('CONTEO_FISICO')) continue;
      final productId = record.prodId;
      final date = DateTime.tryParse(record.invtFecha ?? '');
      if (productId == null || date == null) continue;

      final current = result[productId];
      final currentDate = DateTime.tryParse(current?.invtFecha ?? '');
      if (current == null ||
          currentDate == null ||
          date.isAfter(currentDate) ||
          (date.isAtSameMomentAs(currentDate) &&
              (record.invtId ?? 0) > (current.invtId ?? 0))) {
        result[productId] = record;
      }
    }
    return result;
  }

  DateTime? _latestCountDate(
    Iterable<InventarioResponseModel> records,
  ) {
    DateTime? latest;
    for (final record in records) {
      final date = DateTime.tryParse(record.invtFecha ?? '');
      if (date == null) continue;
      if (latest == null || date.isAfter(latest)) latest = date;
    }
    return latest;
  }

  Map<int, InventarioResponseModel> _latestRecordsToday(
    List<InventarioResponseModel> records,
  ) {
    final today = DateTime.now();
    final result = <int, InventarioResponseModel>{};

    for (final record in records) {
      if (!(record.invtOrigen ?? '').startsWith('CONTEO_FISICO')) continue;
      final productId = record.prodId;
      final date = DateTime.tryParse(record.invtFecha ?? '');
      if (productId == null || date == null || !_sameDay(today, date)) continue;

      final current = result[productId];
      final currentDate = DateTime.tryParse(current?.invtFecha ?? '');
      if (current == null ||
          currentDate == null ||
          date.isAfter(currentDate) ||
          (date.isAtSameMomentAs(currentDate) &&
              (record.invtId ?? 0) > (current.invtId ?? 0))) {
        result[productId] = record;
      }
    }
    return result;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;


}

final inventarioConteoProvider = StateNotifierProvider.autoDispose<
    InventarioConteoNotifier, InventarioConteoState>((ref) {
  final activeBranchId = ref.watch(
    branchScopeProvider.select((state) => state.activeBranchId),
  );
  return InventarioConteoNotifier(
    ref.watch(apiClientProvider),
    activeBranchId,
  );
});
