# Statut — reprise de session

**Étape en cours : 1 — montagne et ambiance premium (2026-12-03), en attente de validation de Valentin**

Étape 0 validée sur iPhone par Valentin le 2026-12-03.

Fait et vérifié (étape 1) :
- Relief du vertical slice (161 × 12 m) : sommet 1 070 m, combe skiable de 600 m de dénivelé, village plat 250 × 150 m.
- Décor lointain raccordé, forêt (≈ 2 900 sapins, LOD), rochers, village de chalets avec fenêtres allumées au crépuscule.
- Atmosphère : heure de la journée 8 h → 18 h 30 (soleil, ciel, brouillard), neige qui tombe.
- Caméra tactile : inertie, pincer pour zoomer et tourner, double tap, limites élastiques, jamais sous le relief ni derrière.
- HUD premium (argent, horloge, étoiles, vitesses, outils), mode compact en 844 × 390, panneau perf (F3 ou appui long sur l'argent).
- Tests : 19/19 ; le lanceur compte désormais un test qui plante comme un échec.
- Contrôle qualité indépendant : 0 bloquant ; les 8 points importants sont corrigés sauf le temps de démarrage.
- Perf (llvmpipe, 1600 × 900) : 155 à 163 appels de dessin, 215 k à 314 k primitives (budget 400 k). ADR-004.

Limites connues :
- Démarrage ≈ 2 s sur PC sans écran de chargement (génération du monde) : à traiter à l'étape 2.
- Vue d'ensemble : grands champs de neige vides (la combe est réservée aux pistes de l'étape 2), crêtes un peu en escalier.

Prochaine action : validation de Valentin sur la démo web, puis étape 2 (tracer des pistes, téléski et télésiège animés).
