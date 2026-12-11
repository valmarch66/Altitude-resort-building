# Pierre & Poudreuse — état du projet

Jeu de gestion immobilière en station de ski (mobile, portrait), dérivé d'Altitude : Resort Builder mais
**totalement séparé** (projet Godot autonome dans `magnat/`, sauvegardes et stockage web propres).

- Démo jouable : https://claude.ai/artifact/Jva3Rq5Mph5jZAWZUvgZeu (même lien à chaque version)
- Branche : `claude/project-thread-yghg44`
- Cahier des charges : `../docs/PROMPT_MAGNAT.md`

## Ce qui est jouable (nuit du 11 au 12 déc. 2026)
- Station fictive « Val Sorbier 1850 » en 3D carte postale : 25 bâtiments, 5 terrains, 5 quartiers aux prix au m² différents.
- Marché : annonces de particuliers et de rivaux (vendeur pressé, succession), offre, contre-offre, refus.
- Crédit : apport, durée 15/20/25 ans, taux selon le marché, capacité d'emprunt (40 % des revenus), frais de notaire.
- Location : saisonnière à la semaine (prix par saison), à l'année, conciergerie de luxe ; occupation et note des locataires.
- Travaux : 5 types, 3 artisans (prix, délai, aléas), chantiers visibles sur la carte.
- Revente : agence, impôt sur la plus-value avec abattement, remboursement du prêt, vente express.
- Promotion : achat de terrain, permis (relation avec la mairie), 5 programmes, vente sur plan, livraison de lots neufs ;
  le programme le plus rentable est mis en tête.
- Ventes aux enchères : une tous les 40 à 70 jours, 10 jours, rivaux à plafond secret, prolongation en fin de vente.
- 3 investisseurs rivaux, événements (taux, neige, star, loi, train...), bilans mensuels, 5 rangs, 13 objectifs guidés.
- Sauvegarde automatique (user://pierre_poudreuse.json + localStorage `pierre_poudreuse_save_v1`).
- Absence : 2 jours de jeu par heure réelle, 30 jours maximum, avec un résumé au retour.

## Commandes (depuis `magnat/`)
- Tests : `godot --headless --path . --script res://tests/run_tests.gd`
- Capture téléphone : `xvfb-run -a -s "-screen 0 1200x2600x24" godot --path . --script res://tools/capture.gd -- out/x.png --page=market`
  (pages : title, report, market, mine, bank, works, station, offer, lot_mine, offline, et `mid_<page>` après ~14 mois
  de jeu automatique : mid_rent, mid_renovate, mid_sell, mid_plot, mid_program, mid_site, mid_auction...)
- Équilibrage : `godot --headless --path . --script res://tools/balance.gd`
- Web : `godot --headless --path . --export-release "Web" build/web/index.html && python3 tools/pack_web.py build/web`

## Pistes suivantes
- Types de clientèle (familles, aisés, internationaux) et avis détaillés ; agence de gestion.
- Calques de lecture sur la carte (prix au m², occupation).
- Extension, surélévation, division en lots ; hôtel exploitable.
- Autres stations, scénarios, sons.
