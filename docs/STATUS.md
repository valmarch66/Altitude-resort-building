# Statut — reprise de session

**Étape en cours : nuit du 3 au 4 décembre 2026 — portrait, village, vie de la station, gameplay guidé. En attente du retour de Valentin.**

Étapes 0 et 1 validées. Étape 2 jugée « Top » par Valentin (3 déc. 23 h), avec ces demandes : PORTRAIT, caméra moins rapide,
problèmes visuels, « un poil moins simulation » et plus de gameplay au début, village constructible.

Fait et vérifié cette nuit (tests : 106+, QA indépendant en deux passes) :
- Portrait (720x1280 de base), HUD sur 2 lignes sans chevauchement (390x844, 430x932, 375x667), outils en barre basse.
- Caméra adoucie, dégagement du relief (plus de grosses facettes devant), filtre de l'écho souris du tactile sur le web.
- Village constructible : `sim/village/` (6 types × 3 niveaux, emprises, verrous), `render/buildings/` (kit modulaire, repères lointains).
- Vie de la station : `sim/resort/` (horloge 8 h–17 h 30, ~6 min réelles à ×1 ; économie ; skieurs par niveau ; satisfaction et plaintes),
  `render/skiers/SkierView` (MultiMesh, ≤ 3 draw calls).
- Intégration : outil Village (cartes, fantôme, tourner), fiche de bâtiment (amélioration), Démolir (remboursement 50 %),
  tracé de piste au doigt, textes « +N », agrès des remontées liés à la simulation. Bouton Routes masqué (`Hud.SHOW_ROADS`).
- Progression : `sim/progression/` (5 paliers ; étoiles = paliers terminés ; déblocages : télésiège, niveaux 2/3, école, prix),
  tutoriel 7 étapes, panneau Objectifs, bandeaux de récompense en file, bilan du soir avec réglage du prix.
- Sauvegarde automatique `user://save.json` (`ALTITUDE_SAVE=off` pour les outils), « Nouvelle partie… ».
- Lumière de la journée refaite (midi lisible, nuit bleue), relief adouci, draw calls de l'interface divisés par 3.
- Argent de départ : 40 000.

Limites connues :
- Fluidité réelle sur iPhone non mesurée (le conteneur rend en logiciel).
- Forêt qui ne repousse pas après démolition ; marche des piétons en ligne droite.
- Relief : petites marches résiduelles sur certaines crêtes.

Outils QA : `tools/qa_play.gd`, `tools/qa_tuto.gd`, `tools/qa_drive.js` / `qa_drive.sh` (pilote Playwright de l'export web).

Prochaine action : retour de Valentin sur la démo web (même lien), puis priorités suivantes (routes, été, sons, polish).
