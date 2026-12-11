# Étape 15 — Trains puis aéroport

Branche : `etape15` (partie de main 697538f = étapes 13 et 14). Demande de Valentin (11 déc.) :
« Travailler sur les connections de trains, et après aéroport ». Crédits limités : 1 agent, 2 phases, un commit par phase.

Règles communes : CLAUDE.md, docs/ART_BIBLE.md (esprit carte postale), ADR-005 (sauvegardes : clés optionnelles avec
valeurs par défaut, test de chargement de tests/fixtures/save_v1_advanced.json et group_v13.json). sim/ pur, GDScript typé.
Aucun nom réel de compagnie ferroviaire ou aérienne, ni de vraie gare ou de vrai aéroport.

## Phase 1 : trains (lot Y)
Aujourd'hui les visiteurs arrivent seulement en voiture (CitySim : route d'accès ROAD_BASE, bouchons, navetteurs).
1. **Gare de vallée** constructible (bâtiment, 1 par station, au bout de la route d'accès ou en fond de vallée) avec voie
   ferrée qui arrive par la vallée (rendu : rails, quai, marquise, horloge). Niveaux : halte → gare → gare TGV-like
   (nom inventé, par ex. « Grande Ligne »).
2. **Trains animés** à horaires (arrivées le matin, départs le soir, plus le week-end et les vacances) : rames rouges
   et crème façon carte postale, voyageurs qui descendent et rejoignent la station à pied ou par navette.
3. **Liaison gare → station** : navette bus (achetable, fréquence) ou funiculaire / télécabine depuis la gare (option
   chère, réutiliser les remontées existantes si possible). Temps de trajet affiché.
4. **Simulation** : part modale voiture/train selon la desserte, le prix et la météo (neige sur la route → plus de
   train). Le train soulage les bouchons, apporte plus de clientèle de séjour et de clientèle urbaine ; coût d'entretien,
   recette (part sur billets, ou taxe). Ligne « Accès » dans le bilan du soir et dans le panneau Ville (besoin
   « transport »).
5. **Liaisons entre stations du groupe** sur la carte du massif : relier deux stations par une ligne de train ; les
   visiteurs se répartissent, bonus de notoriété pour les enseignes présentes des deux côtés.
6. UI : panneau « Accès et transports » (gare, navette, lignes, part modale, horaires du jour).

## Phase 2 : aéroport (lot Z)
1. **Aéroport régional** au niveau du groupe (carte du monde / carte du massif) : à construire puis agrandir
   (piste courte → terminal international). Débloque la clientèle internationale et aisée pour les stations reliées.
2. **Liaisons** : chaque station se relie à l'aéroport par navette, train (si gare) ou hélicoptère (réutiliser
   helicopter_ops pour un transfert VIP). Temps de transfert → attractivité.
3. **Vols** : destinations inventées (grandes villes fictives), fréquence, saison ; avions visibles qui passent dans le
   ciel de la station quand l'aéroport est proche ; arrivées dans le bilan du soir.
4. Sauvegarde au niveau du groupe (clé optionnelle `airport` dans user://group.json).

Fichiers : sim/transport/*, ui/transport_panel.gd, render/transport/*, tests/test_transport.gd,
tools/capture_transport.gd ; retouches minimales de city_sim.gd, resort_sim.gd, main.gd, day_report.gd,
building_catalog.gd, group.gd, group_map.gd.
