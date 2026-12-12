# Cycle A : phase 1 (ergonomie, identité) + phase 2 (hameau, routes, zonage), 12 déc. 2026

À lire d'abord : `docs/AUDIT_ROADMAP.md` (audit et feuille de route), `docs/STATUS.md`, `docs/STEP2_BRIEF.md`
(règles communes, toujours valables : sauvegarde jamais perdue, GDScript typé, sim pur, captures échelle 2 regardées,
budget perf ≤ 200 appels / ≤ 550 k primitives, commits avec les lignes d'attribution, pas de push, pas d'export web,
pas de sous-agents, lectures ciblées). Dans un worktree neuf, lancer `godot --headless --path . --import` avant tout.
Ne jamais toucher Altitude (racine du dépôt). Ne jamais copier un jeu existant ni une image sous droits.

Consignes de Valentin à respecter : designs précis et propres au jeu (pas de « style IA » générique), écran de chargement
stylé et premium, formes douces et pas anguleuses (pas façon Minecraft), acheter et construire plus simplement,
personnaliser et créer, partir de presque zéro comme dans SimCity (la ville d'abord, les pistes ensuite), qualité
d'Altitude comme inspiration.

## Agent « urbanisme » (phase 2) — possède : sim/city.gd (nouveau), sim/world_gen.gd, sim/game.gd (ajouts minimes),
## render/station_view.gd (routes et bâtiments dynamiques), ui/build_mode.gd + ui/pages_city.gd (nouveaux),
## scenes/main.gd (écran titre avec choix du mode), tests/test_city.gd (nouveau), tools/ui_flow.gd
Livrer un nouveau mode de carrière « Hameau » jouable de bout en bout :
1. Écran titre : « Nouvelle partie : le Hameau » (recommandé) et « Val Sorbier, station établie » (partie actuelle,
   intacte). Sauvegardes séparées : `user://pp_hameau.json` + localStorage `pierre_poudreuse_hameau_v1` ; l'ancienne
   sauvegarde n'est jamais modifiée. Bouton « Continuer » pour chaque partie existante.
2. `sim/city.gd` : grille de parcelles (~24 m) sur le fond de vallée constructible (pente faible), graphe de routes
   (nœuds sur la grille, segments), zones par parcelle (résidentiel, commerce, tourisme, artisanat, nature), propriétaire
   (commune, joueur, rival, particulier), prix du foncier selon centre, route, remontée, vue, zone. Tout sérialisé.
3. Départ : un hameau (chapelle, 5-6 vieilles fermes et chalets, une route, un petit téléski), trésorerie limitée
   (~80 000 € + crédit), la commune vend des parcelles.
4. Outils simples au doigt (mode Construire, onglet dédié dans ce mode) : tracer une route (toucher un point puis un
   autre, coût affiché, valider), zoner (peindre des parcelles), acheter une parcelle, construire sur ses parcelles
   (catalogue : chalet, petit immeuble, résidence, hôtel, commerce, garage, parking, place publique ; fantôme
   translucide, rotation par bouton, coût, durée, valider), démolir. Bâtiment terminé = Building + Lots du système
   existant (location, revente, travaux marchent tels quels).
5. Croissance : barres de demande (habitants, touristes, commerces) ; des promoteurs non joueurs construisent peu à
   peu sur les parcelles zonées selon la demande ; la ville passe de hameau à village à commune (rangs visibles).
6. Tests (`tests/test_city.gd`) : routes, zonage, achat, construction, croissance, sauvegarde/chargement du hameau,
   ancienne sauvegarde intacte. Étendre ui_flow (tracer une route, zoner, construire, un mois). Captures échelle 2 :
   hameau au départ, mode Construire avec fantôme, village après 2 ans (préfixe U_ dans
   /mnt/project-files/altitude/magnat/captures/cycleA/).

## Agent « identité » (phase 1) — possède : web/shell.html, ui/pages.gd, ui/hud.gd (hors défilement de la feuille,
## déjà réparé, ne pas casser tools/scroll_check.gd), ui/kit.gd, ui/theme.gd, ui/icon.gd, ui/markers.gd,
## render/chalet.gd, render/building_mesh.gd, render/extra_mesh.gd, render/props.gd (nouveau)
1. Écran de chargement web premium et propre au jeu (web/shell.html ; `web/altitude_shell.html` sert d'inspiration de
   qualité seulement) : scène illustrée en SVG (village alpin au crépuscule, fenêtres qui s'allument au fil du
   chargement, neige), marque « Pierre & Poudreuse » soignée, jauge élégante, astuces de jeu qui défilent. Garder les
   mécanismes existants (window.altitudeDownload, watchdog, Réessayer, zones sûres iPhone).
2. Achat simplifié : sur la fiche d'un bien, « Acheter au prix » en un écran (financement par défaut pré-rempli,
   un bouton Signer), l'offre négociée reste possible. Achat rapide d'une parcelle ou d'un commerce de la même façon.
   Boutons ≥ 44 px, textes courts.
3. Identité visuelle propre : icônes dessinées cohérentes (onglets, types de biens), en-têtes de fiches avec petite
   illustration du type de bien, chiffres clés mis en valeur, moins de listes de chiffres bruts.
4. Formes douces : nouveau `render/props.gd` avec sapins aux étages arrondis (plus de segments, bords adoucis),
   voitures aux lignes courbes (capot, pare-brise, roues), lampadaires ; toits de chalets à neige arrondie et débords
   plus doux. Brancher props dans station_view par l'appel le plus petit possible (l'agent urbanisme modifie aussi
   station_view : ne touche qu'aux fonctions de sapins et de voitures). Respecter le budget perf.
5. Captures échelle 2 regardées (préfixe I_ dans /mnt/project-files/altitude/magnat/captures/cycleA/) ; capture du
   chargement via Playwright (Chromium préinstallé, `NODE_PATH=$(npm root -g)`), en servant build/web… sans exporter :
   ouvre directement web/shell.html dans le navigateur pour l'écran de chargement.
