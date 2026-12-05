# Étape 9 — Premium réaliste, identité propre (brief, 5 déc. 2026, 13 h 50 Madrid)

Retours de Valentin sur la v11 : l'écran d'attente n'est pas assez premium (« une vraie salle d'attente montagnarde, avec remontée rouge ») ;
station premium inspirée de Courchevel, Megève, Gstaad (références d'ambiance, jamais de copie : pas de nom, logo ni bâtiment réel reproduit) ;
déco, design super réaliste et de qualité ; montagnes et pistes plus réalistes ; domaine de départ plus grand et plus large, autres versants achetables ensuite ;
jeu vraiment jouable, qui ne fasse pas « généré par IA » (pop-ups, règles de gameplay, design de l'appli) ; portrait ;
neige qui tombe par temps de neige ; activité motoneige ; dameuses qui montent les pistes après la fermeture.
Règle permanente : progression conservée (ADR-005).

## Lot K — Écran d'attente et identité de l'interface (agent « identite »)
- Écran de chargement : intérieur de salle d'attente de gare de remontée montagnarde (bois, pierre, baie vitrée sur la montagne enneigée, neige qui tombe, une télécabine/un télésiège ROUGE qui passe dehors), barre de progression intégrée au décor.
- Interface : direction artistique propre « affiche de station alpine » (typographies, panneaux bois/laiton/émail, pictos), fin du style générique (bulles sombres arrondies identiques, ton de texte « assistant »). Textes courts, ton de station (« Le domaine ouvre à 8 h 30 »), pas d'emoji ni de formules. Règles de gameplay présentées comme des panneaux/plans de station, pas des pop-ups.
- Portrait partout.

## Lot L — Station premium et domaine plus large (agent « station »)
- Architecture de station haut de gamme alpine : grands chalets-hôtels bois et pierre, toits lauzes, façades à colombages clairs/bois vieilli, galeries de boutiques sous arcades, front de neige avec terrasses, sapins illuminés, guirlandes, lampadaires en fonte, place du village, clocher/chapelle décor, parcs à luge.
- Décor urbain : bancs, fontaines gelées, kiosques, traîneaux, skis posés, vitrines éclairées.
- Domaine de départ plus large (secteur « Front de neige » élargi) ; les secteurs achetables restent ; migration : une partie existante garde tout et gagne la zone élargie.
- Montagnes et pistes plus réalistes : relief (rochers, barres, couloirs), forêts denses en lisière de pistes, pistes damées lisibles.

## Lot M — Météo et vie de station (agent « vie »)
- Neige qui tombe vraiment quand la météo est « Neige fraîche » (densité, flocons visibles près de la caméra, brume), éclaircies par grand beau.
- Dameuses : après la fermeture (17 h 30), des dameuses avec phares montent et descendent les pistes ; trace damée fraîche le matin.
- Motoneige : activité à construire (base + circuit hors piste), revenus le soir, motoneiges visibles.
- Autres détails vivants : files au départ, moniteurs avec groupes d'enfants, hélicoptère de secours rare.
- **Fait (branche e9-vie)** :
  - Météo visible : `Atmosphere.set_weather(neige, couvert)` (transitions ~4 s, `settle_weather()` pour les captures),
    réglée par `EventView.weather_look()` : grand beau = ciel dégagé ; neige fraîche = vraie chute (3 couches CPUParticles3D
    devant l'objectif, flocons de tailles variées, dérive au vent, sans ombre portée), ciel bas gris, brume juste derrière la
    station, lumière diffuse ; mauvais temps = tempête ; sans météo = couvert, neige légère. Muette sur l'écran d'accueil.
  - Dameuses (`render/life/groomer_view.gd`) : de 17 h 15 au début de la nuit (et pendant le bilan), montent puis
    redescendent les pistes ouvertes ; 1-3 machines en damage léger, 2-8 en complet ; phares, rampe, gyrophares, halo au sol ;
    4 MultiMesh, rien le jour. Velours frais le matin : `PisteView.set_freshness()` (uniform « fresh » du ruban).
  - Base motoneige (`BuildingCatalog.SNOWMOBILE`, Loisirs, site « foot » : hors village à ≤ 240 m de son bord ;
    12 000 €, entretien 90-230 €/j, recettes de loisirs ; débloquée avec « Skieurs ravis », palier 3, recalculé pour les
    anciennes parties). Rendu `render/life/snowmobile_view.gd` : hangar, circuit balisé qui évite pistes et remontées,
    motoneiges en journée, convoi aux phares le soir.
  - `render/life/life_extras.gd` : moniteur + file d'enfants sur les vertes (moniteurs utiles), hélicoptère de secours
    (jour d'accident, sinon ~1 jour sur 4, vers 11 h).
  - Nuit visuelle plus rapide (main.visual_hour : nuit tombée vers 19 h 15). Captures : `tools/capture_vie.gd`
    (snow, groom, sled, sled_night) ; banc : `BENCH_WEATHER=2` (neige forte : +4 appels, +1,5 % primitives).

## Ensuite (étape 10)
Autres stations / carte du monde, et préparation de l'appli iPhone (TestFlight) quand Valentin le décidera.
