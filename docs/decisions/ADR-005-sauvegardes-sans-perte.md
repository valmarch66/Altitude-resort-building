# ADR-005 — Sauvegardes : jamais de perte de progression

Date : 2026-12-04 · Statut : accepté (demande explicite de Valentin : « comme un jeu qui se met à jour,
le joueur ne doit pas perdre sa progression »)

## Contexte
La version 2 agrandit la carte (1 920 → 2 880 m, relief entièrement nouveau). Les pistes et gares d'une
partie en cours sont posées sur l'ancien relief : les recharger telles quelles serait incohérent, mais
repartir de zéro ferait perdre argent, objectifs, étoiles et village.

## Décision
- Une sauvegarde plus ancienne est **toujours** chargée. Seule une sauvegarde d'une version plus récente
  que le jeu est ignorée (et jamais écrasée par la lecture).
- `SaveGame.VERSION` porte la version du format et du monde. Chaque saut a sa fonction de migration
  (`SaveGame._v1_to_v2`, puis `_v2_to_v3`…), branchée dans `SaveGame._migrate_step` et **jamais supprimée** :
  une partie très ancienne monte de version en version. `SaveGame.upgrade(d, heightfield)` est appelé par
  `restore_world` et modifie la sauvegarde en place (la progression, chargée ensuite, voit la version à jour).
- Une migration conserve toujours : argent, jour et horloge, prix du forfait, progression (objectifs, paliers,
  déblocages, records), compteurs de la scène, tutoriel (fichier séparé), bâtiments avec leur niveau.
- Ce qui ne peut pas être transposé est **remboursé intégralement** (coût de construction, améliorations
  comprises) et annoncé une seule fois au chargement (`migration_notice`, bandeau « MISE À JOUR »), puis la
  partie migrée est réécrite.
- Toute migration a un test sur une **vraie** sauvegarde de la version précédente (`tests/fixtures/`).

## v1 → v2 (carte 2 880 m)
- Translation de tout le monde du centre de l'ancien village (960, 1728) vers le nouveau : même position
  par rapport au village et au pied du versant (écart de 7 m).
- Bâtiments : gardés ; s'ils ne tiennent plus, replacés au plus près (`Village.find_spot`), niveau conservé ;
  remboursés seulement si aucune place n'existe.
- Remontées puis pistes : gardées si elles restent valides sur le nouveau relief (règles du domaine, bâtiments
  compris), sinon remboursées. Les skieurs présents (positions de l'ancienne carte) sont renvoyés.
- Fixture : `tests/fixtures/save_v1.json` (écrite par le code de la version 1 : village de départ + restaurant
  niveau 2, téléski + verte, télésiège + rouge + noire, 7 objectifs, 23 456 €) : tout est conservé.

## Conséquences
- Chaque changement du monde ou du format demande une migration et sa fixture : plus de travail, mais aucune
  partie de joueur n'est jamais perdue.

## Étape 6 (systèmes de station) : clés facultatives, sans changement de version
- `resort.snow` (SnowCover : neige par secteur, canons), `resort.staff` (ResortStaff : pisteurs, moniteurs,
  damage), `resort.season` (SeasonCalendar : statistiques de la saison en cours).
- Absentes (ancienne partie) : neige de début de saison (70 cm en bas, 140 cm en haut : aucune piste ne ferme),
  pisteurs au nombre conseillé pour les pistes existantes, statistiques de saison qui démarrent au chargement.
- Test : `tests/test_systems.gd::test_round_trip_and_old_save` (fixture v1 : aucune piste fermée, argent intact).

## Étape 8 (hôtellerie, lot G) : clés facultatives, sans changement de version
- `resort.hotel` (Hospitality : prix de la nuit et services par hébergement, clients en séjour, dernière nuit,
  campagnes et offres), `resort.economy.prepaid` (publicité payée dans la journée).
- Absentes (ancienne partie) : prix conseillés, aucun service, aucune campagne ; l'occupation s'affiche en
  prévision jusqu'à la première nuit. Test : `tests/test_hotel.gd::test_old_save_loads_without_loss`
  (fixture `save_v1_advanced.json` : argent conservé, tous les hébergements listés).

## Étape 8 (raccordements, remontées améliorables) : clés facultatives, sans changement de version
- Remontées : `speed_lv` et `cap_lv` (0 à 2) ; absentes = remontée d'origine.
- Pistes : rien de nouveau n'est écrit. Le départ (aire de la gare amont, rayon 55 m, au lieu des départs
  numérotés à 34 m) et l'embranchement (piste dont une piste part) se déduisent du tracé au chargement :
  toute piste qui partait d'un ancien départ numéroté reste desservie.
- Test : `tests/test_raccord.gd::test_old_save_keeps_links` (fixture v7 avancée : aucune piste ne perd sa remontée).
## Étape 8 (scénarios, lot J) : emplacements séparés, carrière intacte
- La carrière reste dans `user://save.json` (clé web `altitude:/userfs/godot/app_userdata/Altitude - Resort Builder/save.json` inchangée) ; aucun champ
  ajouté à son format. Scénarios : `user://scenario_<id>.json` ; bac à sable : `user://sandbox.json` ;
  médailles : `user://scenario_medals.cfg`. Chemins et effacements passent par `GameSession`
  (`erase_mode_save` refuse la carrière). Seule « Nouvelle carrière » + confirmation efface la carrière.
- L'écran d'accueil ne réécrit jamais la partie tant qu'il est ouvert (`main.save_now` bloqué).
- `resort.snow.fall_factor` / `melt_factor` (climat d'un scénario) : écrits seulement s'ils diffèrent de 1.
- Test : `tests/test_scenarios.gd::test_career_never_overwritten` (carrière identique octet pour octet).

## Étape 10 (groupe de stations, lot N) : emplacements séparés, carrière intacte
- La station d'origine (« Val d'Altitude » par défaut, renommable) est la carrière : `user://save.json`, format inchangé.
- Chaque autre site : `user://site_<id>.json` (`GameSession.site_path`, clé web distincte). Groupe : `user://group.json`
  (`ResortGroup` : sites ouverts, noms, trésorerie du groupe, revenus cumulés, dernière station jouée). Absent = groupe
  avec la seule origine ; un site dont le fichier existe reste ouvert même si group.json est perdu.
- Virement station ↔ groupe : la station et le groupe sont réécrits ensemble (`main._group_transfer` → `save_now`).
- Test : `tests/test_group.gd::test_career_never_overwritten_by_group` (carrière identique octet pour octet).

## Étape 11 (lot S, damage et groupe) : clés facultatives, sans changement de version
- `resort.groom` (PisteGrooming) : qualité de neige par piste (absente = 80), pistes à damer ce soir, dameuses
  (absent = 2), coût du damage de la nuit passée (absent = 0).
- `group.earnings` (ResortGroup) : bénéfices des 5 derniers jours par station (absent = aucun, 0 €/min affiché).
- Test : `tests/test_grooming.gd::test_old_fixtures_load_unchanged` (save_v1, save_v2, save_v1_advanced).

## Étape 12 (pistes : largeur par tronçon) : clé facultative, sans changement de version
- Piste : `widths` (largeur en m de chaque tronçon entre deux points de passage, bornée 18–48 m), écrite
  seulement si la piste a été tracée ou modifiée avec l'éditeur de l'étape 12.
- Absente (ancienne partie) : 28 m partout (`Piste.WIDTH`), même tracé, même prix, même difficulté
  (toujours calculée sur le passage le plus raide, seuils inchangés). Les pylônes et leur hauteur se
  recalculent au chargement (rien n'est sauvegardé).
- Modifier une piste (prolonger, déplacer une épingle, élargir) garde son id et son nom ; seul le surplus
  de prix est payé. Refusé si une autre piste la rejoint ou si une zone équipée est posée dessus.
- Test : `tests/test_piste_editor.gd::test_old_fixtures_keep_widths_default` (save_v1, save_v1_advanced).
## Étape 12 (ville vivante) : clé facultative, sans changement de version
- `resort.city` (CitySim : population qui grandit de nuit en nuit, plus haut palier atteint, touristes et
  visiteurs de la veille). Quartiers, emplois, besoins et trafic sont recalculés à partir du village : rien
  d'autre à sauvegarder.
- Absente (ancienne partie) : population déduite de ce qui existe (logements, emplois des bâtiments et du
  domaine, lits), palier recalculé sans annonce rétroactive. Nouveau poste de recette `taxes` (0 sur un ancien bilan).
- Test : `tests/test_city.gd::test_old_saves_get_a_population` (les trois fixtures : argent intact, habitants et emplois déduits).

## Étape 13 (lot U, gameplay) : clés facultatives, sans changement de version
- `gameplay` (GameplayState) : hélicoptère (héliport, secours, héliski), courses du stade (record, dernier jour),
  missions du jour et succès, records de la dameuse pilotée, `last_seen` (horodatage réel arrondi à 5 min,
  base des gains hors ligne plafonnés à 8 h). Absente : valeurs neutres, aucun gain hors ligne au premier retour.
- `resort.groom.hand` : pistes damées à la main ce soir (la nuit ne les use pas en dessous). Absente : vide.
- Groupe (`group.json`) : les 5 stations du monde sont de nouveaux ids de site, ouverts seulement par le joueur.

## Étape 14 (enseignes, lot W) : clés facultatives, sans changement de version
- `group.chains` (ChainNetwork, user://group.json) : enseignes (famille, nom, couleur, standing, réputation,
  améliorations), établissements par station, dernier bilan. Écrite seulement s'il existe une enseigne ;
  absente ou invalide = aucune enseigne.
- Bâtiments d'enseigne dans la station jouée : types `chain_tearoom` / `chain_restaurant`, `Building.custom`
  `chain_outlet` / `chain_color` / `chain_standing` (gardés par `BuildingStyle.sanitize`). Accordés au chargement
  (`ChainNetwork.sync_village`) : posés s'ils manquent, retirés si l'établissement a été fermé ailleurs.
- Tests : `tests/test_chains.gd` (ancien group.json `tests/fixtures/group_v13.json`, `save_v1_advanced.json`).

## Étape 15 (accès et transports, lot Y) : clés facultatives, sans changement de version
- `resort.transport` (StationTransport : niveau de la gare, navettes, télécabine, dernier bilan d'accès) ; écrite
  seulement si une gare ou une liaison existe. Absente = aucune gare, tout le monde vient en voiture.
- `group.json` : `rail_links` (paires de stations du massif reliées par le train). Absente ou invalide = aucune ligne.
- Tests : `tests/test_transport.gd::test_resort_integration_and_old_save` (save_v1_advanced.json : pas de gare, clé
  absente, puis aller-retour) et `::test_massif_lines_and_chain_bonus` (group_v13.json : aucune ligne).
- Accès aux remontées (demande du 11 déc.) : `resort.transport.roads` (remontées reliées par une route + parking)
  et `resort.transport.skibus` (fréquence). Absentes = aucune route ni skibus ; le choix des remontées depuis le
  front de neige est seulement adouci (marche ×0,6 au-delà de 150 m). Test :
  `tests/test_transport.gd::test_distant_lift_gets_skiers_once_connected`.
- Lot Z : `group.json` → `airport` ({level 0..3, links {site: "shuttle" | "train" | "heli"}}). Absente = pas
  d'aéroport ; niveau borné, liaisons vers une station fermée ou un mode inconnu ignorées. L'aéroport n'est jamais
  écrit dans la sauvegarde d'une station (recopié à chaque chargement). Test :
  `tests/test_transport.gd::test_airport_build_links_and_effects` (group_v13.json : clé absente).
