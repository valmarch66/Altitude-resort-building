// Boîte à outils du dessin : couleurs, courbes passant par des points, visage de trois quarts.
// Repère : 1000 x 1000, tête tournée vers la gauche, lumière dorée venant de la gauche.
const hex = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
const out = (c) => "#" + c.map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, "0")).join("");
const mix = (a, b, t) => { const x = hex(a), y = hex(b); return out(x.map((v, i) => v + (y[i] - v) * t)); };
const mul = (a, b, t = 1) => { const x = hex(a), y = hex(b); return out(x.map((v, i) => v * (1 - t + (t * y[i]) / 255))); };

// Courbe lisse (Catmull-Rom) par des points [x, y] ; [x, y, 1] marque un angle net.
function curve(pts, closed = true, k = 0.17) {
	const n = pts.length, at = (i) => (closed ? pts[(i + n) % n] : pts[Math.max(0, Math.min(n - 1, i))]);
	const tan = (i) => { const p = at(i); if (p[2]) return [0, 0]; const a = at(i - 1), b = at(i + 1); return [(b[0] - a[0]) * k, (b[1] - a[1]) * k]; };
	const f = (v) => v.toFixed(1);
	let d = `M${f(pts[0][0])},${f(pts[0][1])}`;
	for (let i = 0; i < (closed ? n : n - 1); i++) {
		const p = at(i), q = at(i + 1), t = tan(i), u = tan(i + 1);
		d += `C${f(p[0] + t[0])},${f(p[1] + t[1])} ${f(q[0] - u[0])},${f(q[1] - u[1])} ${f(q[0])},${f(q[1])}`;
	}
	return d + (closed ? "Z" : "");
}

class Pen {
	constructor(warp) { this.warp = warp || ((p) => p); this.s = ""; this.n = 0; this.defs = ""; }
	pts(p) { return p.map((q) => { const r = this.warp(q); return q[2] ? [r[0], r[1], 1] : r; }); }
	fill(p, col, o = 1, extra = "") { this.s += `<path d="${curve(this.pts(p))}" fill="${col}"${o < 1 ? ` opacity="${o}"` : ""} ${extra}/>`; return this; }
	line(p, col, w, o = 1) { this.s += `<path d="${curve(this.pts(p), false)}" fill="none" stroke="${col}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"${o < 1 ? ` opacity="${o}"` : ""}/>`; return this; }
	// Trait de pinceau : épais au milieu, effilé aux deux bouts.
	brush(p, col, w, o = 1, peak = 0.5) {
		const q = this.pts(p), m = [];
		for (let i = 0; i < q.length - 1; i++) for (let t = 0; t < 1; t += 0.25) {
			const a = q[Math.max(0, i - 1)], b = q[i], c = q[i + 1], d = q[Math.min(q.length - 1, i + 2)];
			const h = (j) => 0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t * t * t);
			m.push([h(0), h(1)]);
		}
		m.push(q[q.length - 1]);
		const L = [], R = [];
		m.forEach((v, i) => {
			const a = m[Math.max(0, i - 1)], b = m[Math.min(m.length - 1, i + 1)], dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1, t = i / (m.length - 1);
			const e = Math.pow(t < peak ? t / peak : (1 - t) / (1 - peak), 0.62) * w * 0.5;
			L.push([v[0] - (dy / l) * e, v[1] + (dx / l) * e]); R.unshift([v[0] + (dy / l) * e, v[1] - (dx / l) * e]);
		});
		L[0].push(1); L[L.length - 1].push(1);
		this.s += `<path d="${curve(L.concat(R))}" fill="${col}"${o < 1 ? ` opacity="${o}"` : ""}/>`;
		return this;
	}
	dot(x, y, r, col, o = 1) { const p = this.warp([x, y]); this.s += `<circle cx="${p[0]}" cy="${p[1]}" r="${r}" fill="${col}"${o < 1 ? ` opacity="${o}"` : ""}/>`; return this; }
	raw(x) { this.s += x; return this; }
	// Contour `p` percé d'un trou `q`.
	hole(p, q, col, o = 1) { this.s += `<path fill-rule="evenodd" d="${curve(this.pts(p))}${curve(this.pts(q))}" fill="${col}"${o < 1 ? ` opacity="${o}"` : ""}/>`; return this; }
	// Dessine `fn` à l'intérieur du contour `p`.
	clip(p, fn) { const id = `c${Pen.uid++}`; this.s += `<clipPath id="${id}"><path d="${curve(this.pts(p))}"/></clipPath><g clip-path="url(#${id})">`; fn(this); this.s += "</g>"; return this; }
}
Pen.uid = 0;

const FACE = [[374, 236], [350, 300], [346, 362], [359, 402], [348, 452], [362, 522], [382, 580], [410, 628], [452, 650], [500, 641], [562, 596], [610, 532], [630, 470], [646, 380], [640, 280], [560, 200], [450, 196]];

// Teintes de peau : lumière dorée, base, ombre, ombre profonde.
function skinTones(base) {
	// Peaux foncées : la lumière dore sans griser.
	const dark = 1 - Math.min(1, hex(base)[0] / 215), glow = mix("#ffe2ad", "#ff9d52", Math.min(1, dark * 2.4));
	return { light: mix(mix(base, glow, 0.42 - dark * 0.35), "#ffffff", 0.07 * (1 - dark)), base, shade: mul(base, "#c98a86", 0.72), deep: mul(base, "#8c4a55", 0.86), line: mul(base, "#4a2030", 0.95) };
}

function neck(c, k, w = 0) {
	const N = [[436 - w, 560, 1], [444 - w, 670], [420 - w, 740], [330, 860, 1], [740, 860, 1], [672 + w, 740], [648 + w, 640], [646 + w, 470, 1], [560, 470, 1]];
	c.fill(N, k.shade);
	c.clip(N, () => {
		c.fill([[400 - w, 600, 1], [330, 860, 1], [452, 860, 1], [470, 770], [486, 690], [520, 620, 1]], k.base);
		c.fill([[400, 540, 1], [420, 668, 1], [478, 700], [572, 676], [650, 600], [700, 540, 1], [700, 440, 1]], k.deep, 0.8);
		c.brush([[610, 640], [560, 730], [468, 800]], k.deep, 9, 0.45);
	});
}

// Visage complet. o : réglages du personnage (voir gens.js).
function face(c, k, o) {
	const F = o.fem, A = o.age, lip = o.lip || (F ? mix(k.base, "#a8323c", 0.55) : mul(k.base, "#b0686a", 0.75)), brow = o.brow, eye = o.eye;
	const lash = mix(o.browDark || brow, "#1a0f12", F ? 0.75 : 0.6);
	c.fill(FACE, k.base);
	c.clip(FACE, () => {
		// Plans éclairés : front, pommette, menton.
		c.fill([[340, 200, 1], [330, 660, 1], [440, 660], [462, 618], [440, 585], [510, 540], [548, 470], [560, 425], [556, 360], [566, 290], [530, 190, 1]], k.light);
		// Ombre du côté : tempe, creux de la joue, mâchoire.
		c.fill([[560, 180, 1], [576, 262], [588, 330], [574, 384], [582, 428], [566, 474], [538, 512], [528, 556], [508, 602], [468, 640], [440, 662, 1], [700, 670, 1], [700, 180, 1]], k.shade);
		c.fill([[640, 360, 1], [618, 430], [600, 500], [556, 566], [494, 622], [450, 652, 1], [640, 660, 1], [700, 500, 1]], k.deep, 0.5);
		if (o.blush !== 0) c.brush([[484, 512], [520, 484], [572, 452]], mix(k.base, "#d8553f", 0.45), 44, F ? 0.26 : 0.15, 0.4);
		if (F || o.blush !== 0) c.brush([[388, 506], [368, 484], [346, 452]], mix(k.base, "#d8553f", 0.45), 28, F ? 0.24 : 0.13, 0.4);
	});
	// Orbites.
	c.fill([[456, 380], [500, 362], [556, 372], [572, 400], [552, 424], [500, 432], [466, 424], [452, 404]], k.shade, 0.55 + A * 0.2);
	c.fill([[362, 384], [396, 366], [428, 378], [430, 404], [414, 424], [384, 426], [362, 410]], k.shade, 0.42 + A * 0.2);
	// Nez : flanc à l'ombre, arête en lumière, narines.
	c.fill([[446, 372, 1], [452, 410], [458, 446], [472, 478], [480, 500], [466, 512], [440, 512], [418, 508, 1], [436, 498], [441, 474], [434, 430], [430, 392]], k.shade);
	c.fill([[404, 494], [420, 508], [446, 514], [470, 508], [456, 520], [430, 524], [408, 514]], k.deep, 0.8);
	c.brush([[436, 509], [450, 504], [462, 509]], k.line, 7);
	c.brush([[404, 506], [410, 502], [417, 506]], k.line, 5, 0.9);
	c.brush([[474, 480], [483, 496], [474, 510]], k.line, 4, 0.55);
	c.brush([[424, 398], [424, 440], [414, 478]], mix(k.light, "#ffffff", 0.45), 10, 0.75, 0.75);
	// Bouche.
	const m = o.smile * 7;
	c.fill([[398, 552 - m, 1], [416, 546], [430, 540], [440, 544], [452, 540], [474, 546], [500, 551 - m, 1], [474, 556], [442, 558], [416, 556]], mul(lip, "#c07a80", 0.6));
	c.fill([[402, 553 - m, 1], [420, 557], [444, 559], [476, 556], [497, 552 - m, 1], [478, 572], [446, 580 + (F ? 2 : -3)], [416, 573]], lip);
	c.brush([[396, 551 - m], [418, 555], [442, 558], [474, 555], [504, 549 - m]], mix(k.line, "#1a0a10", 0.4), 5.5);
	c.brush([[420, 567], [436, 570], [452, 569]], mix(lip, "#ffffff", 0.55), 5, F ? 0.75 : 0.35);
	c.brush([[418, 590], [444, 597], [474, 588]], k.shade, 10, 0.75);
	c.brush([[500, 540 - m], [508, 549 - m], [506, 560 - m]], k.shade, 6, 0.8);
	// Yeux.
	const L = (o.lid || 0) + (F ? 1 : 2.5), ex = o.wing ? 6 : 0;
	const eyeAt = (cx, w, near) => {
		const h = w * 0.5, y = 404;
		const shape = [[cx - h, y + 3, 1], [cx - h * 0.45, y - 12 + L], [cx + h * 0.1, y - 15 + L], [cx + h * 0.65, y - 9 + L], [cx + h, y - 1, 1], [cx + h * 0.5, y + 9], [cx - h * 0.1, y + 12], [cx - h * 0.6, y + 9]];
		c.fill(shape, mix("#f4ead9", k.shade, near ? 0.22 : 0.12));
		c.clip(shape, () => {
			const ix = cx - w * 0.07;
			c.raw(`<g>`).dot(ix, y - 1, w * 0.235, mix(eye, "#120a10", 0.55)).dot(ix, y - 1, w * 0.195, eye).dot(ix, y - 1, w * 0.1, "#120c12").raw("</g>");
			c.fill([[cx - h - 4, y - 24, 1], [cx + h + 4, y - 24, 1], [cx + h, y - 4 + L], [cx, y - 9 + L], [cx - h, y - 1 + L]], "#2a1520", 0.35);
			c.dot(ix - w * 0.07, y - 6 + L * 0.4, w * 0.05, "#ffffff", 0.95);
		});
		c.brush([[cx - h - 1, y + 4], [cx - h * 0.45, y - 13 + L], [cx + h * 0.1, y - 16.5 + L], [cx + h * 0.65, y - 10 + L], [cx + h + 3 + (near ? ex : ex * 0.3), y - 3 - ex]], lash, F ? 9.5 : 7, 1, 0.62);
		c.brush([[cx - h * 0.5, y + 12], [cx, y + 14.5], [cx + h * 0.8, y + 6]], k.line, 3.2, 0.55);
		c.brush([[cx - h * 0.8, y - 14], [cx - h * 0.1, y - 27 + L * 0.5], [cx + h * 0.75, y - 19]], k.line, 3.6, 0.6);
		if (A > 0.3) c.brush([[cx - h * 0.6, y + 24], [cx, y + 29], [cx + h * 0.8, y + 20]], k.deep, 4, A * 0.65);
	};
	eyeAt(394, 54, false);
	eyeAt(509, 74, true);
	// Sourcils.
	const B = o.browW || (F ? 13 : 19), by = o.browY || 0, ba = o.browA || 0;
	c.brush([[458, 372 + by + ba], [486, 360 + by], [524, 355 + by - ba * 0.4], [562, 374 + by]], brow, B, 1, 0.34);
	c.brush([[426, 372 + by + ba], [406, 361 + by], [384, 359 + by - ba * 0.4], [360, 374 + by]], brow, B * 0.88, 1, 0.36);
	// Âge : sillons, pattes d'oie, front.
	if (A > 0.25) {
		c.brush([[486, 502], [508, 526], [514, 552]], k.deep, 6, 0.25 + A * 0.45);
		c.brush([[394, 508], [382, 528], [382, 548]], k.deep, 5, 0.2 + A * 0.35);
	}
	if (A > 0.55) {
		c.brush([[566, 396], [580, 392], [592, 384]], k.deep, 4, A * 0.6).brush([[567, 406], [582, 408], [594, 406]], k.deep, 4, A * 0.55);
		c.brush([[388, 318], [440, 308], [520, 316]], k.shade, 5, A * 0.6).brush([[396, 292], [446, 284], [506, 290]], k.shade, 4, A * 0.5);
	}
	// Oreille.
	if (!o.earHidden) {
		const e = [[634, 388], [656, 376], [676, 394], [676, 430], [660, 466], [642, 486], [628, 474]];
		c.fill(e, k.shade);
		c.brush([[644, 398], [662, 396], [664, 424], [650, 450]], k.deep, 7, 0.9);
	}
}
// Morphologie : wide (largeur), jaw (mâchoire), chin (menton), nose (longueur du nez), full (joues), lips (lèvres), noseW (ailes du nez).
function shape(o = {}) {
	const g = (x, y, cx, cy, rx, ry) => Math.exp(-(((x - cx) / rx) ** 2) - ((y - cy) / ry) ** 2);
	return ([x, y, z]) => {
		const t = Math.max(0, Math.min(1, (y - 470) / 130));
		let X = 500 + (x - 500) * (1 + (o.wide || 0)), Y = y;
		X += (x - 465) * (o.jaw || 0) * t;
		X += (x - 470) * (o.full || 0) * g(x, y, 470, 520, 400, 60);
		if (y > 575) Y += (y - 575) * (o.chin || 0);
		Y += (o.nose || 0) * g(x, y, 440, 500, 70, 28);
		Y += (y - 556) * (o.lips || 0) * g(x, y, 445, 556, 80, 28);
		X += (x - 438) * (o.noseW || 0) * g(x, y, 440, 498, 60, 32);
		return z ? [X, Y, 1] : [X, Y];
	};
}
module.exports = { mix, mul, curve, Pen, FACE, skinTones, neck, face, shape };
