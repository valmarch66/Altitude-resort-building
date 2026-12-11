# Statut — reprise de session

**Étape 15 sur la branche etape15 (partie de main 697538f), 11 déc. 2026. Démo publiée (artifact version 19).**

Étape 15 (docs/STEP15_BRIEF.md) : trains (gare de vallée 3 niveaux, trains à horaires, navette/télécabine, lignes entre stations), accès aux remontées éloignées (route + parking par remontée, skibus, marche adoucie au-delà de 150 m), aéroport de groupe (3 niveaux, vols, transferts, avions), rendu iPhone (relief ombré dans le shader de neige, pistes teintées, caméra 3/4 en portrait, village détaillé jusqu'à 1 000 m), textes d'aide d'une ligne avec ⓘ. 281 tests. Clés optionnelles : resort.transport, rail_links, airport.
Banc : BENCH_SAVE est ignoré (main.gd écrase save_path) et l'écran titre compte ~100-130 appels ; corriger perf_bench.gd (copier la fixture, ALTITUDE_TITLE=off). Mesure de ce conteneur : 228 (titre) / 108 (sans titre).
Restes : outil de tracé libre des routes, forêts en masses, TS 3 à 0 % malgré route+skibus (non examiné), routes à travers les arbres, validation sur vrai iPhone.

**Étape 14 (nuit du 10 au 11 déc.) sur la branche etape14 (partie d'etape13). Démo publiée (artifact version 18). main = 0060783 (étape 12).**

Étape 14 (docs/STEP14_BRIEF.md) : enseignes de salons de thé et restaurants sur plusieurs stations (sim/business, ui/chains_panel.gd, clé optionnelle `chains` dans user://group.json), Annuler après modification de piste et pose de canons, « Billetterie prête » après l'accueil du tutoriel ; rendu : congères, neige sous forêt, ombres de nuages, brume de vallée, fumée des cheminées (bug des points de cheminée corrigé), lumière dorée du soir. 272 tests. Banc economy : 94 appels de dessin.
Restes : gares/pylônes plus fins, corniches et falaises, placement manuel des établissements d'enseigne, équilibrage des enseignes.

**Étape 13 (esprit carte postale, jeu complet) sur la branche etape13, 10 déc. 2026. Démo publiée (artifact version 17). main = 0060783 (étape 12) ; etape13 sera fusionné dans main après l'accord de Valentin.**

Étape 13 (docs/STEP13_BRIEF.md) : lot T affiche (ciel doré / bleu nuit, neige crème, sapins stylisés, cartes postales SVG), lot U gameplay (dameuse pilotable, hélico secours/héliski, compétitions, carte du monde, gains hors ligne, missions du jour), lot V finition (fantôme avec raison, Annuler 10 s remboursé, carte « En bref », astuces user://tips.cfg, Réinitialiser la carrière avec double confirmation, LOD village > 700 m). 266 tests. Banc economy : 235 → 92 appels de dessin (dont ~130 venaient de l'écran titre).
Restes : FR/EN, Annuler pour édition de piste et canons, règle « distance à la route », objectif « Billetterie prête » validé dès 08:00, bilan du soir non testé sur le web, gestes sur vrai iPhone.

**Étape 12 (refonte de nuit) sur la branche refonte-nuit, 8 déc. 2026 (~18 h 30 Madrid). Démo publiée (artifact version 16). main reste à 7cbd2c6 et sera fusionné après le retour de Valentin.**

Étape 12 (docs/STEP12_BRIEF.md) :
- pistes : éditeur avec largeur par tronçon, points déplaçables, annuler/rétablir, prolongation, pente par tronçon, faisabilité ; rendu avec dévers, bosses et neige plus dure sur rouges et noires ; pylônes selon le relief ; raccord piste → remontée ;
- ville : sim/city (population par profil, emplois, logements, loyers, besoins, 10 types de quartiers, paliers Hameau → Destination internationale, services municipaux, taxe locale), panneau ui/city_panel.gd ;
- architecture : 27 nouveaux types (onglet Ville), personnalisation (sim/village/building_style.gd), hôtels 1★ → palace avec équipements, extensions, réputation et clientèle aisée ;
- caméra : gestes ancrés sous les doigts (render/camera_rig.gd).
Tests : 258.
Perf, même machine, entre main 7cbd2c6 et refonte-nuit : 235 appels de dessin dans les deux cas, 262 k → 262 k primitives, temps d'image identiques (high ~226 ms, economy ~133 ms en rendu logiciel). Pas d'optimisation faite.
Reste :
- agents perf et QA non lancés (limite hebdomadaire) ;
- parcours de construction (fantôme rouge expliqué, Annuler) et allègement du HUD non faits ;
- gestes non testés sur un vrai iPhone ;
- équilibrage hôtels, ville et damage non joué ;
- skieurs sur une voie fixe de ±8,4 m (ignorent la largeur) ;
- quartiers non peignables ;
- trafic de la ville seulement dans les chiffres.

---
**Étape 11 fusionnée le 5 déc. 2026 (~23 h 45 Madrid). Démo v14 publiée (artifact version 15), en attente du retour de Valentin.**

Étape 11 (docs/STEP11_BRIEF.md, mécaniques inspirées d'un concurrent sans copier son style) : files d'attente et abandons, vent par type de remontée (Lent/Normal, fermeture), confort toilettes/restauration, « Nouvelle piste depuis le sommet » (sim/resort/lift_ops.gd, render/lifts/queue_view.gd, ui/lift_sheet.gd) ; « Monter » caméra embarquée (render/life/ride_view.gd), piétons (pedestrian_view.gd), halos de nuit (night_lights.gd), feux d'artifice (fireworks_view.gd) ; qualité de neige et damage du soir (sim/resort/piste_grooming.gd, bilan du soir), gains €/min sur la Carte du massif. Salle d'attente : cabines derrière les croisillons (ui/waiting_room/window_front.svg, importer keep), jauge de téléchargement réelle et diagnostic de chargement (pack_web.py). Tests : 222.
Reste : cadrage de la montée à affiner (télésiège bas), intérieur télécabine non vérifié, outil Pistes à 156–277 appels de dessin (budget 144 à revoir, mesure perf_bench economy = 237), confort sans effet sur la satisfaction, qualité de piste pas visible en 3D, équilibrage non joué.

---
**Étape 10 fusionnée le 5 déc. 2026 (~19 h Madrid). Démo v13 publiée, en attente du retour de Valentin.**

Étape 10 (docs/STEP10_BRIEF.md) : groupe de stations (sim/world/group.gd, écran « Carte du massif » ui/group_map.gd, bouton « Mes stations » ; carrière d'origine = « Val d'Altitude » dans user://save.json inchangé, autres sites user://site_<id>.json, groupe user://group.json) ; 3 nouveaux sites (sim/world/site_catalog.gd : haute_altitude 1 850–3 301 m avec glacier, alpage 1 100 m familial, grand_domaine deux vallées + col ; Heightfield.for_site, Domain.for_site, SnowCover.apply_site ; non-régression bit à bit de l'origine, tests/fixtures/heights_origin.json) ; barre de construction et HUD au thème crème/laiton ; lisières de forêt le long des pistes (ForestView.plant_edges) ; stries bleutées atténuées (snow_surface.gd). QA web v12 : aucun bloquant (rapport /mnt/project-files/altitude/etape10/rapport_qa_v12.md). Tests : 202. Perf station avancée ~249 k triangles / 107 appels.
Reste : prix d'ouverture des sites non équilibrés, clientèle des sites non branchée à la simulation, forêt d'alpage clairsemée, col du grand domaine peu lisible de loin, colonne « Recette » collée au bord (Hébergement), « Canons » sur 2 lignes, lisières denses entre pistes voisines, virements absents de l'accueil.

---
**Étape 9 fusionnée le 5 déc. 2026 (~16 h Madrid). Démo v12 publiée, en attente du retour de Valentin.**

Étape 9 (docs/STEP9_BRIEF.md) : écran d'attente salle de gare (tools/gen_waiting_room.py → ui/waiting_room/, web/altitude_shell.html), thème UI ui/theme/altitude_theme.gd (Caladea OFL), textes sobres ; village premium (shader bois/pierre, town_decor.gd, chapelle), Front de neige élargi (domain.gd), relief rocheux, 5 000 sapins ; météo visible (Atmosphere.set_weather), dameuses de nuit, base motoneige, moniteurs, hélico. Nuit complète vers 19 h 15. Tests : 192. Perf vue station ~352 k triangles / 144 appels.
Reste : barre de construction pas encore au thème, lisières de forêt le long des pistes, stries sur le haut de la montagne, QA indépendante de la v12, étape 10 (autres stations).

---
**Étape 8 fusionnée le 5 déc. 2026 (~4 h Madrid). Démo v11 publiée, en attente du retour de Valentin.**

Étape 8 (docs/STEP8_BRIEF.md) : hôtellerie (sim/resort/hospitality.gd, pastilles d'occupation, panneaux Hébergement/Marketing, panier moyen) ; raccordement par aire de départ de 55 m + embranchements, tracé auto étalé sur plusieurs images ; améliorations de remontées (ui/lift_sheet.gd, Lift.look()) ; design réaliste ; écran d'accueil (ui/title_screen.gd), 3 scénarios (sim/progression/scenarios.gd), bac à sable, emplacements de sauvegarde séparés (scenes/game_session.gd ; carrière = user://save.json inchangé). Tests : 186.
Reste : tracé auto ~0,8 s au total par toucher (non mesuré sur iPhone), équilibrage scénarios/hôtellerie non joué, lumière d'accueil un peu grise, bugs mineurs du tutoriel (voir rapport QA).

---
**Étape 8, lot H (raccord, branche e8-raccord)** : plus de départs numérotés. Chaque gare amont a une aire de
départ (cercle doré, 55 m, `SkiArea.START_AREA`) ; une piste part de n'importe où dedans ou d'une piste
existante (embranchement, `Piste.branch_of`, pris en descente par les skieurs : `ResortSim._take_branch`).
Toucher + couleur = tracé auto jusqu'au pied de remontée le plus proche en aval ou jonction (`SkiArea.auto_piste`) ;
glisser = tracé à la main, arrivée raccordée automatiquement (`SkiArea.auto_finish`). Seul l'anti-tresse limite
(15 pistes depuis une même gare en test). Remontées : fiche (toucher une remontée sans outil, `ui/lift_sheet.gd`),
« Améliorer » vitesse (+25/+50 %) et capacité (télésiège 2 → 4 → 6 places débrayable), coût et entretien croissants,
effet sur débit et files (`Lift.capacity()`, `Lift.speed()`), rendu via `Lift.look()` lu par LiftView.
Limite : un toucher qui échoue peut coûter ~1-2 s de calcul quand la gare porte déjà 10+ pistes (borné à 4 tracés).

**Étapes 6 et 7 (début) fusionnées le 4 déc. 2026 au soir. Démo v10 publiée, en attente du retour de Valentin.**

Étape 6 (docs/STEP6_BRIEF.md) : tapis, télécabine, téléphérique ; 8 bâtiments, niveaux 4-5 ; neige par secteur, canons, damage, personnel, saison 15 déc.-15 avril ; QA avec vraie partie v7 (fixture save_v1_advanced.json) ; perf (forêt/relief en tuiles, étiquettes en couche 2D, bâtiments fusionnés) : ~309 k triangles / 156 appels en vue station (HUD ~55 appels).
Étape 7 (partielle) : audio généré (tools/gen_audio.py, ui/game_audio.gd), matin doré, décor de vallée (render/props/valley_decor.gd).
Reste : interface moins coûteuse (HUD), finitions UI, facettes grises en bas de l'outil Village, étape 8 (scénarios, autres stations).
Tests : 168 verts.

---
Historique étape 5 :

Brief : `docs/STEP5_BRIEF.md`. Tests : 153 verts (main).

Fait et fusionné :
- Carte 2 880 m (241 × 12 m), trois secteurs, `fall_line` / `suggest_zone` / `suggest_run` (sim/world/heightfield.gd).
- Sauvegarde format 2, migration v1 → v2 sans perte (ADR-005, fixtures `tests/fixtures/save_v1.json`, `save_v2.json`).
- Pistes : routeur anti-tresse (`sim/ski/piste_router.gd`), jonctions, un départ = une piste, mise en avant d'une chaîne,
  étiquettes sans chevauchement (`render/ski/ski_overlay.gd`), zones spéciales Snowpark et Stade (`SkiArea.special_zones()`).
- Domaine : 4 secteurs achetables (`sim/world/domain.gd`), altitudes affichées (1 450 à 2 858 m), paliers 6 à 10 (rangs).
  Outils QA qui construisent hors du Front de neige : `ALTITUDE_DOMAIN=open`.
- Ville : route d'accès, rond-point, rues (`sim/village/road_network.gd`), parkings à emplacements, voitures (TrafficSim, MultiMesh),
  4 quartiers avec conseil de placement ; panneau Village compact en portrait.
- Événements et météo (`sim/resort/events.gd`) proposés au bilan du soir ; bandeau du jour J.

Limites connues :
- Pas de QA indépendante complète de la v8 (tests + test de fumée web seulement).
- Fluidité réelle sur iPhone non mesurée (~300-380 k triangles en vue station).
- Équilibrage des prix des secteurs et paliers 6-10 non joué.
- Neige mauve à 8 h (lumière du matin), plaine vide entre village et bord de carte.

Prochaine action : retour de Valentin sur la v8, puis QA indépendante et passe premium.
