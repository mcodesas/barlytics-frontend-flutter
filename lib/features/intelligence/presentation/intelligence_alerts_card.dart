import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/branch/branch_scope_provider.dart';
import '../../../app/theme/app_palette.dart';
import '../../navigation/presentation/providers/active_role_provider.dart';
import '../data/intelligence_api.dart';

class IntelligenceAlertsCard extends ConsumerStatefulWidget {
  const IntelligenceAlertsCard({super.key,required this.branch,this.initiallyExpanded=false,this.compact=false});
  final int branch;
  final bool initiallyExpanded;
  final bool compact;
  @override
  ConsumerState<IntelligenceAlertsCard> createState()=>_IntelligenceAlertsCardState();
}

class _IntelligenceAlertsCardState extends ConsumerState<IntelligenceAlertsCard> with WidgetsBindingObserver{
  static const names={'STOCK':'Productos agotados o con stock bajo','EXPIRY':'Productos próximos a vencer','CASH':'Diferencias de caja',
    'ORDERS':'Pedidos pendientes','COUNT':'Diferencias del último conteo físico','FINANCE':'Ganancias, ingresos y gastos'};
  static const recommendations={'STOCK':'Revisa existencias y compras antes de reponer.', 'EXPIRY':'Comprueba el lote y la fecha antes de vender.', 'CASH':'Contrasta los pagos y el arqueo original.', 'ORDERS':'Verifica la recepción con el proveedor.', 'COUNT':'Revisa el conteo físico y sus movimientos.', 'FINANCE':'Consulta los reportes de los periodos comparados.'};
  static const descriptions={'STOCK':'Último saldo operativo, sin mezclar conteos físicos.',
    'EXPIRY':'Productos activos con existencias y fecha de vencimiento.',
    'CASH':'Arqueos con diferencias de los últimos 30 días.',
    'ORDERS':'Pedidos confirmados que siguen pendientes de recepción.',
    'COUNT':'Diferencias históricas al contar, no pérdidas confirmadas.',
    'FINANCE':'Compara dos periodos completos de siete días.'};
  Set<String> available={},enabled={};
  List<Map<String,dynamic>> categories=[];
  final expiry=TextEditingController(text:'7'),orders=TextEditingController(text:'3'),
    cash=TextEditingController(text:'0'),decline=TextEditingController(text:'20');
  bool busy=false,editing=false,loaded=false,expanded=false,foreground=true;
  bool? notifyInApp;
  final Set<String> expandedRules={};
  int generation=0;
  String? error;
  Timer? timer;
  @override
  void initState(){
    super.initState();WidgetsBinding.instance.addObserver(this);
    expanded=widget.initiallyExpanded;
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&(expanded||widget.compact))_load(finance:expanded);});
    timer=Timer.periodic(const Duration(minutes:2),(_){
      if(mounted&&expanded&&foreground&&!editing&&!busy&&ModalRoute.of(context)?.isCurrent!=false)_load();
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){foreground=state==AppLifecycleState.resumed;}
  @override
  void dispose(){generation++;timer?.cancel();WidgetsBinding.instance.removeObserver(this);expiry.dispose();orders.dispose();cash.dispose();decline.dispose();super.dispose();}
  bool active(int g)=>mounted&&g==generation&&ref.read(branchScopeProvider).activeBranchId==widget.branch;
  void reset(){
    generation++;
    if(mounted)setState((){busy=false;editing=false;loaded=false;notifyInApp=null;available={};enabled={};categories=[];expandedRules.clear();error=null;});
    if(mounted&&(expanded||widget.compact))WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)_load(finance:expanded);});
  }
  void readSettings(Map<String,dynamic> response){
    final settings=Map<String,dynamic>.from(response['settings'] as Map);
    available=(response['available'] as List).whereType<String>().where(names.containsKey).toSet();
    enabled=(settings['enabled'] as List).whereType<String>().where(available.contains).toSet();
    expiry.text=settings['expiryDays'].toString();orders.text=settings['orderDays'].toString();
    cash.text=settings['cashDifference'].toString();decline.text=settings['declinePercent'].toString();
  }
  Future<void> _load({bool finance=false}) async{
    if(busy||editing||!mounted||ref.read(branchScopeProvider).activeBranchId!=widget.branch)return;
    final g=++generation;setState((){busy=true;error=null;});
    try{
      final result=await ref.read(intelligenceApiProvider).alerts(widget.branch,includeFinance:finance);
      if(!active(g))return;
      final delivery=await ref.read(intelligenceApiProvider).alertDeliverySettings(widget.branch);
      if(!active(g))return;
      final next=(result['categories'] as List).whereType<Map>().map((x)=>Map<String,dynamic>.from(x)).toList();
      setState((){
        readSettings(result);
        notifyInApp=delivery['notifyInApp']==true;
        final previousFinance=categories.where((c)=>c['rule']=='FINANCE').toList();
        categories=next;
        if(!finance&&enabled.contains('FINANCE')&&available.contains('FINANCE'))categories.addAll(previousFinance);
        loaded=true;
      });
    }catch(_){
      if(active(g)){
        setState((){categories=[];error='No se pudieron verificar las alertas. No significa que no existan incidencias.';});
        try{
          final config=await ref.read(intelligenceApiProvider).alertSettings(widget.branch);
          if(active(g))setState((){readSettings(config);loaded=true;});
        }catch(_){if(active(g))setState(()=>loaded=false);}
      }
    }
    finally{if(active(g))setState(()=>busy=false);}
  }
  Future<void> _save() async{
    if(busy)return;
    final exp=int.tryParse(expiry.text),ord=int.tryParse(orders.text),diff=num.tryParse(cash.text.replaceAll(',','.')),dec=num.tryParse(decline.text.replaceAll(',','.'));
    if(exp==null||exp<0||exp>30||ord==null||ord<1||ord>365||diff==null||!diff.isFinite||diff<0||diff>1000000000||dec==null||!dec.isFinite||dec<1||dec>100){
      setState(()=>error='Revisa los límites de la configuración.');return;
    }
    final g=++generation;setState((){busy=true;error=null;});
    try{
      final r=await ref.read(intelligenceApiProvider).saveAlertSettings(widget.branch,{'enabled':enabled.toList()..sort(),
        'expiryDays':exp,'orderDays':ord,'cashDifference':diff,'declinePercent':dec});
      if(!active(g))return;
      setState((){readSettings(r);editing=false;categories=[];});
    }catch(_){if(active(g))setState(()=>error='No se guardó la configuración. Comprueba los permisos y los valores.');}
    finally{if(active(g))setState(()=>busy=false);}
    if(active(g)&&!editing)await _load(finance:true);
  }
  Future<void> _delivery(bool enabled) async{
    if(busy||notifyInApp==null)return;
    final g=++generation;setState((){busy=true;error=null;});
    try{
      final result=await ref.read(intelligenceApiProvider).saveAlertDelivery(widget.branch,enabled);
      if(!active(g))return;
      if(result['notifyInApp']!=enabled)throw const FormatException('Preferencia no confirmada');
      setState(()=>notifyInApp=enabled);
    }catch(_){if(active(g))setState(()=>error='No se confirmó el cambio de notificaciones.');}
    finally{if(active(g))setState(()=>busy=false);}
  }
  String amount(dynamic value){
    if(value is num) return value.toStringAsFixed(value%1==0?0:2);
    return value?.toString()??'—';
  }
  String findingTitle(String rule,Map item){
    final name=item['title'].toString();
    if(rule!='STOCK')return name;
    final value=item['value'];
    if(value is num&&value<0)return '$name · Stock negativo';
    if(value is num&&value==0)return '$name · Agotado';
    return '$name · Stock bajo';
  }
  String findingDetail(String rule,Map item){
    final value=amount(item['value']),reference=amount(item['reference']);
    return switch(rule){
      'STOCK'=>'Stock actual: $value · Mínimo configurado: $reference',
      'EXPIRY'=>item['value'] is num&&(item['value'] as num)<0?'Vencido hace ${amount((item['value'] as num).abs())} días':'Vence en $value días',
      'ORDERS'=>'Pendiente de recepción desde hace $value días',
      'COUNT'=>'Conteo: $value · Esperado: $reference · ${item['detail']}',
      'CASH'=>'Diferencia: $value · ${item['detail']}',
      _=>'Valor actual: $value · Referencia: $reference · ${item['detail']}',
    };
  }
  Widget field(TextEditingController controller,String label)=>Padding(padding:const EdgeInsets.only(bottom:8),child:TextField(
    controller:controller,enabled:!busy,keyboardType:const TextInputType.numberWithOptions(decimal:true),
    decoration:InputDecoration(labelText:label,border:const OutlineInputBorder())));
  @override
  Widget build(BuildContext context){
    ref.listen(selectedRolesProvider,(old,next){if(old!=next)reset();});
    ref.listen(branchScopeProvider,(old,next){if(old?.activeBranchId!=next.activeBranchId)reset();});
    final colors=Theme.of(context).colorScheme;
    final total=categories.fold<int>(0,(n,c)=>n+((c['findings'] as List?)?.length??0));
    final palette=ref.watch(selectedAppPaletteProvider);
    final critical=categories.fold<int>(0,(n,c)=>n+((c['findings'] as List?)??const []).whereType<Map>().where((f)=>f['severity']=='CRITICAL').length);
    final tile=ExpansionTile(
      initiallyExpanded:widget.initiallyExpanded,
      onExpansionChanged:(open){setState(()=>expanded=open);if(open&&(!loaded||widget.compact))_load(finance:true);},
      leading:Icon(widget.compact?Icons.auto_awesome_rounded:Icons.notifications_active_outlined,color:widget.compact?palette.secondary:colors.primary),
      title:Text(widget.compact?'Alertas inteligentes':'Alertas del negocio',style:widget.compact?TextStyle(color:palette.textPrimary,fontWeight:FontWeight.w900,fontSize:16):null),
      subtitle:Text(error!=null?'Revisión no confirmada':loaded?(enabled.isEmpty?'Monitoreo sin reglas activas':categories.isEmpty?'Consulta el detalle para revisar las reglas':total==0?'Sin hallazgos en la revisión':'$total hallazgos${critical>0?' · $critical críticos':''}'):busy?'Consultando alertas…':'Toca para consultar las alertas',style:widget.compact?TextStyle(color:palette.textSecondary,fontSize:12):null),
      childrenPadding:const EdgeInsets.all(12),children:[
        if(busy)const LinearProgressIndicator(),
        if(error!=null)Text(error!,style:TextStyle(color:colors.error)),
        if(!loaded&&!busy)TextButton(onPressed:()=>_load(finance:true),child:const Text('Cargar alertas')),
        if(loaded&&!editing) ...[
          if(!widget.compact&&notifyInApp!=null)SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Avisarme dentro de BarLytics'),subtitle:const Text('Avisos operativos mientras la aplicación está abierta. No incluye push con la aplicación cerrada ni alertas financieras.'),value:notifyInApp!,onChanged:busy?null:_delivery),
          Wrap(spacing:8,children:[
            OutlinedButton.icon(onPressed:busy?null:()=>_load(finance:true),icon:const Icon(Icons.refresh),label:const Text('Actualizar todo')),
            OutlinedButton.icon(onPressed:busy?null:()=>setState(()=>editing=true),icon:const Icon(Icons.settings_outlined),label:const Text('Configurar')),
          ]),
          if(enabled.isEmpty)const Text('Activa las reglas permitidas para empezar el monitoreo.'),
          if(enabled.isNotEmpty&&categories.isNotEmpty&&total==0&&error==null)
            const Text('Sin incidencias en las categorías revisadas.'),
          for(final c in categories)...[
            if(!widget.compact||(c['findings'] as List).isNotEmpty)...[
              const Divider(),
              if(widget.compact)
                ListTile(dense:true,contentPadding:EdgeInsets.zero,
                  leading:Icon(Icons.warning_amber_rounded,color:colors.tertiary),
                  title:Text(names[c['rule']]??'Alerta',style:const TextStyle(fontWeight:FontWeight.bold)),
                  subtitle:Text('${(c['findings'] as List).length} hallazgos'),
                  trailing:Icon(expandedRules.contains(c['rule'])?Icons.expand_less:Icons.expand_more),
                  onTap:()=>setState((){final rule=c['rule'].toString();if(!expandedRules.remove(rule))expandedRules.add(rule);}),
                )
              else Text('${names[c['rule']]??'Alerta'} · ${(c['findings'] as List).length}',style:const TextStyle(fontWeight:FontWeight.bold)),
              if(!widget.compact)Text('Revisado: ${c['checkedAt']}'),
              if(c['partial']==true)const Text('Resultado parcial: hay más hallazgos disponibles en el módulo correspondiente.'),
              if((c['findings'] as List).isEmpty)const Text('Sin hallazgos para los límites configurados en esta revisión.'),
              if(!widget.compact||expandedRules.contains(c['rule']))
              for(final item in (c['findings'] as List).whereType<Map>().take(100))
                ListTile(dense:true,contentPadding:EdgeInsets.zero,
                  leading:Icon(item['severity']=='CRITICAL'?Icons.error_outline:Icons.warning_amber_rounded,
                    color:item['severity']=='CRITICAL'?colors.error:colors.tertiary),
                  title:Text(findingTitle(c['rule'].toString(),item)),
                  subtitle:Text('${findingDetail(c['rule'].toString(),item)}\n${recommendations[c['rule']] ?? ''}')),

            ],
          ],
          const Text('Las alertas no cambian el inventario, la caja ni los pedidos. Las financieras se actualizan al abrir o pulsar Actualizar todo.'),
        ],
        if(editing)...[
          if(widget.compact&&notifyInApp!=null)SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Avisarme dentro de BarLytics'),value:notifyInApp!,onChanged:busy?null:_delivery),
          for(final rule in names.keys.where(available.contains))
            SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(names[rule]!),subtitle:Text(descriptions[rule]!),
              value:enabled.contains(rule),onChanged:busy?null:(v)=>setState((){if(v){enabled.add(rule);}else{enabled.remove(rule);}})),
          if(available.contains('EXPIRY'))field(expiry,'Días antes del vencimiento (0–30)'),
          if(available.contains('ORDERS'))field(orders,'Antigüedad del pedido en días (1–365)'),
          if(available.contains('CASH'))field(cash,'Diferencia absoluta mínima de caja'),
          if(available.contains('FINANCE'))field(decline,'Variación financiera mínima (%)'),
          Wrap(spacing:8,children:[
            FilledButton(onPressed:busy?null:_save,child:const Text('Guardar preferencias')),
            TextButton(onPressed:busy?null:(){setState(()=>editing=false);_load(finance:true);},child:const Text('Cancelar')),
          ]),
        ],
      ],
    );
    if(!widget.compact)return Card(child:tile);
    return Container(
      decoration:palette.panelDecoration(baseRadius:22,tint:palette.secondary,elevated:false),
      child:Material(type:MaterialType.transparency,child:Theme(
        data:Theme.of(context).copyWith(dividerColor:Colors.transparent),child:tile)),
    );
  }
}
