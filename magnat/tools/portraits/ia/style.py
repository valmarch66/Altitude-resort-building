"""Direction artistique des personnages, des scènes, des domaines et de l'écran titre (2 janvier, d'après l'image de Valentin) :
illustration semi-réaliste haut de gamme, façon roman graphique de la finance. Visages adultes crédibles, contre-jour doré, bleu nuit,
noir et or. P = {id: (description, largeur, hauteur)}, lu par gen5.py (Z-Image-Turbo, 8 étapes), rangé par style_installer.py."""
from liste import G as GENS

OUT = '/tmp/gens/h'
ART = ("Premium semi-realistic digital illustration, key art of a serious high-end business strategy game, sophisticated graphic novel realism, confident precise linework, realistic adult anatomy and faces, "
       "rich painterly shading, dramatic golden hour rim light, deep navy blue shadows, warm amber highlights, black, charcoal, navy and gold palette, luxurious quiet power, cinematic, highly detailed. "
       "No text, no letters, no logo, no watermark. ")
FACE = ART + ("Tight close-up portrait, the head fills most of the frame, three-quarter view, looking at viewer, composed and confident. Softly blurred dark luxury alpine interior behind, a tall window "
              "with snowy mountains at sunset. The person: ")
HERO = ("a handsome 42 year old former Wall Street financier, swept back wavy dark brown hair, groomed stubble beard, strong jaw")
CHIC = HERO + ", black tortoiseshell sunglasses, black wool overcoat over a black suit and open white shirt, steel wristwatch"
VIC = "a brilliant 38 year old French woman, private equity partner, dark blonde hair in a sleek low bun, black tailored blazer over a black silk top, thin gold necklace"
VILLAGE = ("a luxury alpine ski resort at sunset, modern timber and glass chalets with glowing windows, snowy fir trees, a gondola lift, majestic snowy mountains, orange and deep blue sky")
P = {k: (FACE + v, 512, 512) for k, v in GENS.items()}
P["victoire"] = (FACE + VIC + ", sharp intelligent gaze, discreet confident half smile", 512, 512)
P["victoire_joie"] = (FACE + VIC + ", warm genuine open smile, sparkling eyes", 512, 512)
P["victoire_grave"] = (FACE + VIC + ", serious concerned look, closed lips, slight frown", 512, 512)
LIEU = ("Architectural landscape illustration, premium semi-realistic painting with confident precise linework, rich painterly shading, warm golden hour light, deep navy blue shadows, glowing amber windows, "
        "navy and gold palette, luxurious, cinematic, highly detailed. Deserted wide establishing shot of ")      # sans « personnages » : sinon le modèle en ajoute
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
    P["dom_" + k] = (LIEU + v + ". Unoccupied property, architecture and landscape only.", 576, 384)
SALLE = ("Wide shot. A prestigious dark auction room, black marble, walnut panelling, brass lamps, a tall window showing snowy mountains at sunset. In the center, behind a polished rostrum, a distinguished 50 year old "
         "woman auctioneer with dark hair in a neat French twist, black tailored suit, white silk scarf, %s. In the foreground, seen from behind in silhouette, seated wealthy bidders in dark suits, %s.")
SC = {
    "prologue": "Wide shot. Night, a dark corner office at the top of a New York skyscraper, floor to ceiling windows, glittering Manhattan skyline. Seen from behind, " + HERO + " in a black suit stands facing the window, one hand in his pocket. On the desk, trading screens with abstract falling light, an open empty cardboard box and a glass of whisky.",
    "achat": "Medium shot. In front of a luxurious snowy timber and stone chalet with lit windows at dusk, " + VIC + " and a camel coat, hands a set of keys to " + CHIC + ". A plain black car without any badge far behind them, snowy alpine village, sunset.",
    "batir": "Medium shot. At dusk on a snowy building site overlooking an alpine valley, " + CHIC + " and " + VIC + " lean over an architectural scale model of modern chalets on a table, a crane and a half built timber chalet behind.",
    "ski": "Medium shot. " + HERO + " in a sleek black ski suit, mirrored ski goggles pushed on his hair, holds his skis on a terrace above a perfectly groomed ski slope at golden hour, a gondola lift and skiers behind, village below.",
    "chapitre1": "Wide shot. Seen from behind, " + CHIC + " stands beside an unbranded black car on a snowy mountain road at blue hour, looking down at a tiny sleepy alpine hamlet with only a few lit windows, majestic mountains, last orange light.",
    "chapitre2": "Medium shot. " + CHIC + ", holds an espresso cup on a balcony, behind him a busy chairlift station on opening day, crowds of skiers queueing, groomed slopes, bright golden morning light.",
    "chapitre3": "Medium shot. In a dark private club with a fireplace, a powerful 60 year old businessman, swept-back silver hair, navy double-breasted suit, burgundy tie, sits in a black leather armchair and slides a contract folder across a low table toward the viewer, cold half smile, mountains at night through the window.",
    "chapitre4": "Medium shot. Winter without snow: brown bare grassy ski slopes and a still chairlift under a heavy grey sky. On a terrace, " + HERO + " in a black overcoat, serious, and " + VIC + ", worried, look at a tablet with a falling red curve.",
    "chapitre5": "Wide shot. A lively chic terrace of a mountain restaurant at the foot of ski slopes at golden hour, elegant families and skiers at wooden tables, gondola cabins above, snowy peaks, " + HERO + " in a black turtleneck greets guests.",
    "chapitre6": "Medium shot. Gala night on a terrace above an illuminated alpine resort, " + HERO + " in a black tuxedo raises a champagne flute beside " + VIC + " in a black evening dress, golden fireworks above the peaks, a torchlight descent on the slopes, a helicopter far away.",
    "salle": SALLE % ("raising a gavel, commanding look", "one of them raising a round blank white bidding paddle"),
    "salle_adjuge": SALLE % ("striking the gavel down, satisfied smile", "applauding"),
}
for k, v in SC.items():
    P["sc_" + k] = (ART + v, 800, 640 if k.startswith("salle") else 576)
P["titre_portrait"] = (ART + "Vertical composition. In the lower part, " + CHIC + ", stands on a terrace, three-quarter view seen from the waist up, looking away to the right toward the horizon, holding a champagne flute. Behind him " + VILLAGE
                       + ". Large empty deep blue evening sky filling the top third.", 704, 1408)
P["titre_paysage"] = (ART + "Wide composition. On the left third, " + CHIC + ", stands on a terrace, three-quarter view seen from the waist up, looking away to the right toward the horizon, holding a champagne flute. On the right " + VILLAGE
                      + ". Empty deep blue evening sky above.", 1216, 704)
