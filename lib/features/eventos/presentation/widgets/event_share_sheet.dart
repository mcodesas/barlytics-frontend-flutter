import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'event_visual_kit.dart';

/// En las redes se debe compartir el HTML público con metadatos del afiche,
/// nunca la raíz del sitio ni la ruta Flutter con información genérica.
String eventSocialPreviewUrl(Map<String,dynamic> event,String fallback,
    {Uri? websiteUri}){
  final supplied=event['enlaceCompartir']?.toString().trim()??'';
  final candidate=Uri.tryParse(supplied);
  final fallbackUri=Uri.tryParse(fallback);
  final valid=candidate!=null && candidate.scheme=='https' &&
      candidate.host.isNotEmpty && candidate.pathSegments.length>=6 &&
      candidate.pathSegments.last=='compartir' &&
      candidate.pathSegments.contains('eventos') &&
      candidate.pathSegments.contains('public');
  final target=valid?candidate:fallbackUri;
  if(target==null)return fallback;
  // La web puede servirse en el dominio sin www, mientras el backend
  // construye URLs con www. Mantener exactamente el host real de la
  // página evita enviar al bot a otro sitio con metadatos genéricos.
  String rootDomain(String h)=>h.startsWith('www.')?h.substring(4):h;
  if(websiteUri!=null && websiteUri.scheme=='https' &&
     rootDomain(websiteUri.host)==rootDomain(target.host)){
    return target.replace(scheme:websiteUri.scheme,host:websiteUri.host,
      port:websiteUri.port).removeFragment().toString();
  }
  return target.toString();
}

enum ShareNetwork { whatsapp, facebook, instagram, tiktok, x, threads, telegram, linkedin, pinterest, reddit, email }

String shareLabel(ShareNetwork n) => switch(n) {
  ShareNetwork.whatsapp=>'WhatsApp', ShareNetwork.facebook=>'Facebook',
  ShareNetwork.instagram=>'Instagram', ShareNetwork.tiktok=>'TikTok',
  ShareNetwork.x=>'X', ShareNetwork.threads=>'Threads',
  ShareNetwork.telegram=>'Telegram', ShareNetwork.linkedin=>'LinkedIn',
  ShareNetwork.pinterest=>'Pinterest', ShareNetwork.reddit=>'Reddit',
  ShareNetwork.email=>'Correo',
};

IconData shareIcon(ShareNetwork n) => switch(n) {
  ShareNetwork.whatsapp=>Icons.chat_outlined, ShareNetwork.facebook=>Icons.people_outline,
  ShareNetwork.instagram=>Icons.camera_alt_outlined, ShareNetwork.tiktok=>Icons.music_note_outlined,
  ShareNetwork.x=>Icons.alternate_email, ShareNetwork.threads=>Icons.forum_outlined,
  ShareNetwork.telegram=>Icons.send_outlined, ShareNetwork.linkedin=>Icons.work_outline,
  ShareNetwork.pinterest=>Icons.push_pin_outlined, ShareNetwork.reddit=>Icons.groups_outlined,
  ShareNetwork.email=>Icons.email_outlined,
};

/// Estas plataformas no ofrecen una URL web para crear publicaciones
/// arbitrarias con el enlace. No fingir que se publicó el contenido.
bool shareByCopy(ShareNetwork n)=>n==ShareNetwork.instagram||
    n==ShareNetwork.tiktok||n==ShareNetwork.threads;

/// En navegadores integrados, abrir _blank puede ser bloqueado por WebKit.
String? shareWebWindowName(ShareNetwork n,{required bool isWeb})=>
  isWeb&&!shareByCopy(n)?'_self':null;

Uri shareDestination(ShareNetwork n,String link,String title) {
  final message='Te invito a '+title;
  switch(n) {
    case ShareNetwork.whatsapp:return Uri.https('wa.me','/',{'text':message+'\n'+link});
    case ShareNetwork.facebook:return Uri.https('www.facebook.com','/sharer/sharer.php',{'u':link});
    case ShareNetwork.telegram:return Uri.https('t.me','/share/url',{'url':link,'text':message});
    case ShareNetwork.x:return Uri.https('twitter.com','/intent/tweet',{'url':link,'text':message});
    case ShareNetwork.linkedin:return Uri.https('www.linkedin.com','/sharing/share-offsite/',{'url':link});
    case ShareNetwork.pinterest:return Uri.https('www.pinterest.com','/pin/create/button/',{'url':link,'description':title});
    case ShareNetwork.reddit:return Uri.https('www.reddit.com','/submit',{'url':link,'title':title});
    case ShareNetwork.email:return Uri(scheme:'mailto',query:'subject='+Uri.encodeComponent(title)+'&body='+Uri.encodeComponent(message+'\n'+link));
    case ShareNetwork.instagram:return Uri.https('www.instagram.com','/');
    case ShareNetwork.tiktok:return Uri.https('www.tiktok.com','/');
    case ShareNetwork.threads:return Uri.https('www.threads.net','/');
  }
}

/// Contacto de ayuda exclusivo del evento, nunca un número global fijo.
Uri? helpWhatsappLink(String? raw,String eventName,String venue) {
  var number=raw?.trim()??'';
  if(number.isEmpty)return null;
  final uri=Uri.tryParse(number);
  if(uri!=null&&uri.hasScheme) {
    if(uri.scheme!='https'||!{'wa.me','api.whatsapp.com','www.api.whatsapp.com',
      'whatsapp.com','www.whatsapp.com'}.contains(uri.host.toLowerCase()))return null;
    number=uri.host.toLowerCase()=='wa.me'
      ?(uri.pathSegments.where((x)=>x.isNotEmpty).firstOrNull??'')
      :(uri.queryParameters['phone']??'');
  }
  number=number.replaceAll(RegExp(r'[\s()+-]'),'');
  if(RegExp(r'^3[0-9]{9}$').hasMatch(number))number='57'+number;
  if(!RegExp(r'^[0-9]{8,15}$').hasMatch(number))return null;
  final question='Hola, tengo una duda sobre '+eventName+
      (venue.isEmpty?'':' en '+venue)+'. ¿Podrían ayudarme?';
  return Uri.https('wa.me','/'+number,{'text':question});
}

/// Usa primero el WhatsApp del evento y después el móvil de su sucursal.
/// Nunca utiliza un contacto fijo de BarLytics ni de otra sede.
Uri? eventWhatsappHelpLink(Map<String,dynamic> event){
  final title=event['titulo']?.toString()??'Evento';
  final venue=event['sucursal']?.toString()??'';
  final configured=helpWhatsappLink(event['whatsapp']?.toString(),title,venue);
  if(configured!=null)return configured;
  final digits=(event['telefono']?.toString().trim()??'')
    .replaceAll(RegExp(r'[\s()+-]'),'');
  if(!RegExp(r'^(?:57)?3[0-9]{9}$').hasMatch(digits))return null;
  return helpWhatsappLink(digits,title,venue);
}

class EventShareSheet extends StatefulWidget {
  const EventShareSheet({super.key,required this.event,required this.link});
  final Map<String,dynamic> event;
  final String link;
  @override State<EventShareSheet> createState()=>_EventShareSheetState();
}

class _EventShareSheetState extends State<EventShareSheet> {
  String? _notice;
  final _noticeKey=GlobalKey();
  EventPagePalette get colors=>EventPagePalette.fromHex(
    widget.event['colorPrimario']?.toString(),widget.event['colorFondo']?.toString(),
    widget.event['colorTexto']?.toString(),widget.event['colorTarjeta']?.toString(),
    widget.event['colorBorde']?.toString(),widget.event['colorCarta']?.toString());
  Color readable(Color text,Color surface)=>
    EventPagePalette.readable(text,surface);
  void notify(BuildContext context,String value) {
    // SnackBar del Scaffold queda detrás del barrier del BottomSheet.
    // Dar feedback dentro del panel, para que sea visible en iOS/Facebook.
    if(!mounted)return;
    setState(()=>_notice=value);
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(!mounted)return;
      final target=_noticeKey.currentContext;
      if(target!=null)Scrollable.ensureVisible(target,
        duration:const Duration(milliseconds:180),
        curve:Curves.easeOut,alignment:.45);
    });
  }
  Future<bool> copy(BuildContext context)async{
    try{await Clipboard.setData(ClipboardData(text:widget.link));
      notify(context,'Enlace copiado');return true;
    }catch(_){notify(context,'No fue posible copiar');return false;}
  }
  Future<void> open(BuildContext context,Uri target,String label,
    {ShareNetwork? network})async {
    try{
      // Iniciar la navegación directamente desde el toque para conservar
      // el gesto de usuario que requieren Facebook y Safari iOS.
      final launched=await launchUrl(target,
        mode:kIsWeb?LaunchMode.platformDefault:LaunchMode.externalApplication,
        webOnlyWindowName:network==null
          ?(kIsWeb?'_self':null)
          :shareWebWindowName(network,isWeb:kIsWeb));
      if(!launched)notify(context,'No se pudo abrir $label. Usa Copiar enlace.');
    }catch(_){notify(context,'No se pudo abrir $label. Usa Copiar enlace.');}
  }
  Future<void> share(BuildContext context,ShareNetwork network)async {
    if(shareByCopy(network)){
      if(!await copy(context))return;
      if(context.mounted)notify(context,
        'Enlace copiado. Abre ${shareLabel(network)} y pégalo en tu publicación.');
      return;
    }
    // Solo las redes con un endpoint real de compartir abren otra página.
    await open(context,shareDestination(network,widget.link,
      widget.event['titulo']?.toString()??'Evento'),shareLabel(network),
      network:network);
  }
  @override Widget build(BuildContext context){
    final p=colors;
    final fg=readable(p.text,p.surface);
    final itemFg=readable(p.text,p.surfaceSoft);
    final border=EventPagePalette.contrast(p.border,p.surfaceSoft)<1.4
      ?itemFg.withOpacity(.3):p.border;
    final title=widget.event['titulo']?.toString()??'Evento';
    final venue=widget.event['sucursal']?.toString()??'';
    final help=eventWhatsappHelpLink(widget.event);
    return Container(
      constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(context).height*.86),
      decoration:BoxDecoration(color:p.surface,
        borderRadius:const BorderRadius.vertical(top:Radius.circular(24)),
        border:Border.all(color:p.border)),
      child:SingleChildScrollView(
        padding:EdgeInsets.fromLTRB(22,13,22,MediaQuery.paddingOf(context).bottom+22),
        child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Center(child:Container(width:40,height:4,decoration:BoxDecoration(
            color:Color.lerp(p.surface,p.accentOnSurface,.38)!,
            borderRadius:BorderRadius.circular(4)))),
          const SizedBox(height:22),
          Text('Compartir este evento',style:TextStyle(color:fg,
            fontSize:23,fontWeight:FontWeight.w900)),
          const SizedBox(height:6),
          Text(title+(venue.isEmpty?'':' · '+venue),
            maxLines:2,overflow:TextOverflow.ellipsis,
            style:TextStyle(color:fg.withOpacity(.8))),
          const SizedBox(height:16),
          Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(
            color:p.surfaceSoft,borderRadius:BorderRadius.circular(12),
            border:Border.all(color:border)),
            child:SelectableText(widget.link,style:TextStyle(color:itemFg,fontSize:12))),
          const SizedBox(height:12),
          FilledButton.icon(onPressed:()=>copy(context),
            icon:const Icon(Icons.copy_outlined),label:const Text('Copiar enlace'),
            style:FilledButton.styleFrom(backgroundColor:p.accent,
              foregroundColor:p.onAccent,padding:const EdgeInsets.all(15))),
          if(_notice!=null)...[
            const SizedBox(height:12),
            Container(
              key:const Key('event-social-share-notice'),
              padding:const EdgeInsets.symmetric(horizontal:12,vertical:11),
              decoration:BoxDecoration(
                color:p.surfaceSoft,
                border:Border.all(color:p.border),
                borderRadius:BorderRadius.circular(11)),
              child:Row(key:_noticeKey,children:[
                Icon(Icons.info_outline,color:p.accentOnSoft,size:18),
                const SizedBox(width:9),
                Expanded(child:Text(_notice!,
                  style:TextStyle(color:itemFg,fontSize:13))),
              ]),
            ),
          ],
          const SizedBox(height:22),
          Text('Compartir en redes sociales',style:TextStyle(
            color:fg,fontWeight:FontWeight.w900,fontSize:16)),
          const SizedBox(height:11),
          LayoutBuilder(builder:(context,box){
            final count=box.maxWidth>=500?4:box.maxWidth>=330?3:2;
            final width=(box.maxWidth-9*(count-1))/count;
            return Wrap(spacing:9,runSpacing:9,children:[
              for(final n in ShareNetwork.values)
                SizedBox(width:width,child:Material(
                  color:p.surfaceSoft,borderRadius:BorderRadius.circular(12),
                  child:InkWell(onTap:()=>share(context,n),
                    borderRadius:BorderRadius.circular(12),
                    child:Container(padding:const EdgeInsets.symmetric(
                      vertical:14,horizontal:4),
                      decoration:BoxDecoration(border:Border.all(color:border),
                        borderRadius:BorderRadius.circular(12)),
                      child:Column(children:[
                        Icon(shareIcon(n),color:itemFg,size:22),
                        const SizedBox(height:7),
                        Text(shareByCopy(n)?'${shareLabel(n)} · Copiar':
                          shareLabel(n),maxLines:2,textAlign:TextAlign.center,
                          overflow:TextOverflow.ellipsis,
                          style:TextStyle(color:itemFg,fontSize:11,
                            fontWeight:FontWeight.w800)),
                      ]),
                    ),
                  ),
                )),
            ]);
          }),
          const SizedBox(height:12),
          Text('Instagram, TikTok y Threads no permiten publicar enlaces directamente desde la web. Su botón copia el enlace para pegarlo en la aplicación.',
            style:TextStyle(color:fg.withOpacity(.75),fontSize:12)),
          if(help!=null)...[
            const SizedBox(height:18),
            Divider(color:p.border),
            OutlinedButton.icon(
              onPressed:()=>open(context,help,'WhatsApp'),
              icon:const Icon(Icons.support_agent_outlined),
              label:const Text('¿Dudas? Escríbenos por WhatsApp'),
              style:OutlinedButton.styleFrom(foregroundColor:fg,
                side:BorderSide(color:p.border),
                padding:const EdgeInsets.symmetric(vertical:13))),
          ],
        ]),
      ),
    );
  }
}

Future<void> showEventShareSheet(
    BuildContext context,Map<String,dynamic> event,String link)=>
  showModalBottomSheet<void>(context:context,isScrollControlled:true,
    useSafeArea:true,showDragHandle:false,
    backgroundColor:Colors.transparent,
    constraints:const BoxConstraints(maxWidth:660),
    builder:(context){
      final p=EventPagePalette.fromHex(
        event['colorPrimario']?.toString(),event['colorFondo']?.toString(),
        event['colorTexto']?.toString(),event['colorTarjeta']?.toString(),
        event['colorBorde']?.toString(),event['colorCarta']?.toString());
      return EventPaletteScope(
        palette:p,
        child:Theme(
          data:(p.surface.computeLuminance()>.18
            ?ThemeData.light(useMaterial3:true)
            :ThemeData.dark(useMaterial3:true)).copyWith(
            colorScheme:p.surface.computeLuminance()>.18
              ?ColorScheme.light(primary:p.accent,onPrimary:p.onAccent,
                  surface:p.surface,onSurface:p.onSurface)
              :ColorScheme.dark(primary:p.accent,onPrimary:p.onAccent,
                  surface:p.surface,onSurface:p.onSurface),
            textTheme:Theme.of(context).textTheme.apply(
              bodyColor:p.onSurface,displayColor:p.onSurface),
          ),
          child:EventShareSheet(event:event,link:link),
        ),
      );
    });
