# Phase 1 : la rue témoin

Scène à part (`scenes/street.tscn`, bouton « Rue témoin » de l'écran titre). Elle ne lit ni n'écrit aucune partie.
Style validé par Valentin le 28 déc. 2026, puis propagé à tout le jeu (voir `STATUS.md`, phase 2).

## Chaîne de fabrication
1. `tools/blender/make_textures.py <dossier de photos Poly Haven> <sortie>` : planches 4 × 3 matières (couleur, relief + rugosité).
2. `tools/blender/build_all.py [noms]` (Python avec `pip install bpy`) : modèles, occlusion cuite, écriture `assets/street/*.pkm`.
   Chaque triangle porte un emplacement (mur, poutre, volet...), pas une couleur.
3. `render/street/kit_mesh.gd` : lecture et peinture par palette. Un bâtiment = un maillage = un appel de dessin ; une même forme
   donne plusieurs façades (`StreetView.palette`, 3 styles × 4 variantes).

## Rendu (Compatibility)
- `alpine.gdshader` : toutes les matières du kit ; pièces visibles derrière les vitres sans géométrie (« interior mapping »),
  neige posée réglable, plaques de neige des toits qui montent et fondent, peinture auto, phares, enseignes.
- `street.gdshader` : chaussée, traces de pneus, bordure, pavés, congères. `mountain.gdshader`, `sky.gdshader`, `snowfall.gdshader`.
- `day_cycle.gd` : clés horaires (soleil, ambiance, ciel, brume), part de pièces allumées. Une seule lumière à ombres.
- Au plus 8 lampes par maillage dans ce moteur : le sol est découpé en tronçons de 28 m.

## Pièges rencontrés
- Positions des `.pkm` en entiers 16 bits (1/256 m) : pas plus de ±128 m avant mise à l'échelle, sinon le relief se replie.
- `Texture2DArray` importée : typer en `TextureLayered`, sinon la conversion donne `null` sans erreur.

## Vérifier
`xvfb-run -a -s "-screen 0 1200x2600x24" godot --audio-driver Dummy --path . --fixed-fps 60 --script res://tools/street_capture.gd -- <dossier> 7.6,12.5,16.4,20.5 [--ui] [--style=2] [--cover=0] [--fall=0.7]`

Coût mesuré : 60 à 113 appels de dessin, 540 à 770 000 triangles par image (ombres comprises), +3,8 Mo de téléchargement.
La fluidité sur un vrai iPhone reste à mesurer : compteur à l'écran, et baisse automatique de qualité sous 28 images/s pendant 4 s.
