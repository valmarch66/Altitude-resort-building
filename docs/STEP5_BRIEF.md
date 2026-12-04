# Étape 5 — « Vraie ville station » (brief, 4 déc. 2026, 14 h 35 Paris)

Demande de Valentin (après 14 jours de jeu sur iPhone, captures dans le fil) :
réorganiser ; plusieurs versants ; snowpark, stade de slalom géant, accueil de compétitions ;
pistes qui ne s'enchevêtrent plus (ou au moins jolies) ; téléskis compréhensibles ; étendre le domaine ;
voir d'où viennent les voitures et leur flux ; parkings à places définies ; altitudes affichées ;
zones (habitation, commerces, parkings, activités) et guidage « où va chaque élément » ;
plus de niveaux ; plus premium ; beaucoup plus de fonctionnalités, « vraiment en mode SimCity », fluide.

Constat sur ses captures : 20+ pistes tracées depuis 3 gares hautes se croisent en tresses ;
les gares du haut sont collées ; le village est un amas d'icônes sans structure ; aucune route ;
à 6 305 pièces il n'y a plus de marge (dépenses invisibles) ; à 5/5 étoiles il n'y a plus d'objectif.

Règle permanente : la progression du joueur est conservée (migration de sauvegarde à chaque changement de format, ADR-005).

## Lot A — Pistes lisibles et zones spéciales (agent « pistes »)
1. Anti-tresse : le routage pénalise fortement la traversée d'une piste existante (coût par case occupée),
   les lacets d'une nouvelle piste restent dans un couloir et ne recoupent jamais leur propre tracé ;
   croisement accepté seulement à angle franc et une fois ; sinon la piste rejoint la piste existante (jonction).
2. Un départ ne peut servir qu'à une piste par couleur ; refus clair si le couloir est plein.
3. Lisibilité : quand on touche une remontée ou une piste, tout le reste s'estompe et on voit sa chaîne
   (gare du bas → gare du haut → pistes qui en partent → retour) ; panneaux de nom aux départs ;
   gares du haut avec plateforme et poteau numéroté ; lignes de câble lisibles à tout zoom.
4. Zones spéciales à poser sur une piste ou dans un couloir : Snowpark (modules), Stade de slalom géant
   (portes), et « Accueil de compétition » (événement programmé qui attire des visiteurs, demande stade + hôtel).

## Lot B — Ville et accès (agent « ville »)
1. Route d'accès depuis la vallée (entrée en bas de carte), panneau « Altitude 1 450 m », rond-point au village.
2. Voitures visibles (MultiMesh) qui arrivent le matin, se garent, repartent le soir ; bouchons si parkings pleins.
3. Parkings = lots à places définies le long de la route (capacité affichée, remplissage visible).
4. Zonage façon SimCity : quartiers Habitation / Commerces / Activités / Parkings, colorés en mode construction ;
   chaque bâtiment indique sa zone et le fantôme montre où il va (vert = bonne zone).
5. Village structuré : rue principale, places, front de neige ; bâtiments alignés sur les rues.

## Lot C — Domaine, altitude, progression (agent « domaine »)
1. Plusieurs secteurs nommés à acheter pour étendre le domaine (ex. Front de neige, Versant Soleil,
   Combe Noire, Glacier) : terrain verrouillé grisé, prix et étoiles requises.
2. Altitudes réelles affichées : village 1 450 m, gares et départs (« 2 310 m »), sommet ; dénivelé des pistes.
3. Paliers 6 à 10 (après 5/5) et objectifs liés aux nouveaux éléments ; bilan du soir qui montre l'entretien.

## Ensuite (après A, B, C)
Passe « premium » visuelle et QA indépendante, puis démo au même lien.

## Ordre
L'agent « carte » (grand versant + migration v1→v2) termine d'abord ; A, B, C partent de ce main-là.
3 agents en parallèle au maximum (limite d'usage).
