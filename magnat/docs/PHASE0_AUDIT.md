# Phase 0 : audit technique (28 déc. 2026)

Version présentée à Valentin : https://claude.ai/artifact/QDeRP22nk3Uom7AVwU8rNL
Cahier des charges : « MASTER GUIDELINES » (14 parties) du 28 déc. 2026. Le Hameau devient le mode principal.

## Vérifié ce jour (commit 03d6d97)
- 53 tests sur 53, `ui_flow.gd` PARCOURS OK, `scroll_check.gd` DÉFILEMENT OK, export web OK (≈ 14,8 Mo à télécharger).
- Hors de `magnat/`, la branche ne change que `.gitignore` et `docs/PROMPT_MAGNAT.md` : Altitude est intact.
- `magnat/` n'est PAS dans `main` : il ne vit que sur les branches de fil.
- Simulation : 4 ans en 2,3 s, pire jour 18,5 ms, sauvegarde ≈ 324 ko.
- Rendu : 37 à 177 appels, 330 à 550 k triangles ; sapins à 200 triangles pièce = environ la moitié des triangles.
  Montage de la scène d'un Hameau de 2 ans : 2,1 s sur le conteneur. Fluidité sur iPhone réel : non mesurée.

## Défauts mesurés
1. Construire multiplie la mise (coût hors terrain → valeur livrée) : chalet 260 k → 1 137 k ; immeuble 720 k → 2 009 k ;
   commerce 210 k → 367 k ; garages 85 k → 187 k ; parking 150 k → 187 k. Joueur auto : 9,2 et 13,7 M€ en 4 ans (graines 13 et 11).
2. `City.start_build` ne vérifie pas la capacité d'emprunt (contrairement à `Game.quote`) : 8 immeubles lancés avec 2 M€
   donnent 28 160 €/mois d'échéances pour 5 200 € de revenus, et 10,1 M€ de patrimoine deux mois plus tard.
3. La dette d'un chantier est absente de `total_debt()` et de `net_worth()` jusqu'à la livraison.
4. Sauvegarde : si `from_dict` échoue, `main._launch` crée une partie neuve puis l'écrit par-dessus l'ancienne. Aucune copie de secours.
5. Glyphe absent de la police : ◆ s'affiche en carré « 25C6 » sur le web (`ui/kit.gd`, `scenes/main.gd`).
6. Texte gras moucheté (`variation_embolden` sur police MSDF, `ui/kit.gd`).
7. Rayures d'ombre sur la neige de près ; soleil fixe, aucune lumière ponctuelle, aucune texture ni modèle importé.
8. Val Sorbier : programmes (permis, vente sur plan) réservés aux terrains de `Game` ; `City` les contourne (`plot_owner = -1`).

## Chaîne d'assets
- `pip install bpy` (Blender 5.3.1, Python 3.13) fonctionne dans le conteneur : cuisson d'occlusion 1024 px en 4,9 s, export .glb OK.
- Poly Haven et Kenney : CC0 (pages de licence lues). Les sites d'assets sont bloqués par le réseau par défaut.

## Règles pour la suite
- Rue témoin = scène séparée, aucun système existant modifié, validation de Valentin avant propagation.
- Corriger l'économie en montant les coûts plutôt qu'en baissant la valeur des biens déjà acquis (progression conservée).
- Une ligne par asset externe dans `docs/ASSETS_LICENCES.md` (source, auteur, licence, date).
