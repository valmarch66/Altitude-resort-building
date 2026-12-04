# Statut — reprise de session

**Étape en cours : étape 5 « vraie ville station » (4 déc. 2026). Démo v8 publiée, en attente du retour de Valentin.**

Brief : `docs/STEP5_BRIEF.md`. Tests : 153 verts (main).

Fait et fusionné :
- Carte 2 880 m (241 × 12 m), trois secteurs, `fall_line` / `suggest_zone` / `suggest_run` (sim/world/heightfield.gd).
- Sauvegarde format 2, migration v1 → v2 sans perte (ADR-005, fixtures `tests/fixtures/save_v1.json`, `save_v2.json`).
- Pistes : routeur anti-tresse (`sim/ski/piste_router.gd`), jonctions, un départ = une piste, mise en avant d'une chaîne,
  étiquettes sans chevauchement (`render/ski/ski_overlay.gd`), zones spéciales Snowpark et Stade (`SkiArea.special_zones()`).
- Domaine : 4 secteurs achetables (`sim/world/domain.gd`), altitudes affichées (1 450 à 2 858 m), paliers 6 à 10 (rangs).
  Outils QA qui construisent hors du Front de neige : `ALTITUDE_DOMAIN=open`.
- Ville : route d'accès, rond-point, rues (`sim/village/road_network.gd`), parkings à emplacements, voitures (TrafficSim, MultiMesh),
  4 quartiers avec conseil de placement ; panneau Village compact en portrait.
- Événements et météo (`sim/resort/events.gd`) proposés au bilan du soir ; bandeau du jour J.

Limites connues :
- Pas de QA indépendante complète de la v8 (tests + test de fumée web seulement).
- Fluidité réelle sur iPhone non mesurée (~300-380 k triangles en vue station).
- Équilibrage des prix des secteurs et paliers 6-10 non joué.
- Neige mauve à 8 h (lumière du matin), plaine vide entre village et bord de carte.

Prochaine action : retour de Valentin sur la v8, puis QA indépendante et passe premium.
