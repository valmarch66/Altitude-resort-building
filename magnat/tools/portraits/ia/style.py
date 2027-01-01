"""Direction artistique des personnages, des scènes et des domaines (1er janvier) : film d'animation peint à la main, dans l'esprit
des illustrations alpines des années 1950. Proportions réalistes, aplats sculptés, gouache, ombres franches, bleu nuit, crème, laiton,
carmin et vert sapin. P = {id: (description, largeur, hauteur)}, lu par gen5.py (Z-Image-Turbo, 8 étapes)."""
from liste import G as GENS

OUT = '/tmp/gens/f'
ART = ("hand-painted feature animation for grown-ups, in the spirit of elegant 1950s alpine illustration. Realistic adult proportions, refined natural faces, "
       "simplified sculpted planes of color with soft gouache shading, crisp graphic shadow shapes, warm golden light against cool navy blue shadow. "
       "Palette of deep navy, cream, brass gold, carmine and pine green. Timeless chic mountain elegance, quiet luxury. Full frame, no border, no frame, no text, no letters, no logo. ")
FACE = ("Close-up character portrait, film frame from a prestigious " + ART +
        "Natural sized eyes with a calm lively gaze. Simplified painted snowy peaks and pine trees at dusk behind. Head and shoulders, three-quarter view, looking at viewer. The character: ")
WIDE = "Wide cinematic film frame from a prestigious " + ART + "The scene: "
OD = "Odette, a charismatic elegant 70 year old mountain woman with a loose silver braid over one shoulder, cream cable-knit sweater and a carmine silk scarf"
ODETTE = "a charismatic 70 year old French mountain woman, silver hair in a loose braid over one shoulder, fine laugh lines, bright blue eyes, thick cream cable-knit sweater, carmine silk scarf, "
P = {k: (FACE + v, 512, 512) for k, v in GENS.items()}
P["odette"] = (FACE + ODETTE + "tender knowing smile", 512, 512)
P["odette_joie"] = (FACE + ODETTE + "laughing warmly with a wide open smile", 512, 512)
P["odette_grave"] = (FACE + ODETTE + "serious worried look, closed lips, slight frown", 512, 512)
DOM = {
    "tilleuls": "a grand cut-stone city apartment building with wrought iron balconies, tall windows glowing at dusk, lime trees lining a wet avenue",
    "quais": "an elegant lakeside stone apartment building with shutters and two lit shop windows, a wooden pontoon, calm alpine lake at sunset",
    "campus": "a cheerful modern brick and wood student residence with many lit windows, bicycles, a courtyard with trees in autumn",
    "atelier": "a contemporary timber and glass office building with large windows lit at blue hour, clean landscaping",
    "refuge": "a small stone and wood mountain refuge on a snowy ridge at night, one warm window, milky way above jagged peaks",
    "mistral": "an ochre Mediterranean hotel villa above rocky coves and turquoise sea, umbrella pines, terraces, golden afternoon",
    "sources": "a belle epoque spa grand hotel with a large glass conservatory and a steaming outdoor pool surrounded by snow, warm lights at dusk",
    "lac": "a majestic cream palace hotel on the shore of an alpine lake, formal gardens, striped awnings, a vintage wooden motorboat, snowy peaks",
    "golf": "an alpine golf course with perfect greens among golden larch trees, an old timber clubhouse, mountains behind, autumn light",
    "aurore": "glass cabins glowing in a snowy nordic forest under vivid green northern lights, a frozen lake, nobody around, no people",
    "lagon": "overwater villas with thatched roofs above a turquoise lagoon, white sandbar, palm trees, a single sailboat, soft morning light",
    "rocnoir": "an entire ski resort at the foot of dark rocky peaks, chalets, gondolas, wide ski slopes, evening lights turning on",
    "alpage": "a sunny high alpine pasture in summer, a weathered wooden chalet, brown cows with bells, wildflowers, distant glaciers",
    "foret": "a deep forest of ancient spruce trees on a mountainside, rays of sun through mist, a winding forest path, stacked logs",
    "clos": "terraced vineyards on a steep hillside with a small closed stone farmhouse in the far distance, no people, no faces, rows of golden vines at harvest, a river valley below",
    "turbines": "a stone hydroelectric power house by a roaring mountain torrent and a waterfall, arched windows lit, pine gorge",
    "bains": "thermal baths of raw grey stone with steaming outdoor pools in the snow, lanterns, mountains at blue hour",
    "port": "an elegant small marina with white sailboats and varnished wooden yachts, pastel harbour houses, lighthouse, golden hour",
}
for k, v in DOM.items():
    P["dom_" + k] = (WIDE + v + ".", 576, 384)
SALLE = ("an elegant alpine auction room with dark wood panelling, emerald green walls, burgundy velvet curtains and a tall arched window showing snowy mountains at sunset. In the center, behind a polished "
         "wooden rostrum, a distinguished 50 year old woman auctioneer with dark hair in a neat French twist, black tailored suit, white silk scarf, %s. In the foreground, seen from behind, seated bidders in elegant winter clothes, %s.")
SC = {
    "prologue": "the interior of a small old wooden ski lift hut at dawn, an old leather notebook with a brass clasp lies open on a wooden table showing pencil sketches of mountains, beside an old brass key, a steaming mug and antique wooden skis, through the window a sleepy snowy alpine village and a simple old chairlift in golden light.",
    "achat": OD + ", hands a brass key to a young elegant couple in winter coats in front of a small stone and timber alpine building with lit windows, snowy village square, golden hour.",
    "batir": OD + ", stands beside a bearded man in a dark green wool coat, both looking at an unrolled blank plan on a wooden table at a snowy building site, behind them a half built timber chalet with a crane, alpine village and mountains, morning sun.",
    "ski": "a bright morning on a freshly groomed ski slope, a red chairlift with passengers, " + OD + ", waves at a family of skiers in chic vintage ski clothes, village and snowy peaks in the distance.",
    "chapitre1": "a tiny sleepy alpine hamlet at blue hour under heavy snow, a few old chalets, only some warm lit windows, a small chapel, one empty snowy street with a single glowing street lamp, majestic mountains.",
    "chapitre2": "opening day of a ski season, elegant skiers queue at a chairlift station decorated with pine garlands, " + OD + ", cuts a red ribbon with big scissors, sparkling snow, morning sun.",
    "chapitre3": "evening in a luxurious alpine salon with a fireplace, a powerful elegant 60 year old businessman with swept-back silver hair, navy double-breasted coat and burgundy scarf sits in a leather armchair and slides a sealed envelope across a low table toward the viewer, snowy mountains through a tall window.",
    "chapitre4": "a village meeting on an alpine square in a winter without snow, brown grass on the ski slope behind, still chairlift, villagers in coats gather around " + OD + ", who stands on a wooden bench and speaks with determination, soft grey light with a ray of sun.",
    "chapitre5": "a lively sunny terrace of an alpine restaurant at the foot of ski slopes, families, children, skiers and elegant guests of all origins laugh around wooden tables with hot chocolate, gondola cabins glide above, snowy peaks.",
    "chapitre6": "magical night celebration in an alpine ski town, long torchlight descent of skiers winding down the mountain, golden fireworks above the peaks, illuminated chalets, a crowd seen from behind in the snowy square.",
    "salle": SALLE % ("raising a wooden gavel, engaging smile", "one of them raising a round blank white bidding paddle"),
    "salle_adjuge": SALLE % ("striking the wooden gavel down, triumphant smile", "applauding"),
}
for k, v in SC.items():
    P["sc_" + k] = (WIDE + v, 800, 640 if k.startswith("salle") else 576)
