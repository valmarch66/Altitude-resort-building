# Étape 12 — « Refonte de nuit » (brief, 6 déc. 2026, 2 h Madrid)

Demande de Valentin (6 déc., 1 h 58) : une amélioration massive et qualitative, en autonomie, pendant la nuit.
Branche dédiée : **refonte-nuit** (main reste intact). Priorités dans l'ordre :
1. réalisme et tracé des pistes ;
2. intuitivité de la construction ;
3. catalogue architectural ;
4. ville vivante ;
5. hôtellerie et personnalisation ;
6. gestes tactiles et caméra ;
7. performance ;
8. finition visuelle.

**Règles :**
- Des fonctionnalités réelles, branchées aux systèmes et testées. Pas de maquettes.
- Ne pas casser ce qui marche. La progression du joueur est conservée (ADR-005) : nouvelles données optionnelles, avec une valeur par défaut, et les fixtures tests/fixtures/save_*.json se chargent toujours.
- Identité docs/ART_BIBLE.md : réaliste, alpin premium. Ne jamais copier le style d'un concurrent.
- Mobile d'abord : renderer Compatibility, budget de la vue station (référence du banc ci-dessous).
- Banc « avant », sur main 7cbd2c6, avec `BENCH_SAVE=res://tests/fixtures/save_v1_advanced.json` et tools/perf_bench.gd en rendu logiciel :
  - high : 235 appels de dessin, 262 k primitives, 161 ms par image ;
  - economy : 237 appels de dessin, 277 k primitives, 94 ms par image.
- Captures « avant » : scratchpad/avant/.

## Vague 1 (3 agents en parallèle ; périmètres de fichiers séparés)

### Agent 1 « pistes » — Simulation du ski et tracé
**Fichiers :** `sim/ski/*`, `render/pistes/*`, `render/lifts/*`, la partie pistes et remontées de `scenes/build_controller.gd`, et l'interface de l'outil Pistes et Remontées.

- **Éditeur de piste :**
  - tracé au doigt avec aperçu 3D immédiat qui épouse le relief ;
  - points de passage déplaçables ;
  - largeur par tronçon (élargir ou rétrécir) ;
  - prolonger une piste existante ;
  - annuler et rétablir ;
  - couleur de faisabilité en direct (vert = réalisable, rouge = trop raide ou croisement) ;
  - pente affichée en % par tronçon ;
  - raccord automatique aux gares et aux pistes, sans croisement incohérent.
- **Difficulté :** elle est calculée à partir de la pente réelle (moyenne et maximum, sur le modèle des normes françaises). Le joueur choisit une couleur cible ; on lui montre si le terrain la respecte, et on lui propose la couleur réelle.
- **Rendu des pistes :**
  - largeur variable, dévers dans les virages ;
  - bosses sur les noires ;
  - stries de damage, traces de ski ;
  - bords plus naturels en forêt, passages étroits ;
  - une noire doit se distinguer visuellement d'une verte.
- **Remontées :**
  - pylônes placés selon le relief (garde au sol constante) ;
  - gares orientées dans la pente ;
  - dénivelé et débit affichés pendant le tracé ;
  - raccord aux pistes.

### Agent 2 « ville » — Simulation urbaine
**Fichiers :** un nouveau `sim/city/*`, `sim/village/village.gd`, `village_zones.gd`, `traffic_sim.gd`, `road_network.gd`, `render/life/pedestrian_view.gd`, et un nouveau `ui/city_panel.gd`.

- **Population :**
  - résidents permanents, saisonniers, touristes (familles, couples, clientèle aisée), commerçants ;
  - employés d'hôtels, moniteurs, techniciens, services municipaux, secours.
- **Mécanique :** emplois créés par les bâtiments, logements, coût du logement, besoins (services, santé, transport). La satisfaction et l'attractivité en découlent.
- **Croissance :** la ville grandit progressivement, du village jusqu'à la destination internationale, avec des paliers.
- **Quartiers :**
  - centre historique, village traditionnel, résidentiel, touristique ;
  - hôtelier premium, commercial, front de neige, après-ski ;
  - logistique, périphérie.
  - Chaque quartier a des effets (prix du foncier, ambiance, bruit) et une coloration en mode construction.
- **Services municipaux** (mairie, secours, gendarmerie, déneigement, navettes) : ils ont des effets réels.
- **Panneau « Ville »** sobre : population par profil, emplois, logements, besoins non couverts, avec des indications sur la carte.
- **Liens avec les autres systèmes :** tout se connecte à hospitality (lits), economy, satisfaction et trafic. Les attributs des bâtiments (emplois, logements, services) sont lus depuis une table de `sim/city` indexée par type, avec une valeur par défaut, sans éditer `building_catalog.gd` (c'est le fichier de l'agent 3).

### Agent 3 « architecture » — Catalogue, bâtiments, hôtellerie
**Fichiers :** `sim/village/building_catalog.gd`, `building.gd`, `sim/resort/hospitality.gd`, `render/buildings/*`, `ui/building_picker.gd`, `ui/building_sheet.gd`, `ui/hotel_panel.gd`.

- **Catalogue riche :**
  - chalets individuels, chalets de luxe, résidences secondaires, immeubles ;
  - résidences de tourisme, hôtels, restaurants, bars, boutiques, écoles de ski ;
  - centre sportif, spa, piscine, patinoire ;
  - gare routière, parkings, services municipaux, logistique.
  - Chaque catégorie a plusieurs variantes.
- **Personnalisation simple** (fiche du bâtiment) :
  - style (traditionnel, savoyard, contemporain alpin) ;
  - matériaux et couleurs des façades et des volets ;
  - toiture, étages (si pertinent), balcons, terrasses ;
  - standing.
  - Les choix sont sauvegardés et ont un effet visible et économique.
- **Hôtellerie :**
  - standing de 1 à 5 étoiles, puis palace ;
  - agrandissements (chambres) ;
  - services (restaurant, spa, piscine, ski aux pieds, voiturier) ;
  - personnel, coûts d'exploitation, tarif par nuit.
  - Le standing agit sur la clientèle, la réputation et les revenus. Un 5 étoiles est un investissement stratégique.
- **Visuel :** bâtiments plus détaillés (balcons, terrasses, cheminées, enseignes, fenêtres éclairées, toits enneigés), variantes pour éviter la répétition, hôtels reconnaissables. Respecter les budgets (maillages fusionnés, instancing).

## Vague 2 (après la fusion de la vague 1)
- **Agent 4 « ux » :**
  - caméra et gestes : pinch-to-zoom précis centré sur les doigts, rotation à deux doigts, inertie douce, pas de conflits ;
  - audit du parcours de construction : catalogue, aperçu, placement, rotation, déplacement, annulation, erreurs expliquées sur la carte ;
  - désencombrer le HUD.
- **Agent 5 « perf » :**
  - banc avant/après ;
  - LOD des bâtiments et des arbres, culling, ombres, skieurs lointains simplifiés ;
  - qualité adaptative ;
  - finition de la lumière.
- **Agent 6 « qa » :**
  - intégration ;
  - tests de régression, migration des sauvegardes, parcours web mobile complet ;
  - rapport des bugs, puis corrections.

## Sortie
Démo au même lien, puis un rapport pour Valentin :
- ce qui a changé ;
- captures avant/après ;
- tests ;
- performance mesurée ;
- problèmes restants ;
- priorités suivantes.
