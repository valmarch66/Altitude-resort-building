# ADR-004 — Le relief ne projette pas d'ombre portée

Date : 2026-12-03 · Statut : accepté

## Contexte
Avec le renderer Compatibility (ADR-002), le relief (2 × 51 200 triangles, mailles de 12 m) projetait
des ombres en dents de scie sur lui-même : la carte d'ombre n'a pas assez de résolution pour 2 km de
terrain, et les arêtes de la grille se voyaient sur les crêtes. Le coût en primitives était aussi
trop élevé pour un mobile (jusqu'à 780 k primitives dans la vue village, budget 400 k).

## Décision
- Le terrain jouable et le décor lointain ne projettent pas d'ombre (`cast_shadow = OFF`). Ils en reçoivent.
- Le modelé du relief vient de l'éclairage directionnel latéral (soleil rasant, voir `render/atmosphere.gd`)
  et des couleurs par sommet.
- Ombres : 2 cascades, distance max 700 m. Seuls les arbres détaillés (proches), les chalets et les rochers
  projettent une ombre ; les arbres simplifiés (lointains) n'en projettent pas.

## Conséquences
- Mesuré après changement : 215 k / 226 k / 314 k primitives (vues loin / proche / village), 155 à 163 appels de dessin.
- Pas d'ombre d'un sommet sur la vallée en fin de journée. À réévaluer si un appareil cible le permet
  (option « qualité haute » plus tard).
