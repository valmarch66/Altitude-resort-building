#!/usr/bin/env python3
"""Prépare l'export web pour l'hébergement en Artifact (15 Mo par fichier binaire,
types servis limités : pas de .pck ni de .gz).

- index.wasm  -> gzip -> base64 -> index.wasm.gz.b64.txt (≈ 13 Mo)
- index.pck   -> base64 -> index.pck.b64.txt
Un intercepteur fetch injecté dans index.html décode et décompresse dans le navigateur
(DecompressionStream : Safari iOS 16.4+, Chrome 80+).
Usage : python3 tools/pack_web.py build/web
"""
import base64
import gzip
import pathlib
import sys

SHIM = """<script>
(() => {
  const nativeFetch = window.fetch.bind(window);
  window.fetch = (input, init) => {
    const url = typeof input === 'string' ? input : (input && input.url) || '';
    const decode = (txtUrl) => nativeFetch(txtUrl, init).then((r) => {
      if (!r.ok) throw new Error('chargement impossible : ' + txtUrl);
      return r.text();
    }).then((b64) => {
      const bin = atob(b64.trim());
      const bytes = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
      return bytes;
    });
    if (/index\\.wasm(\\?|$)/.test(url)) {
      return decode(url.replace(/index\\.wasm/, 'index.wasm.gz.b64.txt')).then((bytes) => {
        const body = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
        return new Response(body, { status: 200, headers: { 'Content-Type': 'application/wasm' } });
      });
    }
    if (/index\\.pck(\\?|$)/.test(url)) {
      return decode(url.replace(/index\\.pck/, 'index.pck.b64.txt')).then((bytes) =>
        new Response(bytes, { status: 200, headers: { 'Content-Type': 'application/octet-stream' } }));
    }
    return nativeFetch(input, init);
  };
})();
</script>
"""


def main(out_dir: str) -> None:
    d = pathlib.Path(out_dir)
    wasm = d / "index.wasm"
    gz = d / "index.wasm.gz.b64.txt"
    gz.write_bytes(base64.b64encode(gzip.compress(wasm.read_bytes(), compresslevel=9, mtime=0)))
    wasm.unlink()
    pck = d / "index.pck"
    (d / "index.pck.b64.txt").write_bytes(base64.b64encode(pck.read_bytes()))
    pck.unlink()
    html = d / "index.html"
    text = html.read_text(encoding="utf-8")
    marker = '<script src="index.js"></script>'
    if SHIM not in text:
        if marker not in text:
            sys.exit("marqueur index.js introuvable dans index.html")
        text = text.replace(marker, SHIM + marker)
    html.write_text(text, encoding="utf-8")
    print(f"wasm compressé : {gz.stat().st_size / 1e6:.1f} Mo")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "build/web")
