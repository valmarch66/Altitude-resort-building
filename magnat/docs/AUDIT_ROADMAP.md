# Audit de Pierre & Poudreuse et feuille de route « SimCity alpin » (12 déc. 2026)

Le cahier des charges de Valentin (12 déc., 14 h) fait du jeu un SimCity alpin : on part d'un hameau, on construit
la ville, on développe son patrimoine, on place sa trésorerie, puis on s'étend à d'autres villages et vallées.

## 1. Architecture actuelle (V9, ~10 800 lignes GDScript)
- `sim/` : simulation pure, sans nœuds Godot.
  - `game.gd` (1 800 lignes) : marché, crédit, location, travaux, promotion, enchères, rivaux, événements, défis.
  - `markets.gd` : placements. `ventures.gd` : commerces.
  - `world_gen.gd` : station posée à la main (25 bâtiments, 5 terrains, 5 quartiers).
  - `catalog.gd` : quartiers, travaux, programmes.
  - `autoplay.gd` : joueur automatique pour l'équilibrage.
- `render/` : `station_view.gd` (relief, routes en constantes, forêt, voitures, skieurs), `building_mesh.gd`,
  `chalet.gd`, `extra_mesh.gd`, `mesh_kit.gd` (maillages fusionnés), `camera_rig.gd` (gestes).
- `ui/` : `hud.gd` (barre du haut, onglets, feuille coulissante, fenêtres), `pages.gd` (1 750 lignes, toutes les
  fiches), `markers.gd` (étiquettes sur la carte), `kit.gd` et `theme.gd` (style), `chart.gd`, `sound.gd`.
- Sauvegarde : fichier JSON + localStorage, clés optionnelles, jamais de partie perdue. 25 tests, `ui_flow.gd`,
  `scroll_check.gd`.

## 2. Ce qui marche
L'économie immobilière est profonde : achat négocié, crédit, location (saison, année, hôtel), travaux, revente avec
fiscalité, promotion, enchères, rivaux, copropriété. Il y a aussi les placements (livret, obligations, indice,
actions), les commerces, les défis, les gains hors ligne, la sauvegarde web fiable et le rendu « carte postale » correct
sur téléphone.

## 3. Bugs et limites constatés
1. **Corrigé** : la liste des biens ne défilait pas au doigt. Un glissé commencé sur une ligne ouvrait la fiche, et la
   liste se redessinait pendant le geste. La feuille s'agrandit maintenant en plein écran avec la poignée.
2. **Pas de construction libre** : la ville est figée. Les routes sont des constantes du rendu, les bâtiments sont
   posés à la main, et on ne peut ni tracer une rue, ni zoner, ni placer librement un bâtiment.
3. **Départ trop avancé** : la station est déjà complète au premier jour, on ne part pas de zéro.
4. **Pas de population** : la demande est un indice global par quartier. Il n'y a ni habitants, ni emplois, ni
   besoins.
5. **Une seule carte** : pas de carte régionale, ni de villages voisins ou de vallées.
6. **Achat en 4 écrans** (fiche, offre, contre-offre, acte) : trop long pour un achat simple.
7. **Interface encore générique** par endroits : listes de chiffres, peu d'illustrations, chargement sobre.
8. **Formes anguleuses** : sapins en cônes, voitures en boîtes, toits sans arrondi.
9. Des fichiers trop gros (`game.gd`, `pages.gd`) : les nouveaux systèmes iront dans des fichiers séparés.

## 4. Feuille de route retenue (ordre du cahier des charges, adapté à l'existant)
| Phase | Contenu | État |
|---|---|---|
| 1 | Bugs et ergonomie mobile : défilement, achat rapide, chargement premium, identité visuelle propre, formes plus douces | en cours (cycle A) |
| 2 | Nouveau mode « Hameau » : parcelles, routes tracées, zonage (résidentiel, commerce, tourisme, artisanat, nature), placement libre avec rotation, croissance de la ville | en cours (cycle A) |
| 3 | Foncier et promotion : assemblage de parcelles, réserves foncières, spéculation, programmes sur ses parcelles | ensuite |
| 4 | Économie urbaine agrégée : habitants par profil (familles, saisonniers, premium...), emplois, besoins, demande résidentielle et commerciale | ensuite |
| 5 | Patrimoine : refinancement, arbitrages, tableau de bord consolidé (cash, dette, valeur, revenus, prévisionnel) | ensuite |
| 6 | Finance : obligations d'entreprise, fonds, foncières cotées, actifs spéculatifs, cycles et inflation, comparaison à l'indice | ensuite |
| 7-8 | Carte régionale : villages et vallées à acquérir, liaisons, synergies, simulation agrégée hors écran | ensuite |
| 9 | Domaine skiable : remontées qui font émerger des quartiers (systèmes repris d'Altitude, sans le modifier) | ensuite |
| 10-11 | Direction artistique, animations, sons, optimisation, lancement | en continu |

## 5. Choix d'architecture
- Le mode actuel reste jouable sous le nom « Val Sorbier, station établie ». Le nouveau mode « Hameau » est une
  nouvelle carrière, avec une autre sauvegarde (`user://pp_hameau.json`, localStorage `pierre_poudreuse_hameau_v1`).
  Les deux parties ne s'écrasent jamais.
- La ville est simulée de façon agrégée (par parcelle et par quartier), sans simuler chaque habitant.
- Routes et parcelles passent dans la simulation (`sim/city.gd`). Le rendu les lit et ne fige plus rien.
