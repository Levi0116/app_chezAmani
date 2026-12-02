import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Imprime un document HTML (ticket, rapport).
///
/// - Ordinateur : iframe cachée. Avec Chrome lancé en `--kiosk-printing`, le
///   ticket part directement sur l'imprimante par défaut, sans fenêtre.
/// - Téléphone / tablette (Android, iPhone, iPad) : l'impression d'une
///   iframe y est peu fiable (c'est souvent tout l'écran qui sort). Le ticket
///   est donc posé dans la page elle-même, seul visible à l'impression, et
///   la fenêtre d'impression du système s'ouvre (imprimante Bluetooth, Wi-Fi
///   ou « Enregistrer en PDF »).
Future<bool> imprimerHtml(String html) async {
  try {
    return estAppareilMobile() ? await _imprimerDansLaPage(html) : await _imprimerIframe(html);
  } catch (_) {
    return false;
  }
}

Future<bool> _imprimerIframe(String html) async {
  final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement;
  iframe.style
    ..position = 'fixed'
    ..right = '0'
    ..bottom = '0'
    ..width = '0'
    ..height = '0'
    ..border = '0';
  final charge = Completer<void>();
  iframe.onload = ((web.Event _) {
    if (!charge.isCompleted) charge.complete();
  }).toJS;
  iframe.srcdoc = html.toJS;
  web.document.body!.append(iframe);
  await charge.future.timeout(const Duration(seconds: 5), onTimeout: () {});
  iframe.contentWindow?.focus();
  iframe.contentWindow?.print();
  Timer(const Duration(seconds: 60), () => iframe.remove());
  return true;
}

const _idZone = 'amani-impression';

/// Feuille de style du document, limitée à l'impression et à la zone du
/// ticket (le reste de l'application est masqué sur le papier).
String _styleAImprimer(String css) {
  final local = css
      .replaceAllMapped(RegExp(r'(^|[\s,{}])body(?=[\s,{.:])'), (m) => '${m[1]}#$_idZone')
      .replaceAllMapped(RegExp(r'(^|[\s,{}])\*(?=\s*\{)'), (m) => '${m[1]}#$_idZone *');
  return '''
#$_idZone { display: none; }
@media print {
  html, body { position: static !important; overflow: visible !important;
    height: auto !important; width: auto !important; margin: 0 !important; background: #fff !important; }
  body > *:not(#$_idZone) { display: none !important; }
  #$_idZone { display: block !important; }
  $local
}''';
}

Future<bool> _imprimerDansLaPage(String html) async {
  web.document.getElementById(_idZone)?.remove();
  final css = RegExp(r'<style>([\s\S]*?)</style>').allMatches(html).map((m) => m.group(1)!).join('\n');
  final corps = RegExp(r'<body[^>]*>([\s\S]*)</body>').firstMatch(html)?.group(1) ?? html;
  final zone = web.document.createElement('div') as web.HTMLDivElement
    ..id = _idZone
    ..innerHTML = '<style>${_styleAImprimer(css)}</style>$corps'.toJS;
  web.document.body!.append(zone);
  // Laisse le temps au logo de se charger avant d'ouvrir la fenêtre.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  void retirer() => zone.remove();
  web.window.addEventListener('afterprint', ((web.Event _) => retirer()).toJS);
  web.window.print();
  // Filet de sécurité si « afterprint » n'arrive pas (certains iPhone).
  Timer(const Duration(minutes: 2), retirer);
  return true;
}

String? lireReglageLocal(String cle) {
  try {
    return web.window.localStorage.getItem(cle);
  } catch (_) {
    return null;
  }
}

void ecrireReglageLocal(String cle, String valeur) {
  try {
    web.window.localStorage.setItem(cle, valeur);
  } catch (_) {}
}

bool estAppareilMobile() {
  try {
    final n = web.window.navigator;
    final ua = n.userAgent;
    if (RegExp('Android|iPhone|iPad|iPod|Mobile', caseSensitive: false).hasMatch(ua)) return true;
    // iPad récent : se présente comme un Mac, mais tactile.
    return ua.contains('Macintosh') && n.maxTouchPoints > 1;
  } catch (_) {
    return false;
  }
}
