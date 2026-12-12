# Cycle B : infrastructures, banque lisible, rendu premium (12 déc. 2026, après-midi)

Règles communes : voir docs/CYCLE_A_BRIEF.md et docs/STEP2_BRIEF.md (sauvegardes jamais perdues, clés optionnelles,
GDScript typé, sim pur, captures échelle 2 REGARDÉES, budget ≤ 200 appels / ≤ 550 k primitives, commits avec les lignes
d'attribution, pas de push, pas d'export, pas de sous-agents, `godot --headless --path . --import` dans un worktree neuf,
tests + tools/ui_flow.gd + tools/scroll_check.gd verts). Ne jamais toucher Altitude. Ne copier aucun jeu ni image.

Demande de Valentin (12 déc., 15 h 40) : « constructions de 1 à 2 mois selon le projet » (fait : chalet 40 j, immeuble
50 j, résidence 55 j, hôtel 60 j, commerce 35 j...), « meilleure vision de la banque sur les emprunts », « visuels encore
trop pixels, jeu Game Boy : je veux un vrai jeu de simulation premium », « construire routes, transports, mairie et toutes
les infrastructures de base, toujours super design ». Déjà fait : MSAA 2× activé sur le web.

## Agent « infrastructures » — possède : sim/city.gd, ui/build_mode.gd, ui/pages_city.gd, render/civic_mesh.gd (nouveau),
## render/station_view.gd (seulement l'ajout des équipements, des arrêts et bus, et les routes), tests/test_city.gd, tools/ui_flow.gd
1. Équipements publics constructibles dans le Hameau, chacun avec coût, durée (1-2 mois), entretien mensuel, rayon
   d'effet et effet réel sur la simulation : mairie (obligatoire pour passer Village, débloque permis et subventions),
   école, poste, centre médical, caserne de pompiers, office de tourisme, parc/jardin, salle des fêtes, déchetterie,
   gare routière. Effets : valeur du foncier et des loyers autour, demande (habitants, touristes, commerces), conditions
   des rangs (Village : mairie ; Commune : école + médical ; Station : office de tourisme + gare routière...).
   Recettes : la commune reverse une part de taxe foncière et des subventions au joueur selon les équipements ; tout
   doit rester lisible (une fiche « Commune » avec budget, couverture des services, prochain rang).
2. Routes : deux gabarits (rue, avenue plus large et plus chère qui augmente la valeur), virages et carrefours
   propres, trottoirs et bordures.
3. Transports : tracer une ligne de navette (toucher les arrêts successifs sur les routes), bus visibles qui circulent
   et marquent l'arrêt ; une ligne desservant une parcelle augmente sa demande et sa valeur ; coût d'exploitation.
4. Rendu de chaque équipement soigné et reconnaissable (mairie avec horloge et drapeau, école avec cour, etc.), formes
   douces, cohérent avec chalet.gd et props.gd (réutiliser leurs fonctions). Catalogue « Bâtir » en catégories
   (Logement, Commerce, Services publics, Transports, Loisirs) lisible au doigt.
5. Tests pour chaque effet, ui_flow étendu (mairie, ligne de bus), captures (préfixe V_ dans
   /mnt/project-files/altitude/magnat/captures/cycleB/).

## Agent « premium » — possède : ui/pages.gd (page Banque et ses sous-pages), ui/chart.gd, ui/kit.gd, ui/theme.gd,
## ui/hud.gd (hors défilement), render/terrain.gd, render/mesh_kit.gd, render/chalet.gd, render/building_mesh.gd,
## render/props.gd, render/extra_mesh.gd, render/station_view.gd (seulement lumière, ciel, relief, matériaux, forêt), project.godot
1. Banque claire : tableau de bord en tête (dette totale, mensualités totales, taux d'endettement avec jauge, capacité
   d'emprunt restante, coût total des intérêts), une carte par prêt (bien financé, capital restant, mensualité, taux,
   date de fin, barre de progression du remboursement, actions Renégocier / Solder), graphique de la dette dans le
   temps (échéancier), simulateur « Combien puis-je emprunter ? » (montant, durée → mensualité, taux). Ça doit aussi
   marcher dans le Hameau (prêts de chantier).
2. Fin de l'effet « pixel / Game Boy » : relief lissé (normales lissées, maillage plus fin près du village, détail par
   le shader et non par des facettes), neige crédible (dégradés, reflets doux, bleu dans les ombres), ombres plus
   propres (cascade et biais réglés, ombre de contact douce), matériaux moins plats (légères variations de teinte,
   bois, pierre, crépi via couleurs de sommets ou petites textures procédurales), ciel et brume atmosphérique dégradés,
   et MSAA vérifié. Bâtiments : plus de détails à la bonne échelle, moins de blocs. Mesurer et respecter le budget perf,
   en vérifiant au format iPhone (390×844, échelle 2 ET échelle 3).
3. Captures avant/après regardées (préfixe P_ dans /mnt/project-files/altitude/magnat/captures/cycleB/), dont la
   Banque avec plusieurs prêts.
