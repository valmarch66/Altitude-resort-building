# Placements : d'où viennent les chiffres

Règle du jeu : chaque année de jeu rejoue une année réelle tirée entre 2015 et 2025, la même pour tous les titres, dévoilée à la fin de l'année.
Les rendements sont arrondis au dixième de pour cent et portent des noms génériques. Ils se trouvent dans `sim/catalog.gd` (clé `years`).

| Titre du jeu | Ce qu'il suit | Source consultée le 29 déc. 2026 |
|---|---|---|
| Europe 50 | Euro Stoxx 50 | https://www.boerse.de/historische-kurse-jahre/Euro-Stoxx-50/EU0009658145 |
| Monde entier, marchés émergents | indices MSCI, en euros, dividendes nets | https://www.msci.com/documents/10199/890dd84d-3750-4656-87f2-1229ed5a5d6e |
| France | CAC 40 | https://www.boerse.de/statistik-beste-schlechteste-jahre/CAC-40/FR0003500008 |
| Allemagne | DAX | https://www.boerse.de/historische-kurse-jahre/Dax/DE0008469008 |
| Japon | Nikkei 225 | https://en.wikipedia.org/wiki/Nikkei_225 |
| Technologie | Nasdaq-100, dividendes compris | https://chartrow.com/nasdaq-100/returns |
| Amérique 500, or, bitcoin | S&P 500 (hors dividendes), or en dollars, bitcoin | https://www.simianx.ai/stories/gold-vs-sp-500-vs-nasdaq-vs-bitcoin-returns-by-year |

- Les devises et le traitement des dividendes diffèrent d'un titre à l'autre : ce sont des ordres de grandeur pour jouer, pas des données financières.
- Tous les autres titres (immobilier, crédit, forêts, luxe, rail, montagne, concurrents) sont **simulés**.
- Avant une sortie commerciale : faire vérifier le droit d'utiliser ces séries (MSCI, STOXX, Nasdaq et S&P encadrent l'usage de leurs indices). Au besoin, les remplacer par des années
  inventées en changeant seulement les tableaux `years`.
- Le jeu n'est pas un conseil en investissement ; la mention doit figurer sur la fiche des magasins.

## Grands domaines
Les 18 domaines (`sim/holdings.gd`) sont inventés : noms, lieux, prix, rendements (3 à 10 % brut par an) et imprévus sont des réglages de jeu, sans source réelle.
