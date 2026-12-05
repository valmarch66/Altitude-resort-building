# Étape 10 — Autres stations et finitions (brief, 5 déc. 2026, 15 h 20 Madrid)

Valentin a demandé d'attaquer l'étape suivante en même temps que l'étape 9. Feuille de route annoncée : « d'autres stations ».
Règle permanente : progression conservée (ADR-005) — la station actuelle du joueur devient sa première station, intacte.

## Lot N — Groupe et carte des stations (agent « monde »)
- Carte du massif (écran portrait illustré, au style de la salle d'attente / affiche alpine) avec la station actuelle et 3 nouveaux sites à ouvrir.
- Ouverture d'un site : conditions (rang de la première station, argent du groupe), puis nouvelle partie sur ce site avec son propre emplacement de sauvegarde ; la carrière existante reste user://save.json.
- Trésorerie du groupe simple : virement entre stations, revenus cumulés, classement des stations.
- Accès depuis l'accueil (Continuer → dernière station jouée) et depuis le jeu (bouton Groupe).

## Lot O — Sites variés (agent « sites »)
- Générateur de relief paramétré (sim/world/heightfield.gd) pour 3 nouveaux sites aux caractères marqués, sans casser le site actuel (mêmes valeurs par défaut, test de non-régression) :
  · « Haute altitude » : village à 1 850 m, glacier au sommet (3 300 m), pentes raides, peu de forêt ;
  · « Village d'alpage » : village bas (1 100 m), versants doux et boisés, idéal familles ;
  · « Grand domaine relié » : deux vallées séparées par un col, liaison possible.
- Données de site (nom, altitudes, neige, clientèle) lues par le reste du jeu ; arrière-plans adaptés.

## Lot P — Finitions de l'étape 9 (agent « finition »)
- Barre de construction et HUD au thème alpine (ui/theme), pastilles et bandeaux cohérents.
- Lisières de forêt denses le long des pistes, atténuation des stries sur le haut de la montagne.
- QA web 390×844 de la v12 (chargement, accueil, tutoriel, météo, dameuses, motoneige, carrière conservée) et correctifs.
