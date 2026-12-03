# Étape 2 — Pistes et remontées (brief commun aux agents)

Projet Godot 4.7.2, GDScript **typé partout** (warning untyped = erreur). Renderer **Compatibility** (OpenGL ES3/WebGL2) : pas de SSAO, SSR, compute. Cible : iPhone/Android milieu de gamme, 30 FPS. Budget global : < 250 draw calls, < 400 k primitives (ombres comprises), aujourd'hui 155–163 draw calls et 215–314 k primitives sans pistes ni remontées. Joué en **paysage**, souvent sur iPhone (écran 844 × 390 points) : cibles tactiles ≥ 44 pt.

Lire d'abord : `CLAUDE.md`, `docs/decisions/` (ADR-002, ADR-004), `docs/STEP1_BRIEF.md` (direction artistique, commandes, règles anti-conflit : elles s'appliquent toutes), `sim/ski/*.gd` (simulation déjà écrite et testée), `scenes/main.gd`, et le fichier de contrat de ta vue.

Objectif joueur de l'étape : depuis le bouton « Pistes », tracer une piste en touchant la montagne point par point ; depuis « Remontées », poser un téléski ou un télésiège en touchant le départ puis l'arrivée. On voit un aperçu en direct (difficulté, longueur, coût, erreurs en français clair), on valide ou on annule. Les remontées tournent (perches, sièges animés, petits skieurs dessus). Ça doit être évident sans tutoriel, et beau.

Simulation (`sim/ski/`, ne pas modifier ; besoin d'un changement → le demander dans le rapport) :
- `Piste.create(hf, waypoints_xz)` → `path` (Vector3 tous les 10 m sur le relief), `length`, `drop`, `max_slope_pct`, `difficulty` (Piste.Difficulty GREEN/BLUE/RED/BLACK), `errors` (messages FR), `is_valid()`, `cost()`, `start()`, `finish()`, `Piste.WIDTH` = 28 m.
- `Lift.create(hf, Lift.Kind.TBAR|CHAIR, bas_xz, haut_xz)` → `bottom`, `top`, `pylons` (pieds sur le relief), `cable` (accroches : gare aval, pylônes, gare amont), `spec()` (dont `cable_h`, `speed` m/s, `spacing` entre agrès), `point_on_cable(t)`, `cable_length()`, `carrier_count()`, `errors`, `cost()`.
- `SkiArea.new(hf)` : `add_piste`, `add_lift`, `remove(id)`, `snap_point(xz)` (aimantation sur les gares, rayon 45 m), signaux `piste_added`, `lift_added`, `piste_removed`, `lift_removed`.

Repères du relief (`Heightfield(161, 12.0, 7)`, carte de 1 920 m) : combe skiable au centre, axe `Heightfield.combe_axis_u(v) * 1920` en x pour z = v × 1920 ; pied de combe v ≈ 0.80 (village juste devant, v ≈ 0.86–0.94), haut v ≈ 0.14. Bas de combe doux (pistes vertes), haut raide (noires). Exemple valide : téléski de v = 0.80 à v = 0.64 ; télésiège de v = 0.80 à v = 0.30.

Contrats de vues (signatures figées, fichiers provisoires déjà présents) : `render/lifts/lift_view.gd` (LiftView) et `render/pistes/piste_view.gd` (PisteView). Lis l'en-tête de ces fichiers.

Temps du jeu : `time_scale` (0 = pause, 1, 2, 3). Animation en `_process(delta * time_scale)`.

Rapport final ≤ 300 mots : fichiers modifiés, API publique, ce qui est vérifié (chemins des captures), mesures de perf (draw calls, primitives) quand tu en fais, limites, demandes à l'orchestrateur.
