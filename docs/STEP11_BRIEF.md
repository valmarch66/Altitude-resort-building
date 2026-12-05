# Étape 11 — « Station vivante et immersive » (brief, 5 déc. 2026, 23 h Madrid)

Demande de Valentin (5 déc., 22 h 51) : il a vu les publicités d'un jeu concurrent et aime ses fonctionnalités
et son rendu. Il veut qu'on s'en inspire un peu, puis qu'on crée la suite, avec une station vraiment
immersive « comme SimCity ».

**Règle ferme : on reprend des mécaniques de genre, jamais son apparence.** Pas de nom, de logo, de style
cartoon, de typographie, de couleurs d'interface, de mains-pointeurs, ni de mise en page de ce jeu
(voir la mémoire du projet). Notre identité reste celle de docs/ART_BIBLE.md : réaliste, alpin premium,
bois, crème et laiton, police Caladea.
Règle permanente : la progression du joueur est conservée (ADR-005) et toute nouvelle donnée de sauvegarde
est optionnelle, avec une valeur par défaut.

## Mécaniques retenues (idées de genre, réalisées à notre façon)
1. Prendre une remontée « avec ses clients » : une caméra embarquée sur un siège ou une cabine.
2. Des files d'attente visibles aux gares (couloirs, skieurs qui patientent, temps d'attente affiché).
3. Le vent ferme ou ralentit les remontées, avec un choix « Lent » ou « Normal » sur la fiche.
4. Le confort des clients : distance aux toilettes et à la restauration affichée sur la fiche d'une remontée.
5. « Nouvelle piste depuis le sommet » : un raccourci direct depuis la fiche d'une remontée.
6. Le damage du soir comme mini-activité : on choisit les pistes à damer, ce qui améliore leur qualité.
7. Un village de nuit vivant : fenêtres et lampadaires allumés, feux d'artifice lors des événements.
8. Les gains par minute affichés pour chaque station du groupe.

## Lot Q — Remontées vivantes (agent « remontees »)
- Une file d'attente simulée par gare (`sim/` pur) : longueur, temps d'attente et clients qui abandonnent
  au-delà d'un seuil, ce qui pèse sur la satisfaction. Rendu : chicane de barrières et skieurs en file
  (MultiMesh), plus une pastille « 6 min » sur la gare.
- Le vent est tiré par la météo (ResortEvents). Au-delà d'une vitesse par type de remontée : « Lent »
  divise le débit par deux, « Normal » fait courir un risque d'arrêt, et le seuil de fermeture ferme la
  remontée. C'est affiché sur la fiche (`ui/lift_sheet.gd`) dans notre style.
- La fiche affiche aussi le confort (distance aux toilettes et à la restauration, de « Proche » à « Loin »)
  et un bouton « Nouvelle piste depuis le sommet » qui ouvre le tracé à la gare amont.
- Des tests sim pour la file, le vent et le confort.

## Lot R — Immersion « monte avec tes clients » et vie du village (agent « immersion »)
- Le bouton « Monter » sur la fiche d'une remontée lance une caméra embarquée sur un siège ou une cabine
  qui suit le câble. On voit les pylônes défiler, la station et les pistes en dessous. Le skieur voisin
  est visible pour un télésiège. Toucher l'écran ou le bouton Retour revient à la vue normale. Le rendu
  et la caméra ne doivent jamais écrire dans la simulation.
- Des piétons dans les rues du village (MultiMesh, trajets entre hébergements, commerces et front de neige).
  La nuit : fenêtres éclairées, lampadaires et halos chauds.
- Un feu d'artifice lors des événements du soir (particules légères, compatibles avec le renderer
  Compatibility).
- Budget : la vue station reste sous ~352 k triangles et 144 appels de dessin.

## Lot S — Damage et groupe (agent « damage »)
- Chaque piste a une qualité de neige (sim) qui baisse avec le passage et monte avec le damage. Au bilan
  du soir, le joueur choisit les pistes à damer selon le nombre de dameuses (bâtiment existant), pour un
  coût. Les dameuses de `render/life/groomer_view.gd` suivent ces pistes. La qualité influence la
  satisfaction et l'attrait des pistes.
- Sur la Carte du massif, chaque station affiche ses gains par minute (moyenne des derniers jours), et
  le groupe affiche son total.
- Des tests sim.

## Ordre
Q, R et S partent en parallèle du même main (3 agents au maximum). Chacun travaille dans son worktree,
fusionne main avant son rapport, lance `--import` puis les tests, et envoie un rapport court
avec ses captures.
