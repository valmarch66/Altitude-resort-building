# Statut — reprise de session

**Étape en cours : 2 — pistes et remontées (2026-12-03), en attente de validation de Valentin**

Étapes 0 et 1 validées par Valentin le 2026-12-03. Bible graphique : docs/ART_BIBLE.md (document maître en lien).

Fait et vérifié (étape 2) :
- Simulation `sim/ski/` : Piste (tracé sur le relief, difficulté par la pente, virages, recoupement), Lift (téléski, télésiège,
  pylônes placés selon le relief, câble cohérent avec les poulies), SkiArea (règles d'emprise : village, gares, écart entre lignes ;
  points d'accès sur le côté des gares ; sauvegarde/rechargement sans collision d'id).
- Vues : PisteView (ruban damé, jalons, panneaux), LiftView (gares surélevées si besoin, pylônes, câble, agrès et skieurs animés).
- Outils tactiles : BuildController + BuildBar (aperçu en direct, coût, erreurs en français, annuler, aimantation).
- Écran de chargement par étapes. Lumière de midi plus contrastée.
- Tests : 45/45. Contrôle qualité indépendant : 1 bloquant (point touché faux sur la pente) et 4 importants, tous corrigés.
- Perf (2 remontées + 3 pistes) : 168–194 draw calls, 233 k–345 k primitives ; cas lourd (3 télésièges + 6 pistes) 232 / 392 k.
- Station de démo reproductible : `tools/demo_resort.gd`.

Limites connues :
- Pas encore de skieurs sur les pistes, ni de bâtiments de service, ni d'économie (étape 3).
- Le cas très chargé frôle le budget de primitives : réduire la densité de skieurs sur les longues lignes.
- Supprimer une piste ne fait pas repousser la forêt.

Prochaine action : validation de Valentin sur la démo web, puis étape 3 (skieurs, bâtiments, économie) selon la bible graphique.
