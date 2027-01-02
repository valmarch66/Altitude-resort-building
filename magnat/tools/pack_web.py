#!/usr/bin/env python3
"""Prépare l'export web pour l'hébergement en Artifact (15 Mo par fichier binaire,
types servis limités : pas de .pck ni de .gz).

- index.wasm  -> gzip -> base64 -> index.wasm.gz.b64.txt (≈ 13 Mo)
- index.pck   -> base64 -> index.pck.b64.txt + index.pck2.b64.txt (deux moitiés, 32 Mio au plus par fichier)
Un intercepteur fetch injecté dans index.html décode et décompresse dans le navigateur
(DecompressionStream : Safari iOS 16.4+, Chrome 80+).
Usage : python3 tools/pack_web.py build/web
"""
import base64
import json
import gzip
import pathlib
import sys

SHIM = """<script>
(() => {
  const nativeFetch = window.fetch.bind(window);
  window.fetch = (input, init) => {
    const url = typeof input === 'string' ? input : (input && input.url) || '';
    // Téléchargement suivi octet par octet (tailles connues à l'empaquetage) pour la jauge de la salle d'attente.
    const SIZES = %%SIZES%%;
    const got = {};
    const report = (label) => {
      let a = 0, t = 0;
      for (const k in SIZES) { t += SIZES[k]; a += Math.min(got[k] || 0, SIZES[k]); }
      if (window.altitudeDownload) window.altitudeDownload(t ? a / t : 0, label);
    };
    const readText = (r, key) => {
      if (!r.body || !r.body.getReader) return r.text();
      window.altitudeDownloadActive = true;
      const reader = r.body.getReader();
      const chunks = [];
      const pump = () => reader.read().then(({ done, value }) => {
        if (done) return;
        chunks.push(value);
        got[key] = (got[key] || 0) + value.length;
        report('Montée des cabines');
        return pump();
      });
      return pump().then(() => new Blob(chunks).text());
    };
    const decode = (txtUrl) => nativeFetch(txtUrl, init).then((r) => {
      if (!r.ok) throw new Error('chargement impossible : ' + txtUrl + ' (' + r.status + ')');
      return readText(r, txtUrl.replace(/^.*\\//, '').replace(/\\?.*$/, ''));
    }).then(async (b64) => {
      if (window.altitudeDownload && Object.keys(SIZES).every((k) => (got[k] || 0) >= SIZES[k])) report('Préparation des cabines');
      // Décodage par tranches (multiples de 4 caractères) : la page garde la main entre deux.
      b64 = b64.trim();
      const pad = b64.endsWith('==') ? 2 : b64.endsWith('=') ? 1 : 0;
      const bytes = new Uint8Array(b64.length / 4 * 3 - pad);
      for (let at = 0, o = 0; at < b64.length; at += 1 << 20) {
        const bin = atob(b64.slice(at, at + (1 << 20)));
        for (let i = 0; i < bin.length; i++) bytes[o++] = bin.charCodeAt(i);
        await new Promise((ok) => setTimeout(ok, 0));
      }
      return bytes;
    });
    if (/index\\.wasm(\\?|$)/.test(url)) {
      return decode(url.replace(/index\\.wasm/, 'index.wasm.gz.b64.txt')).then((bytes) => {
        const body = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
        return new Response(body, { status: 200, headers: { 'Content-Type': 'application/wasm' } });
      });
    }
    if (/index\\.pck(\\?|$)/.test(url)) {
      // Deux moitiés : l'hébergement limite chaque fichier à 32 Mio.
      return Promise.all(['index.pck.b64.txt', 'index.pck2.b64.txt'].map((n) => decode(url.replace(/index\\.pck/, n)))).then((parts) =>
        new Response(new Blob(parts), { status: 200, headers: { 'Content-Type': 'application/octet-stream' } }));
    }
    return nativeFetch(input, init);
  };
})();
</script>
"""


def hero(text: str) -> str:
    """Tableau de l'accueil et police du titre, intégrés à la page : ils s'affichent avant tout téléchargement."""
    here = pathlib.Path(__file__).resolve().parent.parent
    b64 = lambda p: base64.b64encode(p.read_bytes()).decode()
    info = json.loads((here / "assets/hero/hero.json").read_text())
    g = info["gondole"]
    g["img"] = "data:image/webp;base64," + b64(here / "assets/hero/gondole.webp")
    for mode in ("portrait", "paysage"):
        d = info[mode]
        for part in ("fond", "village"):
            d[part] = "data:image/webp;base64," + b64(here / f"assets/hero/{mode}_{part}.webp")
    return text.replace("%%HERO%%", json.dumps(info, separators=(",", ":"))).replace("%%TITLE_FONT%%", b64(here / "web/titre.woff2"))


def main(out_dir: str) -> None:
    d = pathlib.Path(out_dir)
    wasm = d / "index.wasm"
    gz = d / "index.wasm.gz.b64.txt"
    gz.write_bytes(base64.b64encode(gzip.compress(wasm.read_bytes(), compresslevel=9, mtime=0)))
    wasm.unlink()
    pck = d / "index.pck"
    raw = pck.read_bytes()
    half = len(raw) // 2
    parts = {"index.pck.b64.txt": raw[:half], "index.pck2.b64.txt": raw[half:]}
    for name, data in parts.items():
        (d / name).write_bytes(base64.b64encode(data))
    pck.unlink()
    html = d / "index.html"
    text = html.read_text(encoding="utf-8")
    text = hero(text)
    sizes = {"index.wasm.gz.b64.txt": gz.stat().st_size, **{n: (d / n).stat().st_size for n in parts}}
    shim = SHIM.replace("%%SIZES%%", json.dumps(sizes))
    marker = '<script src="index.js"></script>'
    if "altitudeDownload" not in text or "const SIZES" not in text:
        if marker not in text:
            sys.exit("marqueur index.js introuvable dans index.html")
        text = text.replace(marker, shim + marker)
    html.write_text(text, encoding="utf-8")
    print(f"wasm compressé : {gz.stat().st_size / 1e6:.1f} Mo")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "build/web")
