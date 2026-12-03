# Statut — reprise de session

**Étape en cours : 0 — preuve technique Godot (2026-12-03)**

Fait et vérifié :
- Godot 4.7.2 + modèles d'export installés et fonctionnels dans le conteneur.
- Tests sans écran : 5/5 (RNG déterministe avec valeurs de référence, relief reproductible et réaliste).
- Capture 3D en rendu logiciel (Mesa llvmpipe) : OK en Compatibility et Forward+. Le renderer Mobile sur lavapipe affiche des ombres fausses (tout ombré) → ADR-002.
- Export web (sans threads) : le moteur démarre et rend la scène dans Chromium headless.
- Démo web publiée en Artifact (wasm gzip + base64 en .txt, décodé par un intercepteur fetch) : https://claude.ai/artifact/TKNZ8MqcjJHe6msS5KnqkC — ouverture sur iPhone à confirmer par Valentin.
- Export iOS « projet Xcode seulement » généré depuis Linux (échec seulement faute d'icônes) → build final via Mac dans le cloud.

Bloquant externe : création du dépôt GitHub refusée (403). Valentin doit connecter GitHub ou créer `altitude-resort-builder` (privé).

Prochaine action : retour iPhone de Valentin sur la démo, puis décision go/no-go, puis étape 1 (montagne et ambiance, planche de style).
