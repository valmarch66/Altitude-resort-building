# Registre des ressources externes

Règle : rien n'entre dans le jeu sans licence lue, usage commercial permis, poids et rendu vérifiés. Budget : 0 à 100 €. Dépensé : 0 €.

| Ressource | Où | Source | Licence | Usage commercial | Attribution |
|---|---|---|---|---|---|
| Matières de la rue témoin (`assets/street/mat_*.webp`) : painted_plaster_wall, weathered_plank_siding, rough_wood, stone_wall_04, roof_slates_02, grey_roof_tiles_02, snow_02, snow_01, clean_asphalt, cobblestone_pavement, wood_shutter | retaillées, uniformisées et assemblées par `tools/blender/make_textures.py` | polyhaven.com | CC0 | oui | non exigée |
| Roche des sommets (`assets/street/rock.webp`) : rock_face_03, cliff_side, marble_cliff_02 | réduites à leur contraste par `tools/blender/make_rock.py` | polyhaven.com | CC0 | oui | non exigée |
| Open Sans Bold (`ui/theme/fonts/OpenSans-Bold.woff2`) | interface, textes en gras | paquet @fontsource/open-sans | SIL Open Font License 1.1 | oui (ne pas vendre la police seule) | garder la notice de licence (`OpenSans-LICENSE.txt`) |
| Caladea Bold (`ui/theme/fonts/Caladea-Bold.ttf`) | titres | github.com/huertatipografica/Caladea (indiqué dans la police) | SIL Open Font License 1.1 (lue dans la police) | oui (ne pas vendre la police seule) | garder la notice de licence (`Caladea-LICENSE.txt`) |

Tous les modèles 3D de la rue témoin et du Hameau (bâtiments, équipements publics, véhicules, arbres, passants, mobilier, montagnes) sont **créés pour ce jeu** par les
scripts de `tools/blender/` : aucun modèle acheté ni téléchargé. Les véhicules ne reproduisent aucune marque.
Blender (module Python `bpy`) sert à fabriquer les fichiers ; il n'est pas embarqué dans le jeu.

- `assets/hero/*.webp` (accueil) : images rendues dans Blender à partir des modèles du jeu (`tools/blender/accueil.py`), création propre, aucun asset externe.
- `web/titre.woff2` : sous-ensemble de la police Caladea Bold déjà utilisée par le jeu (même licence).
- `assets/people/*.webp` (30 visages : candidats, concurrents, habitants, champions, commissaire-priseuse) et `assets/auction/*.webp` (salle des ventes) : images **générées par IA** sur notre machine avec Z-Image-Turbo (Tongyi-MAI, licence Apache 2.0 lue dans la fiche du modèle ; usage commercial permis, attribution non exigée pour les images), descriptions et réglages dans `tools/portraits/ia/`. Personnages inventés, aucune personne réelle ni personnage existant demandé. Coût : 0 €. Le modèle n'est pas embarqué dans le jeu. À déclarer comme contenu généré par IA si un magasin le demande.
- `assets/street/skieur*`, `surf*` : créations propres (`skieurs.py`), aucun asset externe.
- `assets/street/vide.png` : création propre, aucun asset externe.
- `assets/street/pub_{sherpa,palais,belvedere,palace}`, `cabine*`, `assets/hero/*`, `assets/firms/{sherpa,palais,belvedere,palace}.webp`, textures de piste : créations propres (Blender, scripts du dépôt), aucun asset externe. « Sherpa » est une enseigne existante : autorisation ou autre nom avant sortie.
- `assets/street/pub_{scierie,menuiserie,btp,hydro,fromagerie,brasserie,cars,blanchisserie}*` (`tools/blender/entreprises.py`) et `assets/firms/*.webp` (vues prises dans le jeu) : créations propres, aucun asset externe.
- `assets/street/pub_casino*` (`tools/blender/casino.py`) et `assets/firms/casino.webp` (vue prise dans le jeu) : créations propres, aucun asset externe.
- `assets/region/carte.webp` (carte de la région) : maquette rendue dans Blender avec les modèles du jeu (`tools/blender/region.py`), création propre, aucun asset externe.
- `assets/street/{sol,val,forge,bois,cime}_*.pkm` (`tools/blender/villages.py`) et `melezes*.webp` (`tools/blender/sapin_vues.py`, option `meleze`) : créations propres, aucun asset externe.
- `assets/street/sapins*.webp` (`tools/blender/sapin_vues.py`, `tools/make_firs.py`), `neige.webp` (`tools/make_snow.py`), `noise.png` et modèles `*_x.pkm` (`tools/make_far.py`) : créations propres, aucun asset externe.
- `assets/story/*.webp` (dix illustrations) et `assets/people/odette*.webp` (trois portraits) : images **générées par IA** sur notre machine avec Z-Image-Turbo (Apache 2.0, mêmes conditions que les portraits ci-dessus), descriptions dans `tools/portraits/ia/scenes_liste.py`. Personnages inventés. Coût : 0 €.
- `assets/street/{siege*,pylone*,gare_t*,file_ts,cabane,canon,lance,jalon,dameuse,motoneige}*.pkm` (`tools/blender/remontees.py`) et `signaux.webp` (`tools/make_signs.py`) : créations propres, aucun asset externe, aucune marque reproduite.
- Depuis le 1er janv. 2027, `assets/people/`, `assets/story/`, `assets/auction/` et `assets/domaines/*.webp` viennent toutes des descriptions de `tools/portraits/ia/style.py`, générées sur notre machine avec Z-Image-Turbo (Apache 2.0, mêmes conditions). Personnages et lieux inventés, aucun artiste ni studio nommé. Coût : 0 €.
- `assets/biens/*.webp` (66 vues des bâtiments) : captures de nos propres modèles 3D (`tools/thumbs.gd`). Coût : 0 €.
- `ui/theme/fonts/Jost-*.ttf` et `web/titre.woff2` : police Jost (2020, The Jost Project Authors), licence SIL OFL 1.1, texte dans `ui/theme/fonts/Jost-LICENSE.txt`, source https://github.com/google/fonts/tree/main/ofl/jost. Sous-ensemble latin, graisses 400 et 600. Coût : 0 €.
- Depuis le 2 janv. 2027, toutes les illustrations (personnages, histoire, ventes, domaines, accueil) suivent la nouvelle description de `tools/portraits/ia/style.py` (même outil, mêmes conditions). L'image de référence envoyée par Valentin n'est pas intégrée au jeu : elle a seulement servi de modèle d'ambiance.
