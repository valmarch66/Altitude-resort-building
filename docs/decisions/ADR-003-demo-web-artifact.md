# ADR-003 — Démo web hébergée en Artifact
Date : 2026-12-03 · Statut : accepté

Contraintes de l'hébergement : 15 Mo par binaire, types servis limités (.wasm oui mais 39 Mo, .pck/.gz non).
Solution : `tools/pack_web.py` compresse le wasm (gzip, ~10 Mo), encode wasm et pck en base64 dans des .txt, et injecte un intercepteur fetch qui les décode côté navigateur (DecompressionStream). Taille servie ~13,4 Mo.
Limite : si le wasm grossit au-delà d'~11 Mo compressé, il faudra une compilation Godot allégée (modules inutiles retirés) ou un autre hébergeur.
