# ADR-002 — Renderer Compatibility (OpenGL ES 3 / WebGL 2) partout
Date : 2026-12-03 · Statut : accepté, à réévaluer avant la sortie

Constat : dans le conteneur, seul le rendu logiciel est disponible ; le renderer Mobile (Vulkan via lavapipe) y produit des ombres fausses, alors que Compatibility et Forward+ sont corrects. L'export web n'existe qu'en Compatibility.
Décision : Compatibility sur toutes les cibles → un seul rendu, vérifiable ici, identique en démo web sur iPhone, et le plus léger pour l'entrée de gamme.
Coût : pas de SSAO/SSR/brouillard volumétrique ; acceptable pour un style low-poly stylisé (lumière, ombres, glow, brouillard de profondeur disponibles).
Réévaluation : tester le renderer Mobile sur un vrai iPhone avant la sortie.
