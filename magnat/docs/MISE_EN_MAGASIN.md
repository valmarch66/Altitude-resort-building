# Mise en magasin : notice de préparation

**État : rien n'a été compilé ni essayé pour iOS ou Android.** Seule la version navigateur est vérifiée. Les étapes et tarifs ci-dessous sont à relire au moment de s'en servir.

## iPhone (App Store)
1. Compte Apple Developer (payant, à l'année).
2. Un Mac avec Xcode, ou un service de compilation à distance : Godot exporte un projet Xcode, qu'il faut signer et compiler.
3. Dans Godot : modèles d'export 4.7.2, préréglage iOS, identifiant, icône 1024 px, orientation portrait, moteur Compatibility.
4. Essai par TestFlight sur un vrai iPhone : fluidité, chauffe, mémoire, reprise après mise en veille, sauvegarde.
5. Fiche : captures, description, âge, confidentialité.

## Android (Play Store)
1. Compte Google Play (paiement unique) ; un compte personnel récent doit passer un test fermé avant la publication.
2. Godot : SDK Android, clé de signature gardée hors du dépôt (il est public), export `.aab`.

## Essai gratuit puis achat unique
- Proposition : Arcelles jusqu'au rang Village et au niveau 3 de station gratuitement, puis un seul achat qui ouvre tout. Ni publicité, ni monnaie payante.
- Côté code : un seul point de contrôle à créer (« version complète ou non »), lu par les rangs, les niveaux et la région. Pas encore écrit.
- La partie gratuite doit continuer telle quelle après l'achat.

## À régler avant la sortie
- Nom du jeu : recherche de marque.
- Licences : `ASSETS_LICENCES.md` ; droits sur les indices boursiers : `PLACEMENTS.md`.
- Traduction anglaise : les textes sont encore écrits en français directement dans le code, il faut d'abord les sortir dans un fichier de traduction.
- Mesure de fluidité et de mémoire sur de vrais téléphones.
- Les parties faites dans le navigateur ne passent pas automatiquement vers l'application.
