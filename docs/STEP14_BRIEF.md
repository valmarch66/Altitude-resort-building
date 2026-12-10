# Étape 14 — Chaînes d'après-ski et réalisme (nuit du 10 au 11 déc.)

Branche d'intégration : `etape14` (partie d'etape13). main n'est pas touché.
Demande de Valentin : « les projets compliqués, qui prennent du temps », plus de réalisme et de design,
« chaîne de salons de thé après ski, pareil pour resto, sur différentes stations ». Crédits limités : 2 agents.

Règles communes : lire CLAUDE.md, docs/ART_BIBLE.md, docs/decisions/ADR-005 (sauvegardes). Jamais de perte de
progression : nouvelles clés optionnelles avec valeurs par défaut, test de chargement d'une ancienne sauvegarde
(tests/fixtures/save_v1_advanced.json). GDScript typé, sim/ pur. Aucun nom, logo ou enseigne réels
(pas de vraie marque de salon de thé ou de restaurant). Commits en français, se terminant par les deux lignes
d'attribution du brief d'étape 13. Tests verts avant rapport. Rapport court : fait / vérifié / non fait.

## Lot W « chaînes » (agent chaines) — gameplay
1. **Enseignes** : le joueur crée jusqu'à 3 enseignes (2 familles : salon de thé après-ski, restaurant), avec nom
   choisi dans une liste générée (ex. « Le Flocon d'Or »), couleur et standing (bistrot → gastronomique).
2. **Établissements** : ouvrir un établissement d'une enseigne dans n'importe quelle station du groupe
   (Val d'Altitude + sites + carte du monde si pertinent). Coût d'ouverture, loyer, personnel, recette selon les
   visiteurs de la station, l'heure (pic 15 h 30-18 h pour le thé, 12 h et 19 h 30 pour le resto), la météo et la
   réputation de l'enseigne.
3. **Réputation et notoriété** : la réputation d'enseigne monte avec la qualité et le nombre d'établissements ;
   une enseigne connue attire plus dans chaque nouvelle station. Améliorations d'enseigne (carte, décor, terrasse,
   pâtisserie maison, chef étoilé) achetables une fois, appliquées à tous les établissements.
4. **Interface** : panneau « Enseignes » (depuis le hub Activités ou la carte du groupe) : liste, revenus/jour par
   station, ouvrir/fermer, améliorer. Bilan du soir : ligne « Enseignes ». Missions du jour liées.
5. **Dans la station** : un établissement d'enseigne est un bâtiment posable (réutiliser les modèles existants de
   café/restaurant, teinte et enseigne peinte à la couleur de l'enseigne).
6. Sauvegarde au niveau du groupe (user://group.json, clé optionnelle `chains`).
7. **Restes de l'étape 13** : Annuler 10 s aussi après modification d'une piste existante et après pose de canons ;
   l'objectif « Billetterie prête » ne doit plus s'afficher dès 08:00 d'une nouvelle carrière (le rendre cohérent,
   par ex. récompense après l'étape d'accueil du tutoriel) sans casser les carrières existantes.
Fichiers : sim/business/*, ui/chains_panel.gd, tests/test_chains.gd, retouches minimales de main.gd, group.gd,
day_report.gd, gameplay_hub.gd, build_controller (Annuler), objective_catalog/tutorial.

## Lot X « réalisme » (agent realisme) — rendu
Pousser le réalisme dans l'esprit carte postale (aplats lisibles, pas de photoréalisme) :
1. Relief : détails de neige (congères, corniches, traces de damage sur les pistes, bords de piste balisés
   avec piquets), rochers et falaises plus crédibles, lisière de forêt naturelle (densité qui décroît avec l'altitude).
2. Village : variété de toitures (neige accumulée sur les toits), cheminées fumantes, balcons bois, lumières chaudes
   aux fenêtres le soir, chemins piétons damés, décor (bancs, lampadaires, fontaines gelées, sapins décorés).
3. Ciel et lumière : nuages en couches façon illustration, brume de vallée le matin, heure dorée plus marquée.
4. Remontées : gares plus détaillées, pylônes et câbles plus fins, cabines rouges carte postale.
5. Performance : rester ≤ +15 % d'appels de dessin au banc economy (92 aujourd'hui) ; mesurer avant/après avec
   tools/perf_bench.gd ; LOD si besoin. Captures avant/après dans le scratchpad.
Fichiers : render/** (sauf render/life/groomer_drive_view, helicopter_view, race_view), shaders, tools/capture_*.
Ne pas toucher sim/ ni ui/ (sauf si un réglage de qualité est requis : quality_settings.gd).
