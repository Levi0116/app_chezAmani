import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/format.dart';
import '../../models/modeles.dart';
import '../../services/serveur_appareils.dart';
import '../../state/providers.dart';
import '../../theme/animated_widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/identite.dart';
import '../../widgets/commun.dart';
import '../../widgets/panneaux.dart';

/// Appareils liés au restaurant (section 3.4) : liaison par QR code,
/// retrait à distance d'un appareil perdu ou volé.
class PageAppareils extends ConsumerWidget {
  const PageAppareils({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.pal;
    final async = ref.watch(appareilsProvider);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        EnTetePage(
          titre: 'Appareils',
          description: 'Tablettes, ordinateur de caisse et téléphones liés au restaurant. Un appareil perdu se retire en un clic.',
          action: GradientActionButton(label: 'Lier un appareil', icone: Icons.qr_code_2_rounded, onPressed: () => _lier(context, ref)),
        ),
        async.when(
          loading: () => const Chargement(),
          error: (e, _) => Chargement(erreur: e),
          data: (liste) {
            final actifs = liste.where((a) => a.actif).toList();
            final retires = liste.where((a) => !a.actif).toList()
              ..sort((a, b) => (b.retireLe ?? DateTime(2000)).compareTo(a.retireLe ?? DateTime(2000)));
            Widget grille(List<Appareil> l) => Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final (i, a) in l.indexed)
                  SizedBox(
                    width: 340,
                    child: StaggeredEntrance(
                      index: i,
                      child: _CarteAppareil(appareil: a, onRetirer: () => _retirer(context, ref, a), onDetails: () => _details(context, a)),
                    ),
                  ),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TitreSection(icone: Icons.devices_rounded, titre: 'Appareils actifs (${actifs.length})'),
                const SizedBox(height: 10),
                if (actifs.isEmpty)
                  PanneauCaisse(child: Text('Aucun appareil lié pour l’instant.', style: AppTypo.etiquette(p.texteSecondaire, taille: 15)))
                else
                  grille(actifs),
                const SizedBox(height: 28),
                TitreSection(icone: Icons.history_rounded, titre: 'Historique des appareils retirés (${retires.length})'),
                const SizedBox(height: 4),
                Text(
                  'Touchez un appareil pour voir sa liaison et son retrait : dates, durée, qui l’a retiré, depuis quel appareil et pourquoi.',
                  style: AppTypo.etiquette(p.texteSecondaire, taille: 13, poids: FontWeight.w500),
                ),
                const SizedBox(height: 10),
                if (retires.isEmpty)
                  PanneauCaisse(child: Text('Aucun appareil retiré.', style: AppTypo.etiquette(p.texteSecondaire, taille: 15)))
                else
                  grille(retires),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _details(BuildContext context, Appareil a) => showDialog<void>(
    context: context,
    builder: (_) => _DialogueDetails(appareil: a),
  );

  Future<void> _lier(BuildContext context, WidgetRef ref) async {
    final nom = TextEditingController();
    var type = TypeAppareil.tablette;
    var admin = false;
    // Poste de l'appareil : seuls ces comptes pourront s'y connecter.
    var postes = <Role>{Role.serveuse};
    Set<Role> parDefaut(TypeAppareil t, bool adm) => adm
        ? {Role.admin}
        : switch (t) {
            TypeAppareil.tablette => {Role.serveuse},
            TypeAppareil.caisse => {Role.caissier},
            TypeAppareil.telephone => {Role.serveuse},
          };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Lier un appareil'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nom,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Nom (ex. Tablette terrasse)'),
                ),
                const SizedBox(height: 14),
                SegmentedButton<TypeAppareil>(
                  segments: const [
                    ButtonSegment(value: TypeAppareil.tablette, icon: Icon(Icons.tablet_android_rounded), label: Text('Tablette')),
                    ButtonSegment(value: TypeAppareil.caisse, icon: Icon(Icons.desktop_windows_rounded), label: Text('Caisse')),
                    ButtonSegment(value: TypeAppareil.telephone, icon: Icon(Icons.smartphone_rounded), label: Text('Téléphone')),
                  ],
                  selected: {type},
                  onSelectionChanged: (v) => setState(() {
                    type = v.first;
                    if (type != TypeAppareil.telephone) admin = false;
                    postes = parDefaut(type, admin);
                  }),
                ),
                if (type == TypeAppareil.telephone)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Téléphone du gérant'),
                    subtitle: const Text('Droits administrateur permanents et notifications'),
                    value: admin,
                    onChanged: (v) => setState(() {
                      admin = v;
                      postes = parDefaut(type, admin);
                    }),
                  ),
                const SizedBox(height: 12),
                Text('Poste de l’appareil', style: AppTypo.etiquette(context.pal.texte, taille: 14, poids: FontWeight.w700)),
                Text(
                  'Seuls les comptes de ces postes apparaîtront et pourront se connecter sur cet appareil.',
                  style: AppTypo.etiquette(context.pal.texteSecondaire, taille: 12, poids: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in Role.values)
                      FilterChip(
                        label: Text(r.libelle),
                        selected: postes.contains(r),
                        onSelected: (r == Role.admin && admin) ? null : (v) => setState(() => v ? postes.add(r) : postes.remove(r)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Créer le code')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (postes.isEmpty) {
      afficherMessage(context, 'Choisissez au moins un poste pour cet appareil', erreur: true);
      return;
    }
    final code = await essayer(
      context,
      () => ref.read(serveurAppareilsProvider).creerCode(nom: nom.text, type: type, admin: admin, postes: postes),
    );
    if (code == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _DialogueQr(code: code, nom: nom.text.trim()),
    );
  }

  Future<void> _retirer(BuildContext context, WidgetRef ref, Appareil a) async {
    final motif = await showDialog<String>(
      context: context,
      builder: (_) => _DialogueRetrait(nom: a.nom),
    );
    if (motif == null || !context.mounted) return;
    await essayer(
      context,
      () => ref.read(serveurAppareilsProvider).revoquer(a.uid, motif: motif),
      succes: 'Appareil retiré : il est dans l’historique',
    );
  }
}

/// Confirmation du retrait, avec un motif gardé dans l'historique.
class _DialogueRetrait extends StatefulWidget {
  final String nom;
  const _DialogueRetrait({required this.nom});
  @override
  State<_DialogueRetrait> createState() => _DialogueRetraitState();
}

class _DialogueRetraitState extends State<_DialogueRetrait> {
  static const _motifs = ['Perdu', 'Volé', 'Remplacé', 'En panne', 'Plus utilisé', 'Lié en double'];
  final _texte = TextEditingController();
  String? _choix;

  @override
  void dispose() {
    _texte.dispose();
    super.dispose();
  }

  String get _motif => [?_choix, if (_texte.text.trim().isNotEmpty) _texte.text.trim()].join(' — ');

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AlertDialog(
      title: Text('Retirer « ${widget.nom} » ?'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'L’appareil est déconnecté tout de suite et efface ses données. Il faudra le lier à nouveau pour le réutiliser. '
              'Il reste visible dans l’historique des appareils retirés.',
              style: AppTypo.etiquette(p.texteSecondaire, taille: 14, poids: FontWeight.w500),
            ),
            const SizedBox(height: 14),
            Text('Motif (facultatif)', style: AppTypo.etiquette(p.texte, taille: 14, poids: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in _motifs)
                  ChoiceChip(label: Text(m), selected: _choix == m, onSelected: (v) => setState(() => _choix = v ? m : null)),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _texte,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Précision (ex. oubliée au marché)', border: OutlineInputBorder()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: p.erreur),
          onPressed: () => Navigator.pop(context, _motif),
          icon: const Icon(Icons.link_off_rounded),
          label: const Text('Retirer l’appareil'),
        ),
      ],
    );
  }
}

/// Fiche d'un appareil : liaison et, s'il a été retiré, informations de retrait.
class _DialogueDetails extends StatelessWidget {
  final Appareil appareil;
  const _DialogueDetails({required this.appareil});

  static String duree(Duration d) {
    if (d.inDays >= 1) return '${d.inDays} jour${d.inDays > 1 ? 's' : ''}';
    if (d.inHours >= 1) return '${d.inHours} h ${d.inMinutes % 60} min';
    return '${d.inMinutes} min';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final a = appareil;
    Widget ligne(IconData icone, String titre, String valeur) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 18, color: p.texteSecondaire),
          const SizedBox(width: 10),
          SizedBox(
            width: 130,
            child: Text(titre, style: AppTypo.etiquette(p.texteSecondaire, taille: 13, poids: FontWeight.w600)),
          ),
          Expanded(
            child: Text(valeur, style: AppTypo.etiquette(p.texte, taille: 14, poids: FontWeight.w600)),
          ),
        ],
      ),
    );
    Widget section(String titre, Color couleur) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text(titre.toUpperCase(), style: AppTypo.etiquette(couleur, taille: 12, poids: FontWeight.w800).copyWith(letterSpacing: 1)),
    );
    return AlertDialog(
      title: Text(a.nom),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              section('Liaison', p.libre),
              ligne(Icons.devices_rounded, 'Type', '${a.type.libelle}${a.admin ? ' · administrateur' : ''}'),
              ligne(Icons.badge_rounded, 'Poste', a.postes == null ? 'Tous les postes' : a.postes!.map((r) => r.libelle).join(', ')),
              ligne(Icons.link_rounded, 'Lié le', a.lieLe == null ? '—' : dateHeure(a.lieLe!)),
              if (a.vuLe != null) ligne(Icons.visibility_rounded, 'Dernière activité', dateHeure(a.vuLe!)),
              ligne(Icons.fingerprint_rounded, 'Identifiant', a.uid.length > 8 ? '${a.uid.substring(0, 8)}…' : a.uid),
              if (!a.actif) ...[
                section('Retrait', p.erreur),
                ligne(Icons.link_off_rounded, 'Retiré le', a.retireLe == null ? '—' : dateHeure(a.retireLe!)),
                ligne(Icons.person_rounded, 'Retiré par', a.retirePar.isEmpty ? '—' : a.retirePar),
                if (a.retireDepuis.isNotEmpty) ligne(Icons.phonelink_rounded, 'Depuis l’appareil', a.retireDepuis),
                ligne(Icons.notes_rounded, 'Motif', a.motifRetrait.isEmpty ? 'Non précisé' : a.motifRetrait),
                if (a.dureeLiaison != null) ligne(Icons.timelapse_rounded, 'Durée d’utilisation', duree(a.dureeLiaison!)),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text('Appareil actif.', style: AppTypo.etiquette(p.libre, taille: 14, poids: FontWeight.w700)),
                ),
            ],
          ),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
    );
  }
}

class _CarteAppareil extends StatelessWidget {
  final Appareil appareil;
  final VoidCallback onRetirer;
  final VoidCallback onDetails;
  const _CarteAppareil({required this.appareil, required this.onRetirer, required this.onDetails});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final a = appareil;
    final icone = switch (a.type) {
      TypeAppareil.tablette => Icons.tablet_android_rounded,
      TypeAppareil.caisse => Icons.desktop_windows_rounded,
      TypeAppareil.telephone => Icons.smartphone_rounded,
    };
    final c = a.actif ? p.libre : p.texteDiscret;
    return AnimatedOpacity(
      opacity: a.actif ? 1 : 0.75,
      duration: duree(context, 300),
      child: InkWell(
        onTap: onDetails,
        borderRadius: BorderRadius.circular(identite.arrondi),
        child: PanneauCaisse(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: a.actif ? degradePrincipal(identite.secondaire) : null,
                  color: a.actif ? null : p.fond,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icone, color: a.actif ? Colors.white : p.texteDiscret),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.nom, style: AppTypo.etiquette(p.texte, taille: 16, poids: FontWeight.w700)),
                    Text(
                      '${a.type.libelle}${a.admin ? ' · administrateur' : ''}'
                      '${a.postes == null ? ' · tous les postes' : ' · poste : ${a.postes!.map((r) => r.libelle).join(', ')}'}',
                      style: AppTypo.etiquette(p.texteSecondaire, taille: 13, poids: FontWeight.w500),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(a.actif ? Icons.check_circle_rounded : Icons.block_rounded, size: 14, color: c),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            a.actif
                                ? 'Actif${a.lieLe == null ? '' : ' · lié le ${dateCourte(a.lieLe!)}'}'
                                : 'Retiré${a.retireLe == null ? '' : ' le ${dateCourte(a.retireLe!)}'}${a.retirePar.isEmpty ? '' : ' par ${a.retirePar}'}',
                            overflow: TextOverflow.ellipsis,
                            style: AppTypo.chiffres(AppTypo.etiquette(c, taille: 12, poids: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                    if (!a.actif && a.motifRetrait.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Motif : ${a.motifRetrait}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypo.etiquette(p.texteSecondaire, taille: 12, poids: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
              ),
              if (a.actif)
                IconButton(
                  tooltip: 'Retirer cet appareil',
                  onPressed: onRetirer,
                  icon: Icon(Icons.link_off_rounded, color: p.erreur),
                )
              else
                Icon(Icons.chevron_right_rounded, color: p.texteDiscret),
            ],
          ),
        ),
      ),
    );
  }
}

/// QR code + code à 6 caractères + compte à rebours de validité.
class _DialogueQr extends StatefulWidget {
  final CodeLiaison code;
  final String nom;
  const _DialogueQr({required this.code, required this.nom});
  @override
  State<_DialogueQr> createState() => _DialogueQrState();
}

class _DialogueQrState extends State<_DialogueQr> {
  late Timer _t;
  Duration _reste = Duration.zero;

  @override
  void initState() {
    super.initState();
    _maj();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => _maj());
  }

  void _maj() {
    final r = widget.code.expire.difference(DateTime.now());
    if (mounted) setState(() => _reste = r.isNegative ? Duration.zero : r);
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final expire = _reste == Duration.zero;
    final mm = _reste.inMinutes.toString().padLeft(2, '0');
    final ss = (_reste.inSeconds % 60).toString().padLeft(2, '0');
    return AlertDialog(
      title: Text('Lier « ${widget.nom} »'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sur l’appareil, ouvrez l’application puis scannez ce code (ou tapez les 6 caractères).',
              textAlign: TextAlign.center,
              style: AppTypo.etiquette(p.texteSecondaire, taille: 14, poids: FontWeight.w500),
            ),
            const SizedBox(height: 16),
            AnimatedOpacity(
              opacity: expire ? 0.15 : 1,
              duration: duree(context, 300),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(identite.arrondi),
                  border: Border.all(color: p.bordure),
                ),
                child: QrImageView(
                  data: widget.code.contenuQr,
                  size: 220,
                  eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: identite.secondaire),
                  dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: identite.secondaire),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SelectableText(widget.code.code, style: AppTypo.montant(p.texte, taille: 34).copyWith(letterSpacing: 10)),
            const SizedBox(height: 6),
            Text(
              expire ? 'Code expiré : créez-en un nouveau' : 'Valable encore $mm:$ss · usage unique',
              style: AppTypo.chiffres(AppTypo.etiquette(expire ? p.erreur : p.texteSecondaire, taille: 13)),
            ),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Terminé'))],
    );
  }
}
