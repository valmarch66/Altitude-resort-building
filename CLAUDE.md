# Altitude : Resort Builder — règles de travail

Tycoon mobile premium de station de ski (iOS d'abord, Android, PC plus tard). Porteur : Valentin (francophone, non-développeur).
Langue du code : identifiants en anglais, commentaires et docs en français.

## À lire en début de session
1. `docs/STATUS.md` (où on en est, prochaine action exacte)
2. `docs/ROADMAP.md`, `docs/SCOPE.md`
3. `docs/decisions/` (ADR) avant tout changement structurant

## Outils (dans le conteneur cloud)
- Godot 4.7.2 : `/home/user/tools/godot` (à re-télécharger si le conteneur est neuf : voir `docs/TESTING.md`)
- Tests : `godot --headless --script res://tests/run_tests.gd` (code de sortie ≠ 0 si échec)
- Capture : `xvfb-run -a -s "-screen 0 1600x900x24" godot --script res://tools/capture.gd -- out/x.png 20`
- Export web : `godot --headless --export-release "Web" build/web/index.html && python3 tools/pack_web.py build/web`

## Règles
- `sim/` = simulation pure (RefCounted, aucun Node, aucune horloge réelle, aléatoire via `SimRng`). Ne dépend jamais de `render/` ni `ui/`.
- `render/` lit la simulation, ne l'écrit jamais.
- GDScript **typé partout** (avertissement `untyped_declaration` en erreur). API Godot 4 uniquement, jamais Godot 3.
- Renderer : **Compatibility** partout (ADR-002).
- Une étape n'est « finie » que si : tests verts, capture/vidéo fournie, docs à jour, validation de Valentin.
- Ne jamais annoncer comme fait ce qui n'a pas été exécuté et vérifié.
