# RogueTips

**Everything a Rogue needs, in one addon: opener macros, one-click lockboxes, a Pick Pocket journal, a lockpicking map that follows your skill, and damage numbers you can read at a glance.**

RogueTips is built for **WoW Forever**. Every module can be configured from a single movable settings window (`/roguetips`), in **English or French**.

---

## Opener macros

RogueTips creates ready-to-use stealth macros for your action bars:

- **Ambush, Garrote, Cheap Shot, Sinister Strike**: cast Pick Pocket first, then the opener, and enter Stealth when out of it.
- **Sap and Blind**: Pick Pocket first, then the spell on your mouseover enemy (or your target), and Stealth when out of it.
- **Pick Pocket** and **Ranged**.

Missing macros are created at login. Macros you have edited yourself are **never overwritten**. The settings window shows each macro's content and status (missing, up to date, edited by you), with a button to create or rewrite them one by one.

## Right-click Pick Lock

Right-click a **locked lockbox in your bags** to cast Pick Lock on it. No more opening the spellbook and dragging the spell onto the box.

## Pick Pocket history

Every successful Pick Pocket is logged, with its money and loot:

- **A small window** with three tabs: recent steals, statistics (session money, total money, average per steal) and a loot recap with item counts. Hover the title to see your session and total money.
- **The Thief's Journal**: a large window with every session, its money, duration and loot. Old sessions are archived by month.
- **Fully customizable**: size, transparency, shown elements, compact mode, lock, fade on hover, auto-close. Settings are saved in **profiles shared between characters**.

## Lockpicking map

Find where to level Lockpicking, and see what you have already opened:

- **Spots on the world map**: lockboxes, locked doors and Pick Pocket targets that drop junkboxes, from Alther's Mill to Blackrock Depths.
- **Colored by your current skill**:
  - **green**: raises your skill now;
  - **red**: your skill is still too low;
  - **grey**: no more points to gain.
- **Hover a spot** for its sources, skill range, character level, dangers (elites, underwater, dungeon) and known loot.
- **Automatic records**: where you opened chests and what they contained, and where you stole junkboxes, with the target and its level. Opened chests are greyed out on the map until they respawn.
- **Spot grid** in the settings, with a zoomed map of each spot. Three display modes: useful spots, all spots, or useful spots plus the next one to unlock.
- **Movable panel on the world map** listing where to level right now. Hidden in dungeons, raids and battlegrounds, and can be turned off.
- **Works with OpenMap**: spots follow its seamless world map.

## Poisons

Never fight with an empty weapon again:

- **Status icons for both weapons**: current poison, time and charges left, red when low. In a row or a column, **movable in Edit Mode**.
- **One click per weapon**: a button (and a "Poisons" macro for your action bar) applies your set's poison to the weapon that needs it, main hand then off hand.
- **Poison sets**: for example Instant Poison on the main hand, Deadly Poison on the off hand. Create them without applying anything, share them with a **code**, use them on all your characters.
- **Your rules**: reapply only under X minutes or Y charges left; use the strongest rank, the weakest, or the one you have the most of.
- **Alert with sound** in arenas, battlegrounds, raids and dungeons when a weapon lacks poison (sound and volume can be changed).
- **Stock and reagents**: poisons in your bags by rank, a Craft button, and automatic reagent buying at the poison vendor up to the amounts you choose.

## Damage numbers

Floating combat numbers styled by **damage type**, so you can tell a crit, a poison tick and a parry apart instantly:

- **34 types**: white hits, abilities, bleeds, poisons, critical hits, and every avoidance (miss, dodge, parry, block, resist, absorb, immune...).
- For each type: **color, size, bold, icon and animation**, with a **live in-game preview**.
- Option to hide the default Blizzard numbers.

*Limits from the game: the source of a hit and the spell name are not available to addons, so all poisons share the Nature school.*

## Commands

| Command | Effect |
|---|---|
| `/roguetips` | Open the settings window |
| `/roguetips macros` | Rebuild all macros |
| `/roguetips crochetage` | Print the recommended lockpicking spots in chat |
| `/roguetips poisons` | Open the Poisons window |
| `/sh` | Show or hide the Pick Pocket window |
| `/sh journal` | Open the Thief's Journal |
| `/sh minimap` | Show or hide its minimap icon |
| `/rtdmg` | Turn the damage numbers on or off |
| `/rtdmg options` | Open the damage numbers settings |

The RogueTips minimap icon opens the settings (left-click), the Pick Pocket window (Shift + left-click) or the Thief's Journal (right-click), and can be dragged around the minimap.

## Feedback

Found a bug, or a lockpicking spot in the wrong place? Open an issue on GitHub: **https://github.com/GabrielBlondeau-Kirby/RogueTips/issues**. For a misplaced spot, the zone and the coordinates where it should be are enough to fix it.

---

# Français

**Tout ce qu'il faut à un voleur, dans un seul addon : macros d'ouverture, coffres crochetés en un clic, journal du Vol à la tire, carte du crochetage qui suit votre compétence, et chiffres de dégâts lisibles d'un coup d'œil.**

RogueTips est conçu pour **WoW Forever**. Chaque module se règle dans une seule fenêtre déplaçable (`/roguetips`), en **français ou en anglais**.

- **Macros d'ouverture** : Embuscade, Garrot, Coup bas, Attaque pernicieuse (Vol à la tire puis l'ouverture, Camouflage si besoin), Assommer et Cécité sur l'ennemi survolé, Vol à la tire et Tir à distance. Créées à la connexion si elles manquent, **jamais réécrites** si vous les avez modifiées. Aperçu et statut de chaque macro dans les réglages.
- **Crochetage au clic droit** sur les coffres verrouillés du sac.
- **Historique du Vol à la tire** : petite fenêtre à trois onglets (vols récents, statistiques, butin) et grand **Journal du voleur** avec toutes les sessions, archivées par mois. Taille, transparence, éléments affichés, mode compact, **profils partagés entre personnages**.
- **Carte du crochetage** : spots de coffres, de portes et de vol à la tire sur la carte du monde, en **vert** (fait progresser), **rouge** (compétence trop faible) ou **gris** (plus de points). Relevés automatiques des coffres ouverts et des coffrets volés, coffres grisés jusqu'à leur réapparition, grille des spots dans les réglages, encart déplaçable sur la carte (masqué en instance). **Compatible OpenMap.**
- **Poisons** : icônes d'état des deux armes (temps et charges, déplaçables dans le Mode Édition), un clic par arme pour appliquer le poison du set, sets avec **code de partage**, seuils de réapplication, choix du rang, alerte sonore en arène, champ de bataille, raid et donjon, stock, bouton Fabriquer et achat automatique des composants.
- **Chiffres de dégâts** selon 34 types de coups : couleur, taille, gras, icône et animation réglables, avec **aperçu en jeu**.

Commandes : `/roguetips` (réglages), `/sh` (fenêtre du Vol à la tire), `/sh journal` (Journal du voleur), `/rtdmg` (chiffres de dégâts).

Un bug, un spot mal placé ? Ouvrez une issue sur GitHub : **https://github.com/GabrielBlondeau-Kirby/RogueTips/issues**.
