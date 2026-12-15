# Sortir une version

1. Ajouter en haut de `CHANGELOG.md` une section `## X.Y.Z` qui décrit les changements.
2. Fusionner sur main, puis poser et pousser le tag :
   `git tag -a vX.Y.Z -m "RogueTips X.Y.Z"` puis `git push origin vX.Y.Z`
   (suffixe `-beta` ou `-alpha` pour une version de test : `v1.0.0-beta`).
3. Le workflow `release` (GitHub Actions) vérifie la syntaxe Lua puis lance le packager de BigWigs
   (comme DrinkZis et FeedMePLZ) : il construit le zip d'après `.pkgmeta`, crée la release GitHub
   et l'envoie sur CurseForge (projet 1872874 du `.toc`, changelog tiré de `CHANGELOG.md`).

## Clé CurseForge (une seule fois)

1. Sur CurseForge : avatar → *My API Tokens* (https://legacy.curseforge.com/account/api-tokens) → créer un jeton.
2. Sur GitHub : dépôt → *Settings* → *Secrets and variables* → *Actions* → *New repository secret*,
   nom `CF_API_KEY`, valeur le jeton.
