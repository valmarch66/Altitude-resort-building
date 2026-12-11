# Prompt de lancement : nouveau projet « magnat de l'immobilier en station »

> À copier tel quel comme premier message (ou instructions) d'un nouveau projet Claude.
> Rédigé le 11 déc. 2026, à partir de l'état du jeu Altitude : Resort Builder à l'étape 15 (main = 963bdf3).

---

## 1. Qui je suis et comment travailler avec moi

Je m'appelle Valentin. Je suis francophone et je ne suis pas développeur. Je suis le projet depuis mon iPhone.

- Parle-moi en français, simplement, en phrases complètes. Pour toute manipulation technique (GitHub, autorisations, comptes), donne-moi des étapes très précises, écran par écran.
- Méthode que je veux : un court QCM de cadrage (8 questions maximum, avec une réponse recommandée pour chacune), puis une synthèse que je valide, puis seulement le code.
- Je préfère un petit vertical slice très soigné et jouable à un gros jeu superficiel.
- Chaque étape se termine par une démo jouable dans le navigateur (lien Artifact, toujours le même lien d'une étape à l'autre), des captures, des tests verts et une doc à jour. Ne m'annonce jamais comme fait ce qui n'a pas été exécuté et vérifié.
- Économise les crédits : un seul agent principal, pas d'agents en parallèle sauf si je le demande. Des limites d'usage tombent souvent vers 15 h 30 et 23 h UTC ; reprends dès qu'elles se lèvent.
- RÈGLE PERMANENTE : la progression du joueur est conservée à chaque mise à jour du jeu. Jamais de partie réinitialisée.

## 2. D'où on part : état des lieux d'Altitude : Resort Builder (étape 15)

Altitude est mon premier jeu, développé avec Claude depuis le 3 déc. 2026. C'est un tycoon de station de ski façon city builder, mobile d'abord, en portrait.

**Technique**
- Moteur : Godot 4.7.2, GDScript typé partout (l'avertissement `untyped_declaration` est une erreur). API Godot 4 uniquement.
- Renderer : Compatibility partout, y compris sur le web et le mobile (ADR-002). Relief sans ombre portée (ADR-004).
- Dépôt GitHub public : `valmarch66/altitude-resort-building`, branche `main` (commit 963bdf3 = étape 15). Environ 140 scripts.
- Architecture : `sim/` = simulation pure (RefCounted, aucun Node, aucune horloge réelle, hasard via `SimRng`, ne dépend jamais du rendu ni de l'UI) ; `render/` lit la simulation sans jamais l'écrire ; `ui/` = interface ; `scenes/` = assemblage (main.gd, build_controller.gd, save_game.gd, game_session.gd).
- Tests : 281 tests headless (`godot --headless --script res://tests/run_tests.gd`, code de sortie non nul en cas d'échec).
- Captures : `xvfb-run -a -s "-screen 0 1600x900x24" godot --script res://tools/capture.gd -- out/x.png 20`, et surtout `tools/capture_mobile.gd` (390 × 844, qualité téléphone).
- Démo web : export « Web » puis `python3 tools/pack_web.py build/web` (wasm compressé en .txt, car l'hébergement plafonne les binaires à 15 Mo), publié comme Artifact. Lien d'Altitude : https://claude.ai/artifact/TKNZ8MqcjJHe6msS5KnqkC (ne pas réutiliser pour le nouveau jeu).
- Sauvegardes (ADR-005) : `user://save.json` (carrière), `user://site_<id>.json`, `user://group.json`. Toute nouvelle donnée = clé optionnelle avec valeur par défaut, et un test charge les anciennes sauvegardes (fixtures).
- Docs de reprise : `CLAUDE.md`, `docs/STATUS.md`, `docs/ROADMAP.md`, `docs/SCOPE.md`, `docs/ART_BIBLE.md`, `docs/decisions/ADR-00x`, un brief par étape (`docs/STEPx_BRIEF.md`).

**Ce que contient le jeu à l'étape 15**
- Montagne générée (carte de 2 880 m, plusieurs versants et secteurs achetables, altitudes affichées), 5 000 sapins, rochers, glacier sur un site.
- Pistes tracées au doigt (verte à noire, éditeur par tronçon, embranchements, anti-tresse), téléskis, télésièges, télécabine, téléphérique, tapis ; remontées améliorables ; files d'attente, vent.
- Skieurs individuels, économie, saison (15 déc. - 15 avril), neige, canons, damage du soir, dameuse pilotable, motoneige, hélico.
- Village constructible : 27+ types de bâtiments, personnalisation, hôtels 1★ à palace avec taux d'occupation, quartiers (habitation, commerces, parkings, activités), ville simulée (`sim/city` : population, emplois, logements, loyers, besoins, paliers Hameau → Destination internationale, taxe locale).
- Routes, voitures, parkings, skibus ; gare de vallée et trains ; aéroport de groupe.
- Groupe de stations (carte du massif, 5 stations sur la carte du monde), chaînes d'enseignes (salons de thé, restaurants), compétitions, missions du jour, gains hors ligne, scénarios, bac à sable, tutoriel, bouton Annuler, réglages, sons et musique générés.
- Direction artistique : affiche / carte postale alpine illustrée (inspirée de cartes du Grand-Bornand, sans copie) : aplats, sapins enneigés en strates, neige crème, ombres bleutées jamais noires, cabines rouges, ciel doré ou bleu nuit, accent rouge alpin #C8323C (5 % de l'écran au plus). Police Caladea (OFL). Pas de « style Claude » dans l'interface (pas de pop-ups génériques, textes sobres d'une ligne + ⓘ).
- Leçon importante : sur iPhone, le rendu peut paraître plat et blanc (qualité réduite automatique, caméra portrait trop verticale). Toujours vérifier en qualité téléphone avec `capture_mobile.gd` avant de me montrer quoi que ce soit.

**Restes connus d'Altitude** (pour mémoire, à ne pas traiter dans le nouveau projet) : tracé libre des routes, remontée TS 3 à 0 % de fréquentation, gare simple, équilibrage, version anglaise, validation sur vrai iPhone.

## 3. Le nouveau jeu : cahier des charges

**Nom de travail** : à proposer (3 idées originales), marque à vérifier avant publication. Ne jamais copier un jeu existant (nom, graphismes, look, niveaux).

**Pitch** : je deviens un magnat de l'immobilier dans les stations de ski. Je commence avec un petit studio au pied des pistes et un crédit bancaire, et je finis à la tête d'un empire : chalets de luxe, résidences, palaces, programmes neufs, dans plusieurs stations. Le tout doit être crédible, façon SimCity : les prix, les loyers et la demande réagissent à ce qui se passe dans la station.

**Plateforme et format** : mobile d'abord (iPhone puis Android, PC plus tard), en PORTRAIT, sessions courtes possibles mais simulation profonde. Modèle visé : gratuit à l'essai (première station), puis achat unique, sans publicité.

### 3.1 Boucle de jeu principale
1. Repérer un bien sur la carte de la station (annonce, vente aux enchères, succession, promoteur en difficulté).
2. Visiter : fiche du bien (surface, étages, état, DPE, exposition, vue, distance aux pistes et aux remontées, charges, potentiel).
3. Négocier et financer : offre, contre-offre ; apport + prêt (taux, durée, mensualités, capacité d'emprunt selon mes revenus) ; frais de notaire.
4. Transformer : travaux (rafraîchissement, rénovation complète, extension, surélévation, division en lots, spa, piscine, ski-in/ski-out) avec devis, durée, aléas de chantier et artisans plus ou moins fiables.
5. Exploiter : location saisonnière à la semaine (haute et basse saison), location à l'année (saisonniers, habitants), location de luxe avec conciergerie ; prix, taux d'occupation, avis des locataires, gestion en direct ou par une agence.
6. Revendre au bon moment : plus-value, impôt, marché haussier ou baissier.
7. Construire : acheter des terrains, obtenir le permis (règles d'urbanisme de la mairie), lancer un programme neuf (chalets, immeuble de standing, résidence de tourisme, hôtel), vendre sur plan ou garder en patrimoine.
8. Réinvestir et s'étendre à d'autres stations.

### 3.2 Systèmes de simulation (crédibles, lisibles)
- **Marché immobilier** : prix au m² par quartier (front de neige, centre, hameau, versant ensoleillé), qui évoluent avec l'attractivité de la station, la saison, l'enneigement, les taux d'intérêt, les nouvelles remontées, la concurrence. Historique des prix en graphique.
- **Biens** : studio, appartement, duplex, penthouse, chalet traditionnel, chalet de luxe, immeuble entier, résidence de tourisme, hôtel, local commercial, terrain. Chacun a un état, un standing (1 à 5), un DPE, des charges et des caractéristiques qui comptent dans le prix.
- **Locataires et clientèle** : familles, groupes d'amis, clientèle aisée, clientèle internationale, saisonniers. Chaque type a un budget, des attentes (proximité des pistes, standing, services) et laisse des avis.
- **Finance** : banque avec prêts (taux fixes ou variables), capacité d'endettement, trésorerie mensuelle, charges, taxe foncière, impôts sur les revenus locatifs et les plus-values, valeur nette du patrimoine. Risque de faillite si la trésorerie devient négative trop longtemps.
- **Travaux** : artisans (prix, délai, qualité, fiabilité), chantiers visibles sur la carte (échafaudages, grue), retards et surcoûts possibles, gain de standing et de valeur à la fin.
- **Urbanisme** : la mairie a un plan d'urbanisme (zones constructibles, hauteur maximale, style imposé), des permis acceptés ou refusés, une relation avec le maire qui dépend de mes actions (logements pour saisonniers, patrimoine préservé).
- **Station vivante** : la station évolue (nouvelle remontée, saison mauvaise ou exceptionnelle, compétition internationale, ouverture d'une gare) et ces événements font bouger la demande et les prix.
- **Concurrents** : 2 ou 3 investisseurs rivaux (personnages inventés) qui achètent aussi, font monter les enchères et peuvent me racheter des biens.
- **Événements** : avalanche de demandes pendant les vacances, saison sans neige, hausse des taux, nouvelle loi sur les meublés, dégât des eaux, coup de cœur d'une star pour un chalet.

### 3.3 Progression
- Rangs : Petit propriétaire → Investisseur → Marchand de biens → Promoteur → Magnat des cimes.
- Objectifs guidés dès le début (tutoriel très court, puis missions), étoiles, déblocage de nouvelles stations (village familial, station d'altitude, station de luxe internationale).
- Mode Carrière d'abord, puis scénarios (« sauver une station en déclin », « 10 M€ en 5 ans ») et bac à sable.
- Gains hors ligne plafonnés et rapport de fin de mois (loyers encaissés, travaux finis, ventes, évolution du patrimoine).

### 3.4 Interface (mobile, portrait)
- Carte 3D de la station au centre (vue maquette 3/4, zoom et rotation au doigt, gestes ancrés sous les doigts), biens cliquables avec pastilles (à vendre, à moi, en travaux, loué, libre).
- Barre du bas : Marché, Mes biens, Banque, Chantiers, Station.
- Fiches de biens claires, chiffres doublés de mots et d'icônes, cibles tactiles d'au moins 44 pt, 2 niveaux de menu maximum, centre de l'écran toujours libre.
- Graphiques simples (prix au m², trésorerie, patrimoine). Calques de lecture (prix au m², occupation, standing).

### 3.5 Direction artistique
- Reprendre l'esprit carte postale alpine premium d'Altitude (bible graphique `docs/ART_BIBLE.md`), avec une signature propre au jeu : façades bois et pierre, balcons, lumières chaudes aux fenêtres le soir, panneaux « À vendre » élégants, échafaudages et grues pour les chantiers.
- Inspirations d'ambiance seulement : Courchevel, Megève, Gstaad, Grand-Bornand. Aucun vrai nom de marque, d'agence, de banque, d'hôtel ni de résidence.
- Biens déclinés en 3 niveaux de standing sur une même silhouette (kit modulaire), lisibles à tous les zooms.

### 3.6 Règles techniques
- Partir du code et des assets d'Altitude (commit 963bdf3) **sans jamais casser Altitude** : nouveau dépôt GitHub dédié (ou à défaut un dossier séparé avec son propre `project.godot`), nom d'application différent pour que les sauvegardes `user://` et le stockage web ne se mélangent jamais avec Altitude.
- Réutiliser en priorité : relief et neige (`sim/world/heightfield.gd`, `render/terrain_view.gd`, `render/materials/snow_surface.gd`), forêt, atmosphère et lumière (`render/atmosphere.gd`), caméra tactile (`render/camera_rig.gd`), kit de bâtiments et styles (`render/buildings/*`, `sim/village/building_style.gd`), thème UI (`ui/theme/altitude_theme.gd`), sauvegarde sans perte (`scenes/save_game.gd`), pipeline web (`tools/pack_web.py`, shell de chargement), capture mobile, sons générés.
- Mêmes règles que dans Altitude : `sim/` pur et testé, `render/` en lecture seule, GDScript typé, Compatibility, sauvegarde versionnée avec clés optionnelles.
- Performance mobile : budgets mesurés (appels de dessin et triangles) avec un banc reproductible.
- Démo jouable publiée comme un **nouvel** Artifact (pas celui d'Altitude), toujours le même lien d'une étape à l'autre.

## 4. Première étape attendue

1. Le QCM de cadrage (8 questions maximum).
2. Une synthèse d'une page que je valide.
3. Un vertical slice jouable dans le navigateur, en portrait : une station, une quinzaine de biens à vendre, achat avec prêt, travaux, location saisonnière et à l'année, revente, un terrain constructible, un rival, un mois de jeu qui défile avec rapport, sauvegarde automatique. Captures en qualité téléphone avant de me l'envoyer.
