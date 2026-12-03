# Étape 1 — Montagne et ambiance (brief commun aux agents)

Projet Godot 4.7.2, GDScript **typé partout** (warning untyped = erreur). Renderer **Compatibility** (OpenGL ES3/WebGL2) : pas de SSAO, SSR, brouillard volumétrique, compute. Cible : iPhone/Android milieu de gamme, 30 FPS, < 250 draw calls, < 400 k triangles visibles, < 600 Mo.
Lire d'abord : `CLAUDE.md`, `docs/decisions/`, `sim/world/heightfield.gd`, `scenes/main.gd`.

Direction artistique : low-poly doux et chaleureux, **premium** (pas idle game criard), village alpin, lumière dorée, neige moelleuse blanc chaud, ombres bleutées, forêts de sapins enneigés, crêtes rocheuses, sensation de vraie montagne avec verticalité. Le jeu se joue en **paysage**, caméra « maquette » orientable (angle 25–60°). Jeu original : ne copier aucun jeu existant.

Commandes (depuis /home/user/altitude, Godot = /home/user/tools/godot) :
- Tests : `$G --headless --script res://tests/run_tests.gd`
- Capture : `xvfb-run -a -s "-screen 0 1600x900x24" $G --script res://tools/capture.gd -- out/<nom>.png 20`
- Import après ajout de fichiers : `$G --headless --import`

Règles anti-conflit :
- Chaque agent ne modifie QUE les fichiers qu'il possède (liste dans sa mission). Besoin d'un changement ailleurs → le décrire dans son rapport, ne pas le faire.
- Ne pas committer : l'orchestrateur intègre et committe.
- `sim/` reste pur (RefCounted, pas de Node, aléatoire via SimRng, pas d'horloge).
- Captures dans `out/<agent>_*.png`. Regarder ses captures et itérer (3 à 5 itérations max).
- Rapport final ≤ 300 mots : fichiers modifiés, API publique, ce qui est vérifié (avec chemins de captures), limites, demandes à l'orchestrateur.
