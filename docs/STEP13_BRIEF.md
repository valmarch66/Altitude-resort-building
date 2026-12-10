# Étape 13 — « Carte postale » et jeu complet (brief, 10 déc. 2026, 20 h 45 Madrid)

## La demande de Valentin (10 déc., 20 h 40)

« On s'inspire de toutes les photos, niveau design surtout, et beaucoup plus de fonctionnalités : un jeu vraiment complet et prêt à l'emploi. »

Il a envoyé deux sources :

- Des **cartes postales illustrées du Grand-Bornand et des Alpes.** On en retient l'esprit (direction artistique propre) : aplats nets, sapins chargés de neige stylisés en strates blanches, roches sombres découpées, télécabines rouges, ciel doré au couchant ou bleu nuit étoilé, papier crème, titres en capitales. **Ne copier aucune affiche précise**, ni nom, ni logo, ni signature d'illustrateur.
- Des **captures du concurrent**, pour les idées de gameplay seulement :
  - un village dense et vivant ;
  - une dameuse qu'on pilote ;
  - une carte du monde avec plusieurs stations et des gains par minute ;
  - un hélicoptère ;
  - des arches de slalom.

  **Jamais son style.**

## Règles permanentes

- La progression du joueur est conservée (ADR-005).
- Au maximum 3 agents à la fois, avec des briefs économes : le budget d'usage est serré.
- Travail sur la base **refonte-nuit** (main n'a pas encore reçu l'étape 12).
- Renderer Compatibility.
- Budget de la vue station : environ 235 appels de dessin, 265 k primitives (banc economy).

## Lot T, agent « affiche » : direction artistique carte postale

1. **Palette et lumière « affiche ».** Un ciel en dégradé (doré le matin et en fin d'après-midi, bleu nuit étoilé la nuit, bleu franc l'après-midi). Des ombres plus franches et plus froides (bleu-gris), une neige blanc crème, des aplats plus nets, moins de brume grise. Fichiers : `render/atmosphere.gd` et les matériaux.
2. **Sapins stylisés.** Strates de branches chargées de neige, silhouette élancée, 2 ou 3 variantes, dans le même budget (MultiMesh). Fichier : `render/forest_view.gd`.
3. **Montagne.** Barres rocheuses sombres découpées sur la neige, crêtes nettes. Fichiers : `terrain_view.gd`, `backdrop_view.gd`, `rock_field.gd`.
4. **Interface en esprit affiche.** L'accueil et la salle d'attente reçoivent une « carte postale » du jour : une illustration SVG générée qui change selon l'heure et la météo, titre en capitales. Le bilan du soir prend la forme d'une carte postale.
5. Captures avant/après et banc de performance.

## Lot U, agent « gameplay » : fonctionnalités d'un jeu complet

1. **Dameuse pilotable.** Le soir, depuis la fiche d'une piste ou le bilan, on prend le volant (joystick tactile). La caméra suit la dameuse. Damer soi-même améliore la qualité de la piste (système `piste_grooming` existant), avec un chrono et un score.
2. **Hélicoptère.** Secours (un événement « blessé sur la piste », à secourir en touchant l'hélico) et héliski (une activité payante qui part de l'héliport, avec un revenu).
3. **Compétitions.** Arches et portes de slalom sur le stade, une course de skieurs animée, un classement et des revenus d'événement (le système d'événements existe déjà).
4. **Carte du monde.** Le groupe peut ouvrir des stations dans d'autres massifs : Alpes du Nord, Pyrénées, Rocheuses, Japon, Scandinavie. Les noms sont génériques, sans marque. Chaque station a ses gains par minute et son prix d'ouverture. On s'appuie sur `sim/world/group.gd`, `site_catalog.gd` et `ui/group_map.gd`.
5. **Gains hors ligne plafonnés** (prévus dès la conception). Au retour : « Pendant ton absence : +X » (8 h maximum).
6. **Objectifs.** Missions quotidiennes et succès, qui donnent des récompenses.

## Lot V, agent « finition » : expérience et qualité

1. **Construction.** Un fantôme rouge avec la raison écrite sur la carte (« Trop raide », « Hors zone », « Trop loin de la route »). Un bouton « Annuler » pendant 10 s après une construction, avec remboursement complet.
2. **Allègement du HUD.** Une hiérarchie claire, les statistiques avancées derrière un toucher, rien qui se chevauche en 390×844.
3. **Tutoriel et aide** mis à jour pour les nouveautés : éditeur de pistes, Ville, hôtels, Personnaliser.
4. **Réglages.** Son, qualité graphique, langue FR/EN si c'est peu coûteux, et « Réinitialiser la carrière » avec une double confirmation.
5. **Perf rapides.** LOD des bâtiments et des skieurs lointains. Mesure avant/après.
6. **QA web mobile** sur un parcours complet : premier lancement, tutoriel, construction, journée, bilan, reprise de la sauvegarde. Corriger les bugs trouvés.

## Partage des fichiers

| Agent | Fichiers |
|---|---|
| affiche | `render/atmosphere.gd`, `render/forest_view.gd`, `terrain_view.gd`, `backdrop_view.gd`, `render/materials/*`, `render/props/rock_field.gd`, `tools/gen_waiting_room.py`, `ui/waiting_room/*`, `ui/title_screen.gd`, la mise en forme de `ui/day_report.gd` |
| gameplay | `sim/` (nouveaux fichiers et `group.gd`, `site_catalog.gd`), `render/life/*`, `ui/group_map.gd`, de nouveaux fichiers `ui/` |
| finition | `scenes/build_controller.gd` (placement), `ui/hud.gd`, `ui/build/*`, tutoriel et progression, `ui/quality_settings.gd` et réglages, LOD de `render/buildings/*` et `render/skiers/*` |

`scenes/main.gd` est partagé : chaque agent n'y fait que des ajouts courts et localisés.
