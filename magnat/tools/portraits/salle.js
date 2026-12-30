// La salle des ventes, dans le style des portraits : baie sur les cimes au couchant, pupitre, commissaire-priseuse, public de dos.
const { Pen, mix, mul, skinTones } = require("./trait"), H = require("./habits"), { rect, poly } = H;

function back(c, x, y, s, hair, coat, kind) {   // un spectateur vu de dos
	const p = (l) => l.map(([a, b, z]) => (z ? [x + a * s, y + b * s, 1] : [x + a * s, y + b * s]));
	c.fill(p([[-34, 60, 1], [-30, 110], [-110, 130], [-150, 200], [-160, 400, 1], [160, 400, 1], [150, 200], [110, 130], [30, 110], [34, 60, 1]]), coat);
	c.fill(p([[60, 118, 1], [110, 130], [150, 200], [160, 400, 1], [118, 400, 1], [112, 220]]), mix(coat, "#ffb765", 0.4));
	c.fill(p([[-60, 104, 1], [0, 134], [60, 104, 1], [40, 160], [0, 172], [-40, 160]]), mul(coat, "#6a5a78", 0.8));
	if (kind === "bun") c.fill(p([[-34, -96], [0, -122], [36, -96], [34, -62], [-32, -62]]), mix(hair, "#ffb765", 0.12));
	const head = kind === "long" ? [[0, -84], [58, -62], [76, 0], [80, 90], [64, 136], [-64, 136], [-80, 90], [-76, 0], [-58, -62]] : [[0, -80], [54, -60], [70, 0], [58, 56], [34, 88], [-34, 88], [-58, 56], [-70, 0], [-54, -60]];
	c.fill(p(head), hair);
	c.fill(p([[20, -78, 1], [56, -58], [74, 0], [66, 56], [44, 84, 1], [50, 20], [44, -36]]), mix(hair, "#ffb765", 0.4));
	c.brush(p([[-40, -30], [-20, 20], [-24, 74]]), mul(hair, "#4a3a55", 0.8), 7 * s, 0.6).brush(p([[10, -40], [18, 20], [8, 80]]), mul(hair, "#4a3a55", 0.8), 7 * s, 0.6);
}

function room(bust, down) {
	const c = new Pen(), wall = "#1f4a4a", wood = "#6b3a28", brass = "#e0a63c";
	c.raw(`<defs><linearGradient id="soir" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#34597a"/><stop offset=".45" stop-color="#e58a62"/><stop offset=".8" stop-color="#ffd894"/></linearGradient>
<linearGradient id="chaud" x1="1" y1="0" x2="0" y2=".6"><stop offset="0" stop-color="#ffcf7a" stop-opacity=".30"/><stop offset=".6" stop-color="#ffcf7a" stop-opacity="0"/><stop offset="1" stop-color="#1a1034" stop-opacity=".28"/></linearGradient>
<clipPath id="baie"><path d="M250,560V210a300,190 0 0 1 600,0V560Z"/></clipPath></defs>`);
	c.raw(rect(0, 0, 1100, 880, wall));
	for (let i = 0; i < 8; i++) c.raw(rect(i * 150 - 20, 0, 60, 880, mix(wall, "#2f6a64", 0.35)));
	// Baie et paysage.
	c.raw(`<path d="M228,575V210a322,212 0 0 1 644,0V575Z" fill="${brass}"/><path d="M240,570V210a310,200 0 0 1 620,0V570Z" fill="${mul(brass, "#8a6a4a", 0.7)}"/><g clip-path="url(#baie)"><rect width="1100" height="600" fill="url(#soir)"/><circle cx="735" cy="250" r="46" fill="#fff0c4"/><circle cx="735" cy="250" r="70" fill="#fff0c4" opacity=".2"/>`);
	c.raw(`<g transform="translate(1100 0) scale(-1 1)">`);
	H.peak(c, 780, 110, 330, 420, "#ffe6c4", "#8c5a72"); H.peak(c, 330, 210, 300, 330, "#f2b48c", "#7a4a68"); H.peak(c, 580, 270, 200, 260, "#f6c49c", "#84506c");
	c.raw("</g>");
	H.ridge(c, 505, "#3a3454", 2, 44);
	c.raw("</g>");
	for (const x of [440, 650]) c.raw(rect(x, 20, 9, 545, mul(brass, "#b08a5a", 0.7)));
	c.raw(rect(240, 300, 620, 8, mul(brass, "#b08a5a", 0.7)));
	// Rideaux.
	for (const [x, d] of [[120, 1], [980, -1]]) {
		const q = (a, y) => [x + a * d, y];
		c.fill([q(-70, -10).concat(1), q(180, -10).concat(1), q(150, 160), q(70, 340), q(10, 420, 1), q(20, 600).concat(1), q(-80, 600).concat(1)], d > 0 ? "#7c2430" : "#a83440");
		for (const a of [-40, 0, 44, 90]) c.brush([q(a, -10), q(a - 6, 180), q(a * 0.3 - 20, 420)], "#541624", 16, 0.55);
		c.fill([q(-80, 404), q(30, 396), q(34, 424), q(-80, 434)], brass);
	}
	// Boiseries.
	c.raw(rect(0, 575, 1100, 305, wood) + rect(0, 575, 1100, 14, mix(wood, "#ffb765", 0.4)));
	for (let i = 0; i < 6; i++) c.raw(rect(24 + i * 186, 620, 146, 230, mul(wood, "#8a6a7a", 0.7)) + rect(24 + i * 186, 620, 146, 7, mul(wood, "#4a3a4a", 0.9)) + rect(163 + i * 186, 620, 7, 230, mix(wood, "#ffb765", 0.3)));
	// Commissaire-priseuse.
	c.raw(`<g transform="translate(782 146) scale(-0.5 0.5)">${bust}</g>`);
	const k = skinTones("#e9bd9f"), coat = "#1d1b26", lit = mix(coat, "#ffb765", 0.28);
	if (down) {
		c.fill([[392, 560], [352, 610], [350, 660], [400, 664], [470, 640], [470, 560]], coat).brush([[370, 600], [360, 640], [384, 656]], lit, 8, 0.7);
		c.fill([[330, 628], [356, 618], [376, 640], [364, 664], [334, 664]], k.base).fill([[330, 640], [340, 664], [364, 664], [350, 650]], k.shade);
		mallet(c, 356, 640, -78);
	} else {
		c.fill([[440, 540, 1], [392, 566], [346, 530], [322, 440], [318, 386, 1], [366, 380, 1], [380, 440], [410, 486], [470, 500, 1]], coat).brush([[336, 400], [344, 480], [376, 540]], lit, 9, 0.7);
		c.fill([[318, 388, 1], [366, 382, 1], [364, 366, 1], [318, 372, 1]], "#fbf6ec");
		c.fill([[320, 370], [316, 336], [336, 318], [362, 326], [366, 368]], k.base).fill([[320, 370], [316, 336], [328, 326], [334, 370]], k.shade).brush([[338, 334], [352, 338], [362, 334]], k.deep, 4, 0.7);
		mallet(c, 336, 318, 14);
	}
	// Pupitre.
	c.raw(poly([[250, 660], [850, 660], [880, 700], [220, 700]], mix(wood, "#ffb765", 0.45)) + rect(220, 700, 660, 16, mul(wood, "#8a5a5a", 0.7)) + rect(262, 716, 576, 170, mix(wood, "#8a4a30", 0.6)));
	for (const x of [286, 646]) c.raw(rect(x, 742, 168, 150, mul(wood, "#a07a80", 0.7)));
	c.raw(rect(478, 742, 144, 150, mul(wood, "#a07a80", 0.7)) + `<circle cx="550" cy="800" r="38" fill="${brass}"/><circle cx="550" cy="800" r="29" fill="${mul(brass, "#9a7a5a", 0.6)}"/>` + poly([[526, 814], [544, 784], [552, 796], [560, 786], [576, 814]], "#fff0c8"));
	c.raw(rect(330, 648, 56, 13, "#3a1e18"));
	// Lampe de bureau.
	c.line([[780, 660], [784, 610], [760, 590]], brass, 7).raw(poly([[712, 596], [790, 580], [796, 604], [718, 616]], "#1f6b57"));
	// Public.
	back(c, 120, 742, 0.8, "#2b1d1a", "#2f4c6e", "court");
	back(c, 300, 790, 0.72, "#c6c2c0", "#27506b", "bun");
	back(c, 790, 780, 0.74, "#8e3b1f", "#1f6b57", "long");
	// Panneau levé.
	c.fill([[906, 900, 1], [900, 780], [914, 700], [944, 700], [958, 790], [980, 900, 1]], "#7a4a2e").fill([[912, 704], [912, 676], [930, 664], [948, 678], [946, 706]], k.base);
	c.line([[930, 690], [930, 610]], "#4a2a1c", 10).raw(`<circle cx="930" cy="566" r="50" fill="#fbf6ec"/><circle cx="930" cy="566" r="50" fill="none" stroke="${brass}" stroke-width="6"/>`);
	c.fill([[962, 526], [980, 566], [956, 606], [926, 616], [950, 566]], "#d9cfe0", 0.55);
	back(c, 1020, 752, 0.8, "#3a2620", "#6b4a33", "court");
	return `<svg xmlns="http://www.w3.org/2000/svg" width="1100" height="880" viewBox="0 0 1100 880">${c.s}<rect width="1100" height="880" fill="url(#chaud)"/></svg>`;
}

function mallet(c, x, y, a) {
	c.raw(`<g transform="translate(${x} ${y}) rotate(${a})"><rect x="-4" y="-52" width="11" height="64" rx="5" fill="#8a5232"/><rect x="-46" y="-92" width="96" height="46" rx="9" fill="#a8623a"/><rect x="-46" y="-70" width="96" height="24" rx="9" fill="#6b3a28"/><rect x="-30" y="-92" width="8" height="46" fill="#e0a63c"/><rect x="26" y="-92" width="8" height="46" fill="#e0a63c"/></g>`);
}
module.exports = { room };
