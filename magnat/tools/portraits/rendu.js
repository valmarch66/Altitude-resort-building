// Dessine les portraits : node tools/portraits/rendu.js <dossier> [noms séparés par des virgules]
// Demande Chromium par playwright (déjà installé). Les images finales passent ensuite par planche.py (palette, poids).
const { chromium } = require("playwright"), fs = require("fs"), path = require("path");
const T = require("./trait"), G = require("./gens");

// Buste seul (sans décor), dans le repère de trait.js.
function bust(g) {
	const k = T.skinTones(g.skin), f = new T.Pen(T.shape(g.form));
	g.style.back(f, g.hair, k);
	const n = new T.Pen(), t = new T.Pen(), sc = g.fem ? 0.95 : 1.03;
	T.neck(n, k, g.fem ? -14 : 8 + (g.neckW || 0));
	g.body(t, k);
	n.raw(`<g transform="translate(${g.fem ? 24 : -15} ${(g.fem ? -26 : -78)}) scale(${sc})">${t.s}</g>`);
	const h = new T.Pen(T.shape(g.form));
	T.face(h, k, g);
	if (g.under) g.under(h, k);
	g.style.front(h, g.hair, k);
	if (g.over) g.over(h, k);
	const r = `<g transform="rotate(${g.tilt || 0} 540 700)">`;
	return `${r}${f.s}</g>${n.s}${r}${h.s}</g>`;
}

function svg(id) {
	const g = G[id], b = new T.Pen(), V = g.view || [155, 85, 775];
	g.bg(b);
	// Tout est dessiné tourné vers la gauche puis retourné : dans le jeu, le portrait regarde le texte à sa droite.
	return `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1000 1000"><g transform="translate(1000 0) scale(-1 1)">${b.s}
<defs><linearGradient id="gold" x1="0" y1="0" x2="1" y2=".3"><stop offset="0" stop-color="#ffcf7a" stop-opacity=".26"/><stop offset=".5" stop-color="#ffcf7a" stop-opacity="0"/><stop offset="1" stop-color="#2a1440" stop-opacity=".20"/></linearGradient></defs>
<svg x="0" y="0" width="1000" height="1000" viewBox="${V[0]} ${V[1]} ${V[2]} ${V[2]}">${bust(g)}</svg>
<rect width="1000" height="1000" fill="url(#gold)"/></g></svg>`;
}

(async () => {
	const dir = process.argv[2], only = process.argv[3] ? process.argv[3].split(",") : [...Object.keys(G), "salle", "salle_adjuge"];
	fs.mkdirSync(dir, { recursive: true });
	const br = await chromium.launch(), pg = await br.newPage({ viewport: { width: 1100, height: 1024 } });
	for (const id of only) {
		const room = id.startsWith("salle"), clip = { x: 0, y: 0, width: room ? 1100 : 1024, height: room ? 880 : 1024 };
		await pg.setContent(`<style>body{margin:0}svg{display:block}</style>${room ? require("./salle").room(bust(G.maitre), id === "salle_adjuge") : svg(id)}`);
		await pg.screenshot({ path: path.join(dir, id + ".png"), clip });
	}
	await br.close();
})();
