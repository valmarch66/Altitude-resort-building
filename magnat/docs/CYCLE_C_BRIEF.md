# Cycle C : un domaine skiable magnifique + habitants et économie urbaine (12 déc. 2026, 17 h 30)

Règles communes : docs/CYCLE_A_BRIEF.md et docs/STEP2_BRIEF.md (sauvegardes jamais perdues, clés optionnelles testées,
GDScript typé, sim pur, captures échelle 2 REGARDÉES, budget ≤ 200 appels / ≤ 550 k primitives sur la carte, commits
avec lignes d'attribution, pas de push, pas d'export, pas de sous-agents, `godot --headless --path . --import` d'abord,
38 tests + tools/ui_flow.gd + tools/scroll_check.gd verts). Ne jamais MODIFIER Altitude (racine du dépôt), mais on peut
LIRE son code (render/pistes, render/lifts, render/skiers, render/ski, render/domain…) et en reprendre les techniques :
c'est le jeu du même porteur, qu'il cite comme référence de qualité. Ne copier aucun autre jeu ni image.

Demande de Valentin (12 déc., 17 h 20) : « fais en sorte que la station de ski soit belle, c'est super moche les
pistes », et continuer les étapes (feuille de route docs/AUDIT_ROADMAP.md : phase 4 habitants, phase 9 domaine).

## Agent « domaine » — possède : render/ski_view.gd (nouveau), render/station_view.gd (seulement pistes, remontées,
## skieurs : déplacer ce code dans ski_view.gd), sim/ski.gd (nouveau), ui/ski_mode.gd (nouveau, ou outil dans
## ui/build_mode.gd en coordination minimale), tests/test_ski.gd, tools/ui_flow.gd (ajout en fin)
1. Pistes belles et crédibles, dans les deux modes : couloir damé large aux bords doux (neige plus lisse et brillante,
   stries de dameuse discrètes), lisière de forêt dégagée le long des pistes, piquets de balisage colorés (vert, bleu,
   rouge, noir) sur les bords, panneau de départ, bosses et tracés de skieurs ; plus jamais de simples traits de couleur.
   La couleur de la piste se lit par les piquets et un liseré discret, pas par une bande criarde.
2. Remontées soignées : gares aval et amont modelées (toit, poulie, quai), pylônes réguliers suivant le relief, câbles
   en chaînette, sièges/cabines animés, téléski avec perches. Skieurs mieux modelés et animés (descente en courbes,
   file aux gares).
3. Phase 9 dans le Hameau : le joueur peut construire le domaine (téléski, télésiège, télécabine : toucher la gare aval
   puis la gare amont, coût et durée 1-2 mois) et tracer des pistes depuis une gare amont en choisissant la couleur
   (tracé automatique selon la pente). Effets : touristes, attractivité, valeur des parcelles proches du front de neige
   (une nouvelle remontée fait émerger un quartier). Sauvegarde : clé optionnelle `ski` dans la ville.
4. Tests, ui_flow, captures avant/après (préfixe S_ dans /mnt/project-files/altitude/magnat/captures/cycleC/), y compris
   vue rapprochée d'une piste et d'une gare.

## Agent « habitants » (phase 4) — possède : sim/population.gd (nouveau), sim/city.gd (ajouts minimes pour brancher la
## population), ui/pages_city.gd, ui/hud.gd (barre du haut : population), ui/markers.gd (calques), tests/test_population.gd
1. Population agrégée par parcelle/quartier (pas d'agents individuels) avec 6 profils : résidents permanents, familles,
   jeunes actifs, saisonniers, touristes, clientèle premium (+ propriétaires de résidences secondaires). Chacun a un
   budget, des besoins (logement selon standing et loyer, emploi, école, santé, commerces, transports, loisirs) et une
   satisfaction.
2. Emplois : commerces, hôtels, équipements, remontées créent des emplois ; chômage ou pénurie de main-d'œuvre
   influencent l'arrivée ou le départ des habitants et la demande de logements (saisonniers à loger !).
3. Demande immobilière par profil et par standing (bas, moyen, haut de gamme), qui fixe loyers, vacance et prix par
   quartier ; saisonnalité (hiver/été/intersaison). Remplace les barres simples H/C/T par des indicateurs lisibles.
4. Interface : fiche « Habitants » (profils, besoins non couverts avec conseils concrets : « 40 saisonniers sans
   logement : construisez une résidence pour saisonniers »), calque carte « Satisfaction » et « Demande ».
5. Tests (équilibre, migration, sauvegarde ancienne), captures (préfixe H_ dans …/captures/cycleC/).
