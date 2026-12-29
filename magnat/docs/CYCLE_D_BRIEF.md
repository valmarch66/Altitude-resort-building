# Cycle D : gameplay compréhensible + visuel nettement meilleur (12 déc. 2026, 22 h 30)

Règles communes : docs/CYCLE_A_BRIEF.md et docs/STEP2_BRIEF.md (sauvegardes jamais perdues, clés optionnelles testées,
GDScript typé, sim pur, captures échelle 2 REGARDÉES, budget ≤ 200 appels / ≤ 550 k primitives sur la carte, commits avec
lignes d'attribution, pas de push, pas d'export, pas de sous-agents, `godot --headless --path . --import` d'abord, tests
(50) + tools/ui_flow.gd + tools/scroll_check.gd verts). Ne jamais modifier Altitude (on peut LIRE son code : sa caméra,
son tutoriel, son rendu sont la référence de qualité du porteur). Ne copier aucun autre jeu ni image.

Retours de Valentin sur la v12 (capture iPhone du Hameau, 22 h 20) : « Améliore le visu ! C'est nécessaire, et surtout on
ne comprend pas trop le mécanisme, réadapte le gameplay. » Il voulait aussi des immeubles et des studios (corrigé en
v12.1 : 200 000 € au départ, immeubles, studios dès 90 k€). Sur sa capture : vue très plongeante et lointaine, carte
vide et blanche, routes grises plates, gros toits blancs sans détail, étiquettes « À vendre » qui encombrent, objectif
« Achetez votre premier bien » sans indication de comment faire.

## Agent « parcours » — possède : sim/game.gd (objectifs, missions), sim/city.gd (objectifs du Hameau seulement),
## ui/guide.gd (nouveau), ui/hud.gd (bandeau d'objectif), ui/pages.gd, ui/pages_city.gd, ui/build_mode.gd, ui/markers.gd,
## scenes/main.gd (accueil), tools/ui_flow.gd, tests
1. Boucle de jeu claire dès l'ouverture du Hameau : écran d'accueil en 3 cartes illustrées (« Achetez et louez »,
   « Bâtissez la ville », « Faites venir skieurs et habitants ») puis un parcours guidé de 8 à 10 étapes propre au Hameau :
   acheter un studio (bouton qui ouvre directement l'annonce la moins chère), le louer, passer un mois et voir le loyer,
   acheter une parcelle, la zoner, bâtir un chalet, construire la mairie, tracer une piste, atteindre Village… Chaque
   étape montre une flèche ou un halo sur le bon bouton et une phrase courte ; récompense à la fin de chaque étape.
2. Un conseiller toujours accessible (« Que faire maintenant ? ») qui propose 1 à 3 actions concrètes selon la partie,
   avec un bouton qui y mène directement.
3. Carte lisible : regrouper les étiquettes (une seule par bâtiment, « 3 lots dès 90 k€ »), masquer celles hors de prix
   ou lointaines au dézoom, toucher un bâtiment ouvre une fiche avec ses actions principales en gros boutons.
4. Bilan mensuel du Hameau compréhensible (loyers, chantiers, budget commune, habitants gagnés) en 4 lignes max.
5. Tests et ui_flow sur le parcours guidé complet ; captures (préfixe G_ dans …/captures/cycleD/).

## Agent « visuel » — possède : render/* (tous), scenes/main.gd seulement le cadrage caméra de départ si besoin
## (coordonner : l'agent parcours modifie l'accueil de main.gd ; toi, seulement les réglages caméra), project.godot
1. Caméra : vue de départ plus basse et plus proche, en 3/4 (comme Altitude), cadrée sur le hameau et la montagne,
   avec un peu d'horizon et de ciel ; zoom et inclinaison qui gardent une belle vue.
2. Village vivant et riche : piétons, voitures garées, clôtures, tas de bois, jardins enneigés, chemins tracés dans la
   neige, lampadaires allumés, fumée des cheminées, fenêtres chaudes ; routes avec trottoirs, neige déblayée sur les bords,
   traces de pneus.
3. Bâtiments : toits enneigés détaillés (bords irréguliers, cheminées, lucarnes, chiens-assis), immeubles alpins
   reconnaissables (balcons bois sur chaque étage, soubassement pierre, toit à deux pans) nettement différents des chalets,
   fermes avec grange et bardage. Échelle cohérente.
4. Paysage : relief plus marqué autour du hameau (versants, combes, rochers), ciel et lumière de fin d'après-midi par
   défaut, brume de vallée, forêt dense et variée aux lisières, sans aucun aspect « pixel ».
5. Captures avant/après en échelle 2 ET 3 (390×844), REGARDÉES, préfixe W_ dans …/captures/cycleD/. Budget perf.
