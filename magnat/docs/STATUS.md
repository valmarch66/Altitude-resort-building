# Pierre & Poudreuse — état du projet

Jeu de gestion immobilière en station de ski (mobile, portrait), dérivé d'Altitude : Resort Builder mais
**totalement séparé** (projet Godot autonome dans `magnat/`, sauvegardes et stockage web propres).

- Démo jouable : https://claude.ai/artifact/Jva3Rq5Mph5jZAWZUvgZeu (même lien à chaque version)
- Branche : `claude/project-thread-6obo55` (reprend tout `claude/project-thread-yghg44`)
- Cahier des charges : `../docs/PROMPT_MAGNAT.md`

## Étape 13, deuxième lot : « L'après Wall Street » (2 janv. 2027) : EN ATTENTE DE VALIDATION de Valentin
- Demande : un jeu sérieux, pas d'ambiance de dessin animé ; un requin de la finance qui a réussi à Wall Street et prend sa retraite à la montagne (image de référence fournie).
- Histoire réécrite (`sim/story.gd`) : six chapitres, mêmes missions, mêmes choix et mêmes primes (les parties en cours continuent). Chaque chapitre s'ouvre sur une règle du
  joueur ; Victoire Delmas (associée) remplace Odette ; Armand Valbrune est le rival. Trophées à la place des souvenirs.
- Images : toutes refaites en illustration réaliste or et bleu nuit, recette dans `tools/portraits/ia/style.py` puis `style_installer.py`.
- Accueil : `ui/hero.gd` et `web/shell.html` montrent la même illustration en deux plans (décor, personnage détouré par `tools/make_hero.py`, réglages `tools/hero_reglages.json`).
  L'ancienne vue en 3D avec la grande cabine est retirée de l'accueil : son style ne va plus avec le personnage. Ses sources restent dans `tools/blender/accueil.py`.
- Interface : action principale en or mat (`Kit.OR`), titres en Jost (`Kit.display_font`, `Kit.caps_font`), rouge réservé aux alertes et démolitions.

## Étape 13, premier lot : personnages peints, domaines, quartiers de charme (1er janv. 2027) : EN ATTENTE DE VALIDATION de Valentin
- Personnages et scènes repeints, moins cartoon : film d'animation peint à la main, esprit affiche alpine des années 1950. Toutes les descriptions sont dans
  `tools/portraits/ia/style.py`, la mise en place dans `tools/portraits/ia/style_installer.py`. Même famille d'images pour les portraits, l'histoire, la salle des ventes et les domaines.
- Histoire réécrite, plus courte ; chaque chapitre s'ouvre sur une page du carnet d'Auguste. Accueil du jeu : titre, un seul grand bouton, deux liens discrets.
- Grands domaines (`sim/holdings.gd`, `ui/pages_domaines.gd`, banque puis « Placements ») : 18 lieux en cinq familles, parts de 10 à 100 %, prêt jusqu'à 50 %, travaux,
  affaire du mois, offres d'achat, imprévus. Clé de sauvegarde facultative « holdings ». Suite de tests « holdings ».
- Habitations : photos prises dans le jeu (`tools/thumbs.gd` puis `tools/make_thumbs.py`, `assets/biens/`), choisies par `ui/photo.gd`. À refaire après un changement de modèle.
- Quartiers : sept espaces de charme à construire et six petits décors (`tools/blender/charme.py`, catégorie « charme » de `sim/city.gd`), jardins et guirlandes posés seuls (`render/street_props.gd`).
- Pistes : relief, traces et contraste repris (`render/ski_view.gd`) ; skieurs et sièges avancent entre deux calculs (`lead` dans `render/street/alpine.gdshader`).
- Tutoriel : la fiche défile seule pour que le bouton à toucher reste au-dessus des onglets (`Guide._reveal`).
- Reste : fluidité sur un vrai iPhone ; suite de l'étape 13 (sons, anglais, longs tests).

## Étape 12 : aventure, tutoriel d'Odette, remontées et pistes refaites (31 déc. 2026) : EN ATTENTE DE VALIDATION de Valentin
- Histoire (`sim/story.gd`, portée par `Region.story`, clé facultative « story ») : « L'héritage d'Auguste », six chapitres, 20 missions mesurées sur la
  vraie partie (meilleur village du groupe), deux choix, hiver sans neige au chapitre 4 (`Story.snow_factor`), six souvenirs. Suite de tests « story ».
- Écrans : `ui/story_view.gd` (scène plein écran, médaillon `StoryView.medal`), `ui/pages_story.gd` (page `story`, le carnet), `ui/guide.gd` (accueil,
  bulle d'Odette, projecteur, repère, médaille d'étape, conseil). Après les neuf étapes, le bandeau suit l'histoire ; les primes de rang continuent seules.
- Illustrations : `assets/story/*.webp`, `assets/people/odette*.webp`, recette dans `tools/portraits/ia/scenes_*.py`.
- Équilibrage : `tools/balance.gd -- --story <graine>` (joueur automatique qui suit les missions). Deux freins : un quartier déjà cher monte de moins en moins
  vite (`Game._step_market`), et la banque demande jusqu'à 40 points d'apport en plus entre 4 et 24 M€ de dettes (`City.bank_caution`).
  Joueur automatique, graine 11 : 40 M€ à l'an 4 (53 avant), 90 M€ à l'an 6 (204 avant) ; chapitres 1 à 4 finis aux années 0,6 / 2,2 / 4,2 / 4,3.
- Ski : `tools/blender/remontees.py` (sièges, pylônes, gares, canons, dameuse), `render/piste_edge.gd` (balises, filets, panneaux, canons, dameuses de nuit),
  `render/skiers.gd` (file, montée, descente), nouvelles bosses et texture (`tools/make_piste.py`). Film : la caméra ne traverse plus les cabines.
- Captures : `tools/guide_capture.gd -- <dossier> [--story]`, `tools/studio.gd` pour voir un modèle seul.
- Reste : fluidité sur un vrai iPhone. Suite : étape 13 (finitions, sons, anglais).

## Étape 11 : empire, quartiers, enseignes, accueil (30 déc. 2026, soir)
- Piste, ombres, sapins et lumière d'hiver refaits (commit 870c044).
- Quartiers (`sim/quarters.gd`, `ui/pages_quarters.gd`) : cote de 0 à 5 selon services, parcs, commerces, transports et vie ;
  +3 % sur le terrain par étoile ; un quartier favorisé ; six embellissements. Station puis « Développer un quartier ».
- Empire (`sim/empire.gd`, `sim/prestige.gd`, `ui/pages_empire.gd`) : tour panoramique, palais des festivals et grand palace en
  trois tranches ; ventes de terrains de la commune ; alliances ; fusions d'entreprises et de groupes. Station puis « Votre empire ».
- Supermarché Sherpa (`Firms.MARKET`, un seul endroit pour changer le nom : marque existante, droit à obtenir ou nom à remplacer
  avant toute sortie). Enseignes sur les commerces, hôtels et services (`render/signs.gd`, noms dans `sim/shop_names.gd`).
- Accueil : montagne érodée (`tools/blender/relief.py` puis `accueil.py`, `relief.npz` conservé), grande télécabine
  (`tools/blender/gondole.py`), assemblage `tools/make_hero.py`. `web/shell.html` n'anime que `transform` et `opacity` :
  l'image bouge même pendant que le moteur démarre. `gondole.webp` doit garder son `.import` en `keep`.
- Télécabines du village refaites (`E.cabine`), éclairées la nuit.
- 21 suites vertes, PARCOURS OK (étape 11 comprise). iPhone simulé : trous d'affichage de 0,1 s au chargement, un seul d'environ 1 s ; à mesurer sur un vrai iPhone.
- Portraits (30) et salle des ventes refaits en cartoon, façon film d'animation (demande de Valentin, 20 h 41) : générés par IA avec Z-Image-Turbo,
  recette dans `tools/portraits/ia/` (`python z.py texte`, `python z.py 512 8 tous`, `python installer.py`). Un personnage = une entrée de `liste.py`.
  Images en `.webp`, importées avec perte (`compress/mode=1`). Les anciens dessins (`tools/portraits/gens.js`) ne servent plus.
- Reste : fluidité sur un vrai iPhone.
- Suite : étape 12 (aventure : histoire, missions, équilibrage).

## Étape 10, vie de la station (30 déc. 2026) : EN ATTENTE DE VALIDATION de Valentin

- **Moteur** (`sim/life.gd`, clé de sauvegarde facultative) : agenda de fêtes, soirées et compétitions, budgets, imprévus à trancher, avis des habitants et des clients, champion local à soutenir. Suite de tests « life ».
- **Écran** (`ui/pages_life.gd`, page `life`) : Station, puis « Vie du village » ; onglets agenda, avis, champion. Pastille sur la carte pendant une fête.
- **Décor 3D** (`render/life_view.gd`) : marché de Noël, concert, cinéma en plein air, alpage, terroir, courses, flambeaux, feu d'artifice. Lecture seule de la simulation.
- Captures : `--party=<id> --see --tab=<onglet> --hour=`. Piège : tout effet transparent posé sur les pistes a besoin de `render_priority` et de `fog_disabled`.
- Portraits (9) dessinés par programme.

## Netteté, lag et lumière sur iPhone (30 déc. 2026) : À CONFIRMER sur le vrai iPhone de Valentin

- Causes corrigées : village construit deux fois au lancement ; réglages du téléphone perdus à chaque nouvelle vue ; les 30 images/s d'iOS prises pour de la lenteur, ce qui baissait la netteté ; modèles `_x` montrés trop près.
- Budgets par qualité, préchauffage derrière l'écran de chargement, vitesse mesurée seulement après 8 s (`render/station_view.gd`, `scenes/main.gd`).
- Lumière : ombres de contact et halos des lampes (`render/near_light.gd`, `render/street/common.gdshaderinc`), teintes du jour (`day_cycle.gd`).
- Vérifié sur iPhone simulé seulement ; la fluidité réelle n'est pas mesurable ici.
- Reste : étapes 11 à 13 non commencées.

## Étape 9, des villages uniques (30 déc. 2026) : EN ATTENTE DE VALIDATION de Valentin

- **Architecture** : cinq familles de cinq bâtiments (`tools/blender/villages.py`, `render/village_look.gd`) : Soléane, Valmire, Forgeval, Aulneval, Hautecime. Arcelles garde les siens. Mêmes gabarits et mêmes règles de jeu, seul le décor change.
- **Forêts** : mélèzes (`fir.gdshader`, `forest.gd`), densité et lisière propres à chaque territoire (`StationView.WOODS`).
- **Saisons** : `StationView.set_month` (automne roux, printemps tendre) ; en mai et en octobre le village est en herbe sous des versants blancs.
- **Météo** (`render/weather.gd`) : pluie et chaussée mouillée à la belle saison, mer de nuages certains matins, ciel plus ou moins voilé. Décor seulement, tiré de la date.
- **Liaisons en 3D** (`render/links_view.gd`) : viaduc et train régional au sud, téléphérique à l'ouest, arrêt et autocars au bout de la grand-rue, chantiers visibles. Bouton « Voir sur la carte » dans la fiche d'une liaison.
- Captures : `--go=N --month=0..11 --link=train|cable|bus --mist=1 --snow=1`.
- Piège : `make_far.py` avant `pack_models.gd` après toute reconstruction de modèles.
- Reste : avis de Valentin, fluidité sur son iPhone .

## Étape 8, confort et beauté (30 déc. 2026) : EN ATTENTE DE VALIDATION de Valentin

Premier essai sur un vrai iPhone : pas fluide. Ce qui a changé (la fluidité réelle reste à mesurer par Valentin) :
- **Triangles** : environ 2,07 M → 0,73 M par image à hauteur de village (rang 6). Sapins en images de Blender (`render/forest.gd`, `tools/make_firs.py`),
  modèles lointains `_x` (`tools/make_far.py`), utilisés aussi pour les ombres.
- **Netteté** : sur téléphone, départ en qualité équilibrée ; la scène 3D vise un nombre de points (`StationView._apply_scale`), ajusté
  à la vitesse mesurée ; l'interface reste nette. Une seule zone d'ombre et MSAA 2x sous la qualité complète.
- **À-coups** : reconstructions étalées, une par image (`StationView._jobs`) ; gros modèles lus d'un bloc (format PKM2). Sur ordinateur : pire image 128 → 37 ms.
- **Domaine skiable** : sièges et skieurs recalculés une image sur deux ou trois de loin.
- **Neige** : sol, toits et chutes de neige décoratives certains jours d'hiver (`render/weather.gd`, sans effet sur la simulation).
- **Écran** : Région et Calques deviennent des boutons ronds. L'étiquette « Hameau · N habitants » est retirée car elle doublait le bandeau du haut ; le rang est dans la fiche Habitants.
- Après toute reconstruction d'un modèle dans Blender : `python3 tools/make_far.py`, puis `godot --headless --path . --script res://tools/pack_models.gd`.

## Ventes aux enchères et portraits refaits (30 déc. 2026) : EN ATTENTE DE VALIDATION de Valentin
- Participer : `ui/pages_auction.gd`. Carte en tête du Marché et pastille « Enchères dans N jours » sur la carte (`Hud._sale_btn`, masquée pendant le parcours guidé),
  puis trois étapes (Je découvre, Mon maximum, J'enchéris). « Participer » inscrit d'office. « Aller au jour de la vente » (`Hud.go_to_sale`) fait passer les jours
  normalement ; un bilan mensuel tombé entre-temps s'affiche en sortant de la salle. Page « Ventes aux enchères » (`auctions`) : mode d'emploi, ventes passées.
- Salle (`ui/auction_hall.gd`) : meneur et prix en bandeau, mon maximum et la valeur sur la règle, enchérir, laisser passer, me retirer, « Enchérir pour moi »
  (s'arrête au maximum et rend la main), « Autres gestes » (frapper fort, intimider).
- Conseil de maximum : valeur vérifiée après visite, 5 % sous l'estimation sinon. `tools/balance_auction_tip.gd`. Règles des concurrents inchangées.
- Sauvegarde : clés facultatives `auction.max` et `auction_log` (douze dernières ventes).
- Portraits (21) et salle dessinés par programme, personnages inventés : `tools/portraits/` (`node rendu.js <dossier>`, puis `python3 finir.py <dossier> assets`).
  Un personnage = une entrée de `gens.js`. Les anciens scripts Blender `portraits.py` et `salle.py` ne servent plus.
- Fluidité et lisibilité sur un vrai iPhone : NON VÉRIFIÉES.

## « Mon équipe » et casino (30 déc. 2026) : EN ATTENTE DE VALIDATION de Valentin
- Équipe (`sim/team.gd`, `ui/pages_team.gd`, clé facultative « team ») : gestionnaire de location (l'ancien majordome, `sim/butler.gd`, inchangé), architecte, fiscaliste,
  courtier, ingénieure énergie, conducteur de travaux. Bandeau des six postes en tête de « Mon patrimoine » et dans « Mes biens ».
  Chaque économie est comptée quand la dépense est payée (`Team.book`) ; l'estimation avant embauche (`Team.forecast`) part du patrimoine et des travaux des douze derniers mois.
  Efficacité de moitié à l'arrivée, pleine après trois mois. Portraits `assets/people/<id>.png`, initiales si l'image manque.
- `Lot.work_paid` garde l'acompte d'un chantier : une remise qui change pendant les travaux ne fausse plus le solde.
- Casino (`sim/casino.gd`, `ui/pages_casino.gd`, clé facultative « casino ») : autorisation (rang Commune, station niveau 4, relation 55), 3,2 M€, trois agrandissements,
  trois clientèles, prélèvement public de 20 à 70 % par tranche. Un seul par village, aucun jeu de mise pour le joueur. Bâtiment : `tools/blender/casino.py`.
- Équilibrage : `tools/balance_team.gd` (`-- --station`, `-- --hire`). Casino : environ 11 à 18 % par an dans une station pleine, à perte dans un petit village.

## Phase 7, première livraison (30 déc. 2026, nuit) : EN ATTENTE DE VALIDATION de Valentin
- Ski : `sim/ski_plan.gd`, station en dix niveaux proposés par le jeu (pistes et remontées fixées à chaque niveau ; le tracé libre n'est plus demandé au joueur).
  Le versant est élargi (environ 1 300 m), les skieurs sont dessinés au même plan que la neige, la file d'attente est devant le départ, côté village.
- Front de neige (`render/snow_front.gd`) : guichets, trois parkings, magasin, bar, garderie, secours. Neuf offres commerciales, trois à la fois (`Resort.OFFERS`),
  dont le coût grandit avec la station (niveau puissance 1,45).
- Placements : 28 titres dont dix suivent des années réelles 2015-2025, actions des six concurrents, trois paniers. Voir `PLACEMENTS.md`.
- Rues : passages piétons, marquages, mobilier, passants à l'arrêt, chiens, lumière de midi adoucie, été sans neige, herbe refaite.
- Confort (`ui/pages_settings.gd`, bouton en bas de la page Station) : taille des textes, qualité de l'image, trois points de sauvegarde (`SaveStore.write_slot`, `restore_slot`).
- Huit défis de plus (niveaux de station, offres, parkings, placements).
- Station avec tous les équipements au meilleur prix, sans offre : 1,2 M€ par an au niveau 1, 3,6 au niveau 4, 6,2 au niveau 6, 14 au niveau 10, soit un retour de deux à trois ans.
  Sans aucun équipement, une station de niveau 6 ou plus perd de l'argent : c'est voulu.
- Poids de l'image : 110 à 165 appels de dessin et 1,1 à 1,6 M de triangles en qualité complète. Fluidité sur un vrai iPhone : NON MESURÉE.
- Pas fait : traduction anglaise, compilation iOS et Android, achat unique. Préparation : `MISE_EN_MAGASIN.md`.

## Phase 6, les régions (29 déc. 2026) : EN ATTENTE DE VALIDATION de Valentin
- Six territoires (`sim/region.gd`, `Region.PLACES`) : Arcelles (départ), Soléane (familiale), Valmire (lac, saison d'été), Forgeval (industrielle),
  Aulneval (réserve), Hautecime (prestige). Chacun a son relief, son lac, ses rues, ses maisons et ses coefficients (prix, chantiers, habitants, skieurs, entreprises).
  Ils s'ouvrent quand Arcelles est un village et selon le patrimoine du groupe (2 à 9 M€), contre des droits (450 k€ à 1,8 M€) et une dotation.
- Chaque village ouvert est une vraie partie (`Game`) qui continue d'avancer quand on n'y est pas (`Region.away`), sans second salaire ni seconds placements.
  En jeu, un seul village lointain avance par image (`Region.lazy`, `tick`) ; tout est rattrapé avant un voyage, une clôture ou une sauvegarde.
- Voyager (`Region.travel`, `main._travel`) échange le contenu de la partie affichée et reconstruit la vue 3D derrière un voile.
- Groupe : transferts, trésorerie centralisée, caution pour emprunter, liaisons (autocar, train, téléphérique), quatre services communs, dont l'intégration fiscale (holding).
- Secteurs (`sim/sectors.gd`, `render/sector_look.gd`) : forêt, versant, lac, alpage autour de chaque village, un aménagement au choix parmi deux.
- Écrans : carte de la région (`ui/region_map.gd`, bouton « Région »), pages « Votre groupe » et « Les secteurs » (`ui/pages_group.gd`). Image : `tools/blender/region.py`.
- `City.place` et `Terrain` sont statiques : toute partie qui avance ou se charge pose son territoire, et `StationView.setup` celui qu'elle affiche.
- Sauvegarde : clés facultatives `place`, `region`, `city.sectors`. Dans le navigateur, une partie de plus de 300 000 signes est compressée (`SaveStore._pack`) :
  six villages après deux ans font 1,4 Mo, 160 Ko compressés. Une version plus ancienne du jeu ne saurait pas relire une partie compressée.
- Vérifié : 113 tests, parcours au doigt complet, version web ouverte dans un navigateur émulant un iPhone (partie compressée relue, carte ouverte). Fluidité sur un vrai iPhone non mesurée.
- Contrôle : `tests/test_region.gd`, étape `_region` du parcours au doigt, `tools/balance_region.gd` (3 ans avec 1 M€, avant le dernier réglage de Soléane) : Arcelles inchangé
  (3,5 à 4 M€ en vendant, 6,1 à 7,1 M€ en louant), autres territoires de 4 à 16 M€.
- Reste possible : fusion d'entreprises, liaisons visibles dans les villages en 3D, identité architecturale propre à chaque territoire (mêmes modèles partout).

## Phase 5, concurrence et enchères (29 déc. 2026, nuit) : EN ATTENTE DE VALIDATION de Valentin
- Concurrents : `sim/rivals.gd` (classe `Rivals`, `game.rivals`), six groupes inventés dans `Catalog.RIVALS` (trois dans Val Sorbier). Goûts, humeur,
  caisse, crises ; ils réservent des terrains (rachetables), bâtissent, achètent des biens et des affaires familiales, proposent rachats et copromotions.
  Rachat d'un groupe : trois fois son patrimoine, ou en crise (rabais). Il reste toujours au moins huit terrains libres.
- Niveau Paisible, Normal, Compétitif, réglable à tout moment : Station > Concurrents et partenaires (`ui/pages_rivals.gd`).
- Enchères : `sim/auctions.gd`. Annonce (visite à 600 €, défaut ou bonne surprise cachés, inscription), séance au tour par tour dans
  `ui/auction_hall.gd` (enchérir, frapper fort, intimider une fois, laisser courir, se retirer), puis résultat et financement choisi après coup (12 jours).
  Le temps du jeu est arrêté dans la salle ; un joueur inscrit est attendu.
- Images : `tools/blender/salle.py`, `portraits.py`.
- Sauvegarde : clé `rivals`, optionnelle ; une enchère commencée avec l'ancienne règle redevient une annonce.
- Contrôle : `tests/test_rivals.gd`, `tools/balance_rivals.gd`. En suivant jusqu'à la valeur du bien, on gagne 60 ventes sur 60 en Paisible,
  47 en Normal, 24 en Compétitif, à 90, 95 et 96 % de la valeur (médiane). Partie automatique sur 3 ans : 3,5 à 4 M€ en vendant, 6,1 à 7,1 M€ en louant,
  soit environ 10 à 15 % de moins qu'avant, sans utiliser ni enchères ni partenariats.
- Test des marges : moyenne sur douze parties au lieu de quatre (le hasard du marché dominait ; marges inchangées sur 24 parties).
- Pas encore fait : alliances durables entre concurrents, enchères de terrains.

## Phase 4, entreprises et finances (28 déc. 2026, nuit) : EN ATTENTE DE VALIDATION de Valentin
- Règles : `sim/firms.gd` (classe `Firms`, `game.firms`). Huit métiers, trois tailles, trois politiques de prix, demande selon habitants,
  visiteurs et chantiers, conjoncture en quatre temps, prêt porté par l'entreprise, caisse, dividendes, associé à 30 %, rachat des affaires familiales.
- Synergies (contrôle d'au moins la moitié) : bois et construction sur les chantiers, menuiserie sur les rénovations, hydro sur l'énergie et les
  remontées, autocars sur les skieurs, fromagerie et brasserie sur l'attractivité et les commerces, blanchisserie sur les frais de location.
- Structure : nom propre, société immobilière (25 %, amortissements et travaux déduits, déficits reportés, pas d'abattement à la revente), holding.
- Trésorerie : note de la banque A à D, crédit de trésorerie sur les biens, compte à terme avec réserve automatique.
- Placement : les entreprises réutilisent les équipements publics de la carte (`F_CIVIC`, `city.civic`). Terrain à soi ou loué à la commune.
- Modèles `tools/blender/entreprises.py` ; photos des fiches `assets/firms/*.webp`, prises dans le jeu.
- Écrans : `ui/pages_firms.gd` (Mes biens > Entreprises, fiche, impôts, encarts Banque), catégorie « Métiers » de Construire, patrimoine, bilan du mois.
- Sauvegarde : clé `firms`, optionnelle ; une ancienne partie démarre sans entreprise, en nom propre.
- Contrôle : `tests/test_firms.gd`, `tools/balance_firms.gd` (rentabilité par taille de village), étape `_entreprises` du parcours au doigt.
- Vérifié : 96 tests, parcours au doigt complet, équilibrage 3 ans inchangé sans entreprise (4,4 à 4,8 M€ en vendant, 6,9 à 8,2 M€ en louant).
- Pas encore fait : fusion de deux entreprises, intégration fiscale, terrain agricole.

## Phase 3 bis, accueil, station au joueur, majordome (28 déc. 2026, nuit) : EN ATTENTE DE VALIDATION de Valentin
- Accueil : tableau rendu par `tools/blender/accueil.py` (Cycles, deux plans, portrait et paysage), étalonné par `tools/make_hero.py` vers
  `assets/hero/` ; animé sur la page de chargement (`web/shell.html`) puis dans le jeu (`ui/hero.gd`), même cadrage. Le jeu appelle
  `window.ppHandoff()` quand son écran d'accueil est prêt. Au lancement, plongée dans le village puis descente de la caméra.
- Nouvelle partie du Hameau : 1 000 000 €, une rue, 8 bâtiments, une remontée, une piste (`WorldGen`). Les parties en cours gardent tout.
- Domaine au joueur : `sim/resort.gd` (forfait, fréquentation, recettes, charges, 7 équipements), fiche `ui/pages_resort.gd` (onglet Station, outil Ski).
- Services : `City.funding` (commune 30 % selon sa caisse, région, joueur comptant ou emprunt sur 15 ans). Le foncier suit les équipements ouverts ;
  un terrain nu se revend (`City.sell_parcel`).
- Majordome : `sim/butler.gd`, `ui/pages_butler.gd` (page Mes biens). 900 €/mois + 4 % des loyers, remplace l'agence sur les biens confiés.
- Sauvegarde, clés toutes optionnelles : `butler`, `treasury`, `credits`, `land_paid`, `works`, `pass_price`, `history`, `butler_off` (lot).
- Vérifié : 83 tests ; parcours au doigt en 14 s : `xvfb-run -a -s "-screen 0 1200x2600x24" godot --audio-driver Dummy --fixed-fps 60 --path . --script res://tools/ui_flow.gd` ;
  version web ouverte en émulation iPhone et en 1280x720. Équilibrage 3 ans : 4,4-4,6 M€ en vendant, 7,2-8,2 M€ en louant (patrimoine net).
  Fluidité sur un vrai iPhone non mesurée.

### Deuxième mise à jour (28 déc., nuit)
- Skieurs : `tools/blender/skieurs.py` (5 tenues à ski, 5 en surf, schuss, debout), `render/skiers.gd` (virages coupés, espacement, école de ski, files, traces).
- Film du domaine : `ui/ski_film.gd` (télésiège, drone, suivre, travelling, vallée), ouvert depuis Station et l'outil Ski.
- Rues et bâtiments : `render/plot_fit.gd` place chaque bâtiment, toit compris, derrière le trottoir ; murets et entrées (`VillageLife.yard`),
  voiture garée seulement s'il y a la place ; quatre bâtiments de Val Sorbier écartés de la chaussée à l'affichage. `tests/test_plot_fit.gd`.
- Majordome au choix : six personnes inventées (`Butler.PEOPLE`), portraits `tools/blender/portraits.py`. Une ancienne partie garde Inès aux mêmes conditions.
- Patrimoine : `ui/pages_wealth.gd`, en touchant le bandeau du haut. Marchés : `ui/pages_invest.gd`, `sim/markets.gd` (6 nouvelles valeurs, dividendes
  trimestriels, versements mensuels, seuils de vente, obligations 1, 3 et 5 ans). Clés de sauvegarde toutes optionnelles.
- Vérifié : 87 tests, parcours au doigt complet, version web en émulation iPhone. Équilibrage 3 ans : 4,4 à 4,6 M€ en vendant, 7,6 à 8,0 M€ en louant.
  Fluidité sur un vrai iPhone non mesurée. Téléchargement : environ 32 Mo.
- Défaut connu : le bonhomme de neige reste visible l'été. Prochaine étape : phase 4 (entreprises et finances).

## Phase 3, immobilier du Hameau (28 déc. 2026, nuit) : livrée en deux fois, EN ATTENTE DE VALIDATION de Valentin
- Règles : `sim/promo.gd` (fonctions pures), appelées par `City`. Projet composé (« spec » : standing 2-5, niveaux selon le rang de la ville,
  façade, destination, prix). Un projet vide garde l'ancien comportement (promoteurs, anciennes sauvegardes, tests).
- Aperçu fidèle : le tirage dépend de la parcelle (`Promo.seed_for`), les lots annoncés sont les lots livrés.
- Vente sur plan : apport 25 %, bureau de vente, chantier à 40 % de réservations, un programme à la fois par rang ; à la livraison les ventes paient
  frais (5 %), impôt et chantier, les invendus reviennent au joueur avec le solde du prêt. Abandon possible avant le chantier (3 % perdus).
- Immeuble entier : surélever (`City.raises`), démolir (bâtiment `kind = "gone"`, lots neutralisés car indexés par identifiant).
- Local commercial transformable en logement (`Catalog.WORKS`, `convert`). Chalet de prestige au catalogue dès le rang Village.
- Marché : la pénurie ou la vacance d'un standing joue sur le loyer (±6 %) et le temps de relocation. Le coût des chantiers suit la ville
  (`City.cost_index`, 1 à 1,36).
- Écrans : `ui/pages_promo.gd` (fiche « Votre projet » avec le vrai bâtiment sur la parcelle, suivi des réservations, chantiers, demande).
- Équilibrage : `tools/balance.gd -- --promo`. Sur 3 ans et 3 graines, patrimoine de 200 k€ à 2,4-3,0 M€ en vendant, 0,9-1,0 M€ en louant.
- Clés de sauvegarde ajoutées, toutes optionnelles : `raises`, `cost_index`, et dans un chantier `spec`, `seed`, `plan`, `sold`, `wait`, `land`.
- Vérifié (première livraison) : 71 tests, parcours complet au doigt (`tools/ui_flow.gd`, étape `_vente`).
- Deuxième livraison, équipements publics : 12 modèles du kit (`tools/blender/publics.py`, `pub_*.pkm` ; mairie, école, poste, médical, pompiers,
  déchetterie, gare routière, tourisme, parc, salle des fêtes, église, place). Teintes, sapins et véhicules des parvis : `render/civic_look.gd`
  (lignes 32 à 43 de la planche des teintes). L'ancien dessin en code est retiré de `render/civic_mesh.gd`, qui garde le chantier et l'abri de navette.
- Grands programmes : `City.partner` trouve la parcelle voisine (même rue, libre, sans route entre les deux), réglage `wide` du projet, bouton
  d'achat de la voisine dans la fiche. Un seul bâtiment de 40 m (`Promo.WIDE_W`, `Promo.is_wide`), deux ailes du kit et le corps central
  `pub_pavillon` (`KitLook.parts`). Lots doublés, coût x1,86, durée x1,25. Aucune nouvelle clé de sauvegarde. Une rue ne peut plus traverser un immeuble.
- Marges simulées (valeur livrée sur coût, une ou deux parcelles) : immeuble 65 / 73 %, résidence 45 / 56 %, hôtel 19 / 28 %.
- Vérifié : 72 tests, parcours au doigt (`_grand`), version web ouverte dans un navigateur émulant un iPhone. Fluidité sur un vrai iPhone non mesurée.
  Téléchargement de la démo : environ 29 Mo au lieu de 24.
- Reste possible : choix du plan des logements (petits ou grands appartements), chantiers publics encore simples.

## Phase 2 bis, circulation, montagne et interface (28 déc. 2026, soir) : livrée, EN ATTENTE DE VALIDATION de Valentin
- Circulation (`render/traffic.gd`) : voies, priorités, distances de sécurité, demi-tours, ronds-points ; `tests/test_traffic.gd` vérifie qu'aucun
  véhicule n'en recouvre un autre. Bus sur les lignes de navette.
- Ronds-points (`City.build_round`, outil Route) et chemin de fer (`City.build_rail`, outil Lignes > Train, vue `render/rail_view.gd` : gare, quais,
  caténaire, passages à niveau, rame). Sauvegarde : clés optionnelles `rounds` et `rail`.
- Remontées : téléski remplacé à l'écran par un télésiège 2 places (l'identifiant interne `teleski` est gardé pour les sauvegardes), sièges occupés, gares,
  pylônes, enneigeurs, dameuse, skieurs habillés (`KitLook.OUTFITS`). Pistes : `PISTE_SHADER` de `render/ski_view.gd`.
- Arbres refaits (`tools/blender/decor.py`, `epicea`), piétons : 4 silhouettes, 11 tenues, marche articulée, groupes (`VillageLife.walkers`).
- Caméra : boussole (`ui/compass.gd`) à glisser pour tourner sans limite et incliner, la toucher recadre ; clavier (flèches ou ZQSD, A/E, R/F, page haut/bas) ;
  la caméra se relève devant les toits (`StationView.roof_at`).
- Lumière : ombres de nuages (`clouds_on`), contraste, rayons adoucis. Interface : verre bleu nuit, fiches blanches, corail (`ui/kit.gd`).
- Mesures (Hameau de 2 ans, vue courante) : 60 à 108 appels de dessin, 0,9 à 1,6 million de triangles, plus lourd que la phase 2. Fluidité sur iPhone NON mesurée.
- Restes : équipements publics encore faits en code, rues de Val Sorbier très droites, passants sombres à contre-jour.

## Phase 2, style propagé à tout le jeu (28 déc. 2026) : livrée, EN ATTENTE DE VALIDATION de Valentin
- Rue témoin validée le 28 déc. ; le Hameau et Val Sorbier utilisent les mêmes modèles, matières, ciel et lumière.
- `render/kit_field.gd` : bâtiments et voitures instanciés, modèle complet de près, `_l` au loin et pour les ombres.
  `render/kit_look.gd` : quel modèle et quelle façade pour quel bâtiment (le standing choisit le style).
- `render/building.gdshader` (maillages faits en code), `render/terrain.gdshader` (relief), `street.gdshader` avec `world = 1` (rues du Hameau).
- `render/sun_shafts.gd` : rayons du soleil, un appel de dessin, posés à la limite entre ombre et lumière.
- Heure décorative (sans effet sur la partie) : `StationView.light_mode`, réglage dans la page Station, clé `view/light` de `pp_settings.cfg`.
- Qualité baissée seule sous 28 images/s pendant 5 s (`StationView.set_quality`, web seulement).
- Mesures (Hameau de 2 ans) : 62 à 84 appels de dessin, 0,90 à 1,0 million de triangles (avant : 36 à 43 et 0,55 à 0,63 million).
  Fluidité sur iPhone NON mesurée.
- Restes : équipements publics encore faits en code (aire de jeux, clinique), clocher de Val Sorbier anguleux, passants de près.
- Piège : un MultiMesh sans `use_colors` annule la couleur des sommets en Compatibility.

## Phase 1, rue témoin (28 déc. 2026) : livrée et VALIDÉE par Valentin
- Scène à part, bouton « Rue témoin » de l'écran titre : détails et commandes dans `RUE_TEMOIN.md`, licences dans `ASSETS_LICENCES.md`.
- Sauvegardes : copie `.bak` de la session précédente, fichier illisible gardé en `.illisible` (`scenes/save_store.gd`, `tests/test_save.gd`).
- Vrai gras Open Sans (fini le texte moucheté), losange dessiné à la place du caractère manquant.
- Construction rééquilibrée (28 déc.) : coûts relevés (chalet 260 -> 480 k€, immeuble 720 k -> 1,2 M€...), chalets et hôtels neufs plus
  compacts, prêt limité par les revenus (`City.finance`, l'apport complète), dette des chantiers dans la dette et le patrimoine
  (`City.pending`). Biens déjà livrés inchangés. Joueur simulé actif : 1,5 à 2,4 M€ en 4 ans (avant : 9 à 13 M€). `tests/test_finance.gd`.
- Audit : `PHASE0_AUDIT.md` (défauts 1 à 6 corrigés).

## Cycle C, habitants (phase 4, 12 déc. 2026, branche magnat-habitants)
- `sim/population.gd` : population agrégée par quartier et 6 profils (+ résidences secondaires), budget, besoins
  (logement par standing, emploi, école, santé, commerces, transports, loisirs), satisfaction, emplois/chômage,
  demande par standing (bas/moyen/haut) qui fait bouger loyers et prix par quartier, saisonnalité.
- Fiche « Habitants » (barre du haut « N hab. · humeur % » ou bouton de la fiche Commune) : profils, besoins non
  couverts avec conseils concrets. Calques carte (bouton Calques) : Prix au m², Satisfaction, Demande.
- Mode Construire : les barres H/C/T sont remplacées par « Manque : … » en clair.
- Sauvegarde : clé optionnelle `people` dans `city` ; sans elle (ancien Hameau), équilibre recalculé (testé).
- Captures : `tools/people_capture.gd`, préfixe H_ dans captures/cycleC/.

## Ce qui est jouable (nuit du 11 au 12 déc. 2026)
- Station fictive « Val Sorbier 1850 » en 3D carte postale : 25 bâtiments, 5 terrains, 5 quartiers aux prix au m² différents.
- Marché : annonces de particuliers et de rivaux (vendeur pressé, succession), offre, contre-offre, refus.
- Crédit : apport, durée 15/20/25 ans, taux selon le marché, capacité d'emprunt (40 % des revenus), frais de notaire.
- Location : saisonnière à la semaine (prix par saison), à l'année, conciergerie de luxe ; occupation et note des locataires.
- Travaux : 5 types, 3 artisans (prix, délai, aléas), chantiers visibles sur la carte.
- Revente : agence, impôt sur la plus-value avec abattement, remboursement du prêt, vente express.
- Promotion : achat de terrain, permis (relation avec la mairie), 5 programmes, vente sur plan, livraison de lots neufs ;
  le programme le plus rentable est mis en tête.
- Ventes aux enchères : une tous les 40 à 70 jours, 10 jours, rivaux à plafond secret, prolongation en fin de vente.
- 3 investisseurs rivaux, événements (taux, neige, star, loi, train...), bilans mensuels, 5 rangs, 13 objectifs guidés.
- Sauvegarde automatique (user://pierre_poudreuse.json + localStorage `pierre_poudreuse_save_v1`).
- Absence : 2 jours de jeu par heure réelle, 30 jours maximum, avec un résumé au retour.
- Travaux en plus : extension/surélévation (chalets, fermes ; une fois, mairie ≥ 35), division en deux lots ;
  chaque devis affiche l'estimation après travaux et le gain net.
- Copropriété : majoritaire dans un immeuble, on vote un ravalement (+20 % d'état, +6 % de valeur pour tous les lots).
- Clientèle par bien (familles, aisés, internationaux...) et dernier avis des locataires.
- Calque « Prix au m² » sur la carte (prix et évolution sur un an par quartier).
- Banque : renégociation quand les taux baissent (1 % + 1 500 €), remboursement anticipé (2 %).
- Gestion locative par une agence (7 %) : loyer remis au prix du marché chaque mois.
- Hôtel : bail commercial ou exploitation en direct (65 chambres, prix à la nuit, 55 % de frais, séminaires en intersaison).
- Village vivant : voitures sur les routes, skieurs ; l'été, pistes et bas-côtés verdissent.
- 9 défis à primes en parallèle des objectifs (onglet Station).
- Musique, vent et sons d'interface repris d'Altitude ; réglages Sons / Musique (user://pp_settings.cfg).

## Commandes (depuis `magnat/`)
- Tests : `godot --headless --path . --script res://tests/run_tests.gd`
- Capture téléphone : `xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/capture.gd -- out/x.png --page=market`
  (pages : title, report, market, mine, bank, works, station, offer, lot_mine, offline, et `mid_<page>` après ~14 mois
  de jeu automatique : mid_rent, mid_renovate, mid_sell, mid_plot, mid_program, mid_site, mid_auction...)
- Parcours complet de l'interface (vrais boutons) : `xvfb-run -a godot --path . --script res://tools/ui_flow.gd`
- Équilibrage : `godot --headless --path . --script res://tools/balance.gd`
- Web : `godot --headless --path . --export-release "Web" build/web/index.html && python3 tools/pack_web.py build/web`

## Pistes suivantes
- Types de clientèle (familles, aisés, internationaux) et avis détaillés ; agence de gestion.
- Calque d'occupation sur la carte.
- Autres stations, scénarios, sons.

## Étape 2 (12 déc. 2026, version 9 de la démo)
Brief : docs/STEP2_BRIEF.md. Deux lots fusionnés :
- **Prestige** : chalets à 3 habillages (madriers, crépi + bois, crépi), volets, encadrements, toits épais à stalactites,
  guirlandes ; immeubles en 3 standings ; place en marché de Noël, chapelle refaite ; titres de section laiton (Kit.section
  renvoie un Control). Perf carte : ~137-158 appels, ~440-464 k primitives.
- **Contenu** : placements (sim/markets.gd : livret, obligations, indice Europe 50, 3 actions tourisme, courtage, flat tax),
  résidence sociale et résidence palace, garages et parkings, parking souterrain, activités (sim/ventures.gd : boulangerie,
  bar, location de skis, restaurant, spa, patinoire ; gamme, personnel, améliorations, gérance, revente), 8 défis,
  bâtiments 3D dans render/extra_mesh.gd.
- Sauvegarde : clés optionnelles (markets, acc.ventures/invest, lot.social/venture/v_*) ; anciennes parties reçoivent les
  nouveaux bâtiments une seule fois (drapeau content2).
- 25 tests verts, ui_flow PARCOURS OK. Worktree neuf : lancer `godot --headless --path . --import` avant les tests.
- Restes : fumée de cheminée, traces de pas, village encore aéré, marges des programmes larges (palace très rentable).

## Cycle A, phase 1 « identité » (12 déc. 2026, branche magnat-identite)
- Chargement web (web/shell.html) : village alpin au crépuscule en SVG, fenêtres qui s'allument avec la jauge, cheminées,
  neige, blason et marque « Pierre & Poudreuse », jauge laiton avec pourcentage, astuces qui défilent. Mécanismes gardés
  (altitudeDownload, watchdog 45 s, Réessayer, zones sûres --sat/--sab).
- Achat en un écran : la fiche d'un bien en vente propose « Acheter au prix » (apport 10/20/40 %/comptant pré-rempli au
  plus juste, crédit 20 ans, tuiles À sortir / Crédit / Solde par mois) ; « Faire une offre plus basse » ouvre la
  négociation habituelle. Terrain : bouton d'achat avec le total frais compris.
- Identité : vignettes illustrées par type de bien (ui/icon.gd, rendues une fois en texture : pas d'appel de dessin en
  plus), en-têtes de fiches avec chiffre clé en grand (Kit.hero, Kit.stat), coins plus ronds, boutons 50 px, segments
  et curseurs 44 px, boutons de vitesse et de fiche 44 px. Lignes de listes sans trou d'appui entre deux cartes.
- Formes douces : render/props.gd (sapins à étages bombés et bord festonné, voitures galbées, lampadaires le long des
  routes du village) ; neige des toits aux coins arrondis et rives à festons adoucis (chalet.gd, aussi pour les immeubles).
- Perf carte (page=map, échelle 2) : 160 appels / 528 k primitives (avant 159 / 476 k). Vue large : 178 / 495 k.
- Captures : /mnt/project-files/altitude/magnat/captures/cycleA/I_*.png.

## Cycle A (12 déc. 2026, version 10 de la démo) — voir docs/AUDIT_ROADMAP.md et docs/CYCLE_A_BRIEF.md
- Phase 1 : défilement tactile des listes réparé (tools/scroll_check.gd), feuille agrandissable par la poignée, achat
  « au prix » en un écran, vignettes illustrées par type de bien, boutons ≥ 44 px, chargement web illustré (village au
  crépuscule), sapins/voitures/lampadaires adoucis (render/props.gd).
- Phase 2 : mode « Hameau » (Arcelles) : sim/city.gd (grille de parcelles 24 m, routes, zones, foncier, demande,
  promoteurs non joueurs, rangs Hameau → Village 80 hab. → Commune 220 hab.), ui/build_mode.gd (Route, Zoner, Acheter,
  Bâtir avec fantôme et rotation, Démolir), ui/pages_city.gd. Sauvegarde séparée user://pp_hameau.json +
  localStorage pierre_poudreuse_hameau_v1 ; Val Sorbier inchangé.
- 32 tests, PARCOURS OK, DÉFILEMENT OK. Perf : Val Sorbier 175 appels / 495 k ; Hameau 97-191 appels / 140-360 k.
- Restes : objectifs, onglet Chantiers et page Station pas encore adaptés au Hameau ; bâtiments sur une seule
  parcelle ; pas de démolition de bâtiment ni de permis dans le Hameau ; onglets sans icônes redessinées.

## Cycle B, agent « premium » (12 déc. 2026, branche magnat-premium)
- Fin de l'effet « Game Boy » : relief en maillage indexé à normales lissées (maille 10 m au village, diagonale choisie
  selon la pente), occlusion douce des creux peinte dans les sommets, bosses et congères par le shader (s'estompent au
  loin), neige bleutée dans les pentes et les creux, rochers à strates. Lumière filmique (exposition 0,86), ambiance bleu
  ciel, soleil chaud, brume bleutée plus légère, saturation +8 %. Ombres : portée ajustée à la hauteur de la caméra
  (200-820 m, bords nets de près), 1re cascade resserrée, fondu entre cascades, flou 1,6. Matières procédurales dans le
  shader des bâtiments (bois en planches veinées, pierre en moellons, crépi grainé, neige des toits bleutée côté ombre,
  feuillage des sapins en touffes) qui s'effacent avec la distance. Sapins proches à 10 pans (au lieu de 8), LOD à 600 m.
- Banque : tableau de bord (dette totale, mensualités, intérêts restants, jauge du taux d'endettement avec la limite de
  40 %, capacité restante), un encart par prêt (bien et type de prêt, taux, capital restant, mensualité, date de fin,
  barre « remboursé », Renégocier / Solder), échéancier de la dette jusqu'à extinction (repères 5/10/15/20 ans),
  simulateur « Combien puis-je emprunter ? » (montant, 15/20/25 ans → mensualité, taux, coût du crédit, avis de la
  banque). Marche aussi dans le Hameau (prêts de construction). Aucune donnée de sauvegarde ajoutée.
- Perf (échelle 2) : carte page=map 158 → 140 appels, 528 k → 534 k primitives ; vue large 175 → 181 appels, 495 k → 488 k ;
  village rapproché 60 → 40 appels, 546 k → 500 k ; Hameau 97 appels, 198 k → 233 k.
- 32 tests, PARCOURS OK, DÉFILEMENT OK. Captures : /mnt/project-files/altitude/magnat/captures/cycleB/P_*.png.
- Restes : routes encore en aplat (fichier de l'agent infrastructures), pas d'ombre de contact au pied des bâtiments,
  dans le Hameau le bouton « Construire » chevauche la feuille ouverte (ui/build_mode.gd).

## Cycle B (12 déc. 2026, version 11 de la démo) — docs/CYCLE_B_BRIEF.md
- Chantiers du Hameau de 1 à 2 mois (chalet 40 j ... hôtel 60 j). MSAA 2× sur le web.
- Infrastructures (sim/city.gd, render/civic_mesh.gd, render/city_roads.gd) : 10 équipements publics avec coût, chantier,
  entretien, rayon d'effet (valeur, demande), conditions de rang (Village : mairie ; Commune : école + médical ; Station :
  office de tourisme + gare routière, 400 hab.), budget communal mensuel (taxe foncière, subventions, navettes), fiche
  Commune ; rues et avenues ; lignes de navette avec bus. Clés optionnelles city.avenues/civic/lines/applied/budget.
- Banque : tableau de bord, carte par prêt, échéancier, simulateur (Val Sorbier et Hameau).
- Rendu : relief lisse (maille 10 m au village, détail par shader), neige bleutée, ombres suivant la caméra, matériaux
  procéduraux (bois, pierre, crépi), sapins en touffes.
- 38 tests, PARCOURS OK, DÉFILEMENT OK. Perf : Val Sorbier 181 appels / 488 k ; Hameau 2 ans 166 / 408 k.
- Restes : toucher un équipement n'ouvre pas de fiche ; panneau Bâtir haut ; page Banque ~260-340 appels (interface) ;
  pas d'ombre de contact ; objectifs pas encore adaptés au Hameau.

## Cycle C, agent « domaine » (12 déc. 2026, branche magnat-domaine) — docs/CYCLE_C_BRIEF.md
- Pistes refaites (render/ski_view.gd, deux modes) : couloir damé clair (velours et raccords de dameuse, traces de ski,
  bosses sur rouges/noires), bourrelet de bord bleuté, liseré fin de couleur, voile pastel très léger, piquets de
  balisage, panneau de départ, forêt dégagée le long des pistes. Plus de bandes de couleur.
- Remontées : gares aval/amont modelées (toit, poulie, quai), pylônes sur le relief, câbles en chaînette, sièges,
  cabines et perches animés ; skieurs modelés qui descendent en courbes.
- Phase 9 au Hameau : outil « Ski » dans Construire (ui/ski_mode.gd) : téléski 90 k€, télésiège 320 k€, télécabine
  900 k€ (gare aval puis gare amont, chantier 1-2 mois), puis pistes verte/bleue/rouge/noire tracées seules depuis la
  gare amont selon la pente. Effets : attractivité, clientèle (demande touristique), valeur des parcelles proches de la
  gare (jusqu'à +35 %), quartier de front de neige zoné à l'ouverture, forfaits et entretien au bilan mensuel.
- Sauvegarde : clé optionnelle `ski` dans `city` (absente = vieux téléski et sa verte).
- Tests : tests/test_ski.gd (4 tests, 42 au total) ; tools/ui_flow.gd étendu (télésiège + piste rouge par les boutons).
- Captures : /mnt/project-files/altitude/magnat/captures/cycleC/S_avant_* et S_apres_* ; outil tools/ski_capture.gd.

## Cycle D, agent « parcours » (12 déc. 2026, branche magnat-parcours) — docs/CYCLE_D_BRIEF.md
- Hameau : accueil en 3 cartes illustrées (« Achetez et louez », « Bâtissez la ville », « Faites venir skieurs et
  habitants »), puis parcours guidé de 9 étapes (studio, location, premier loyer, parcelle, chalet, zonage, mairie,
  piste, rang Village) suivi des rangs Commune et Station. Bandeau « ÉTAPE n / 9 · PRIME » avec un bouton qui ouvre
  directement la bonne fiche ou le bon outil (annonce la moins chère, page Location, outil Acheter avec la parcelle
  choisie, chalet ou mairie prêt à poser, piste déjà tracée) ; halo pulsé sur le bouton à toucher, anneau doré sur la
  parcelle à zoner ; prime à chaque étape (sim/game.gd : HAMEAU_GOALS, ui/guide.gd).
- Conseiller « Que faire maintenant ? » (toucher le bandeau) : 1 à 3 actions concrètes avec bouton.
- Bilan mensuel du Hameau en 4 lignes (locations nettes du crédit, chantiers, commune, habitants), détail sur demande.
- Fiches : action principale en tête (acheter au prix, louer ce bien, « voir le moins cher » d'un immeuble) ;
  étiquettes « À vendre » hors de portée masquées au Hameau, annonce du studio mise en avant à l'étape 1 ; annonces,
  rivaux et événements ne s'affichent plus en bandeau pendant le tutoriel (journal inchangé).
- Sauvegarde : clé optionnelle `guide`. Sans elle, un Hameau déjà lancé (plus de 20 jours, ou bien/parcelle acheté)
  saute le tutoriel et reprend aux rangs, sans prime rétroactive ; Val Sorbier garde ses objectifs.
- Tests : tests/test_guide.gd (3 tests, 53 au total) ; tools/ui_flow.gd joue le parcours complet par les boutons ;
  captures : tools/guide_capture.gd, préfixe G_ dans captures/cycleD/.
- Restes : l'étape Village dépend de la croissance (80 habitants) et peut prendre plusieurs mois ; le premier bilan
  de novembre est négatif (intersaison) malgré la mention « l'hiver rapporte bien plus ».

## Cycle D (12-13 déc. 2026, version 13 de la démo) — docs/CYCLE_D_BRIEF.md
- v12.1 : Hameau à 200 000 €, immeubles avec studios/T2 dès 90 k€, promoteurs qui bâtissent des immeubles ; aide unique
  aux parties commencées avant (drapeau hameau_v121).
- Parcours guidé du Hameau (ui/guide.gd, clé `guide`) : accueil en 3 cartes, 9 étapes à primes avec bouton d'action et
  halo, conseiller « Que faire maintenant ? », bilan en 4 lignes, annonces hors de portée masquées.
- Toucher une parcelle vide ouvre directement Acheter (ou Bâtir si elle est à vous) ; l'achat enchaîne sur Bâtir.
- Visuel : caméra 3/4 plus basse et proche, lumière de fin d'après-midi, abords des maisons, routes déneigées, fumées et
  piétons animés par le GPU (render/village_life.gd), chiens-assis, granges.
- 53 tests, PARCOURS OK, DÉFILEMENT OK. Perf : hameau 112 / 327 k ; hameau 2 ans 174 / 535 k ; Val Sorbier 177 / 516 k.
- Restes : pas de ciel dans la vue de départ, pas de montagnes lointaines, Val Sorbier sans les abords ni la vie du village.
