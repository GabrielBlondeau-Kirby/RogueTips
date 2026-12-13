# Sortir une version

1. Ajouter en haut de `CHANGELOG.md` une section `## X.Y.Z` qui décrit les changements (obligatoire pour CurseForge).
2. Fusionner sur main, puis poser et pousser le tag :
   `git tag -a vX.Y.Z -m "RogueTips X.Y.Z"` puis `git push origin vX.Y.Z`
   (suffixe `-beta` ou `-alpha` pour une version de test : `v1.0.0-beta`).
3. Le workflow `release` (GitHub Actions) vérifie la syntaxe Lua, construit `RogueTips-vX.Y.Z.zip`,
   crée la release GitHub et, si le secret `CF_API_KEY` existe, envoie le zip sur CurseForge
   (projet 1872874, version du jeu tirée de l'Interface du .toc).

## Clé CurseForge (une seule fois)

1. Sur CurseForge : avatar → *My API Tokens* (https://legacy.curseforge.com/account/api-tokens) → créer un jeton.
2. Sur GitHub : dépôt → *Settings* → *Secrets and variables* → *Actions* → *New repository secret*,
   nom `CF_API_KEY`, valeur le jeton.

Sans ce secret, le tag crée seulement la release GitHub : le zip s'y télécharge et s'envoie à la main.

## À la main

`python -P tools/release/build.py vX.Y.Z` construit le zip dans `dist/` ;
`CF_API_KEY=... python -P tools/release/curseforge.py vX.Y.Z --dry-run` vérifie l'envoi sans rien publier.
