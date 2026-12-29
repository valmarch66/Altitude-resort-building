# Étape 2 — réalisme, prestige, nouveaux investissements (12 déc. 2026)

Demande de Valentin (12 déc., 11 h Paris) : « On augmente le réalisme surtout, et le prestige de l'app [...]
possibilité d'investir ses liquidités sur les marchés aussi, faut développer un max et faire des immeubles
de haut standing comme de bas standing, garages, activités style resto bar patinoire... »

Références d'ambiance envoyées (illustrations et modèles 3D de chalets sous droits : **inspiration seulement,
ne rien copier**) : planche dans /home/user/refs/valentin_refs_chalets.png. Ce qu'on en retient : chalets
variés et chaleureux (bois foncé, crépi ocre ou rouge, soubassement en pierre), toits épais chargés de neige
qui débordent, balcons en bois ouvragés, volets, encadrements de fenêtres, cheminées fumantes, fenêtres
éclairées orange, sapins enneigés, village serré et vivant.

## Règles communes (impératives)
- Projet Godot autonome dans `magnat/` (Altitude, à la racine, ne doit JAMAIS être modifié).
- Lire `CLAUDE.md` (racine) et `magnat/docs/STATUS.md`. GDScript typé partout (untyped = erreur), API Godot 4,
  renderer Compatibility. `sim/` pur (RefCounted, SimRng, pas de Node), `render/` ne modifie pas la sim.
- Identifiants en anglais, commentaires et textes en français, sans style « IA » (pas d'emoji, phrases simples).
- **Sauvegarde** : la partie du joueur ne doit jamais être perdue. Toute nouvelle donnée = clé optionnelle avec
  valeur par défaut dans `from_dict` (voir test `test_old_save_still_loads`, à étendre).
- Godot : `/home/user/tools/godot`. Depuis `magnat/` :
  - tests `godot --headless --path . --script res://tests/run_tests.gd` (tous verts)
  - parcours UI `xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/ui_flow.gd` (PARCOURS OK)
  - capture téléphone (échelle 2) `xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/capture.gd -- out/x.png --page=map --dist=200 --z=40`
    (affiche aussi appels de dessin et primitives). Regarder chaque capture avant de conclure.
- Budget perf (capture page=map, échelle 2) : ≤ 200 appels de dessin, ≤ 550 000 primitives.
- Économe en crédits : pas de sous-agents, lectures ciblées, pas d'export web (je m'en charge).
- Commits fréquents sur TA branche (message en français, avec les lignes d'attribution ci-dessous). Ne pousse pas.
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01RTGc1nnCVS5NUt7HAhLDaM
- Rapport final court : ce qui est fait, captures (chemins), tests, mesures perf, restes.

## Lot A « prestige » (rendu et habillage) — fichiers : render/*, ui/kit.gd (thème), scenes/main.gd (titre) seulement
1. Chalets et immeubles bien plus détaillés et variés, déclinés par standing (1-2 modeste, 3 confort,
   4-5 prestige) : soubassement pierre, bardage bois ou crépi coloré (ocre, rouge sang de bœuf, blanc cassé),
   balcons ouvragés, volets, encadrements, toits épais avec débord de neige et bord arrondi, cheminées,
   stalactites discrètes, fenêtres chaudes plus lumineuses. Garder un maillage fusionné par bâtiment
   (MeshKit) pour la perf ; les chalets de décor aussi.
2. Ambiance « village de prestige » : clôtures en bois, petits sapins décorés, guirlandes lumineuses sur la
   place et les façades du Front de neige, bancs, tas de bois, traces de pas/skis légères ; lumière dorée plus
   chaleureuse sans perdre le relief (attention : en Compatibility le soleil paraît 3-4× plus fort).
3. Interface plus prestigieuse sans la surcharger : typographie, en-têtes de fiches, filets laiton, petites
   illustrations vectorielles d'icônes de biens si utile. Lisible sur iPhone (390×844).
Ne touche pas sim/ ni ui/pages.gd (le lot B y travaille) ; si tu as besoin d'un nouveau type visuel de
bâtiment, prévois une fonction générique dans building_mesh.gd (par `b.kind`) que B appellera.

## Lot B « contenu » (simulation + pages) — fichiers : sim/*, ui/pages.gd, ui/hud.gd, tests/*, tools/ui_flow.gd,
et un NOUVEAU fichier render/extra_mesh.gd pour les nouveaux bâtiments (ne modifie pas building_mesh.gd ;
branche-le dans building_mesh.gd par une seule ligne `if b.kind in [...]: return ExtraMesh.build(...)` au début de build()).
1. **Placements financiers** (onglet Banque ou nouvel écran « Placements ») : livret (taux faible, sans risque),
   obligations (taux fixe, bloqué 12 mois), indice actions (volatil, tendance +6 %/an, krachs rares),
   et 2-3 actions fictives liées au tourisme (ex. « Compagnie des Remontées du Sorbier », sensible à
   l'enneigement et à l'attractivité). Cours simulés chaque jour (SimRng), graphique (ui/chart.gd), achat/vente,
   frais de courtage, plus-values imposées (flat tax 30 %). Les placements comptent dans le patrimoine net.
2. **Haut et bas standing** : nouveaux programmes neufs (logement social / résidence étudiante-saisonniers à
   bas coût avec aide de la mairie, résidence de très haut standing type palace-appartements avec piscine),
   et immeubles existants plus variés au marché (modeste à prestige).
3. **Garages et parkings** : lots « garage » / « place de parking » (petits tickets, loyers réguliers, très
   demandés au Front de neige) ; programme « parking souterrain ».
4. **Activités** à acheter ou créer sur un terrain ou un local commercial : restaurant d'altitude, bar après-ski,
   patinoire, boutique de location de skis, spa/bien-être, boulangerie. Chacune : coût, chiffre d'affaires
   selon saison, attractivité et standing, charges de personnel, note des clients, et effet sur l'attractivité
   de la station (donc sur les prix de l'immobilier autour). Gestion simple (ouvrir, fixer un niveau de gamme,
   améliorer, revendre le fonds).
5. Défis/objectifs associés, textes clairs, tests unitaires pour chaque système, étendre tools/ui_flow.gd.
Nouveaux bâtiments : place-les dans world_gen (nouveaux emplacements libres, hors routes/pistes) et donne-leur
une silhouette simple mais propre dans render/extra_mesh.gd (garages en bois, patinoire avec glace et
guirlandes, resto chalet avec terrasse).
