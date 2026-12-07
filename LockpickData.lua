-- Données des spots de crochetage (module LockpickMap.lua).
--
-- Un spot = une zone sur la carte (centre + rayon) avec une liste de sources :
--   chest      : coffres au sol à crocheter
--   door       : portes verrouillées
--   pickpocket : humanoïdes à détrousser pour obtenir des coffrets
-- req / max : compétence où la source commence / cesse de rapporter des points.
-- map : uiMapID de la zone. x, y : centre en % de la carte. r : rayon en fraction de la largeur.
-- faction : "Alliance", "Horde" ou nil (les deux).
--
-- Sources : guides Warcraft Tavern et ConquestCapped pour WoW Forever, qui reprennent
-- les paliers de Classic. Positions approximatives : les relevés en jeu les affinent.
-- Pour fusionner les relevés des joueurs dans une version, ajouter ici des spots
-- ou corriger x, y, req, max.

local _, ns = ...

-- Coffrets obtenus par Vol à la tire : itemID -> compétence requise, fin des points.
-- Tranches de niveau des monstres approximatives (Classic).
ns.lockpickJunkboxes = {
    [16882] = { req = 1,   max = 100, en = "Battered Junkbox" },
    [16883] = { req = 70,  max = 175, en = "Worn Junkbox" },
    [16884] = { req = 175, max = 250, en = "Sturdy Junkbox" },
    [16885] = { req = 250, max = 300, en = "Heavy Junkbox" },
}

local function Box(id) return ns.lockpickJunkboxes[id] end

-- Source vol à la tire : mobs (fr, en), niveaux des monstres, coffret attendu.
local function Pick(fr, en, lo, hi, boxID)
    local b = Box(boxID)
    return { kind = "pickpocket", fr = fr, en = en, lo = lo, hi = hi, box = boxID, req = b.req, max = b.max }
end
local function Chest(name, req, max, fr, en)
    return { kind = "chest", name = name, req = req, max = max, fr = fr, en = en }
end

ns.lockpickSpots = {
    { id = "althers", map = 1433, x = 46.6, y = 45.0, r = 0.035, faction = "Alliance",
      fr = "Moulin d'Alther", en = "Alther's Mill",
      note = { fr = "Quête de Renzik le Surin (Hurlevent). Tarentules qui interrompent.",
               en = "Quest from Renzik \"The Shiv\" (Stormwind). Tarantulas interrupt casts." },
      sources = { Chest("Practice Lockbox", 1, 80) } },

    { id = "ship", map = 1413, x = 65.0, y = 45.5, r = 0.03, faction = "Horde",
      fr = "Bateau pirate, Côte des Marchands", en = "Pirate ship, Merchant Coast",
      note = { fr = "Quête de Zando'zan (Orgrimmar).", en = "Quest from Zando'zan (Orgrimmar)." },
      sources = { Chest("Practice Lockbox", 1, 80) } },

    { id = "everstill", map = 1433, x = 40, y = 62, r = 0.05, faction = "Alliance", underwater = true,
      fr = "Lac Placide", en = "Lake Everstill",
      sources = { Chest("Waterlogged Footlocker", 80, 110) } },

    { id = "zoram", map = 1440, x = 14, y = 24, r = 0.05, faction = "Horde", underwater = true,
      fr = "Rivage de Zoram", en = "Zoram Strand",
      sources = { Chest("Waterlogged Footlocker", 80, 110) } },

    { id = "durnholde", map = 1424, x = 78.8, y = 43.4, r = 0.04,
      fr = "Donjon de Durnholde (haut + bas)", en = "Durnholde Keep (upper + lower)",
      sources = { Chest("Battered Footlocker", 110, 150),
                  Pick("Syndicat", "Syndicate", 30, 37, 16883) } },

    { id = "wetlands", map = 1437, x = 18.7, y = 35.6, r = 0.04, faction = "Alliance",
      fr = "Camps murlocs NE de Menethil", en = "Murloc camps NE of Menethil",
      sources = { Chest("Battered Footlocker", 110, 150) } },

    { id = "windshear", map = 1442, x = 68, y = 56, r = 0.04, faction = "Horde",
      fr = "Mine de Windshear", en = "Windshear Mine",
      note = { fr = "Le plus simple côté Horde.", en = "Easiest spot for the Horde." },
      sources = { Chest("Battered Footlocker", 110, 150),
                  Pick("Cartel Gentepression", "Venture Co.", 19, 25, 16882) } },

    { id = "angor", map = 1418, x = 41.5, y = 28.5, r = 0.035, camped = true,
      fr = "Forteresse d'Angor", en = "Angor Fortress",
      note = { fr = "Étage : 150–175. Rez-de-chaussée : 175–200.",
               en = "Upper floor: 150–175. Ground floor: 175–200." },
      sources = { Chest("Battered Footlocker", 150, 175, "étage", "upper floor"),
                  Chest("Dented Footlocker", 175, 200, "rez-de-chaussée", "ground floor"),
                  Pick("Sombrefer", "Dark Iron", 38, 42, 16883) } },

    { id = "sartheris", map = 1443, x = 36.7, y = 22.5, r = 0.05, underwater = true,
      fr = "Rivage de Sar'theris", en = "Sar'theris Strand",
      note = { fr = "Prendre une potion de respiration aquatique.", en = "Bring a water breathing potion." },
      sources = { Chest("Waterlogged Footlocker", 150, 200) } },

    { id = "atalhakkar", map = 1435, x = 68, y = 50, r = 0.04,
      fr = "Temple d'Atal'Hakkar (alentours)", en = "Temple of Atal'Hakkar (around)",
      note = { fr = "Peu de coffres.", en = "Few chests." },
      sources = { Chest("Mossy Footlocker", 175, 200) } },

    { id = "slagpits", map = 1427, x = 42, y = 38, r = 0.05,
      fr = "Fosse aux scories", en = "The Slag Pit",
      note = { fr = "Meilleur spot : environ 65 coffres.", en = "Best spot: about 65 chests." },
      sources = { Chest("Dented Footlocker", 200, 250),
                  Pick("Sombrefer", "Dark Iron", 43, 48, 16884) } },

    { id = "bayofstorms", map = 1447, x = 52, y = 38, r = 0.06, underwater = true,
      fr = "Baie des tempêtes", en = "Bay of Storms",
      note = { fr = "Peu fréquenté.", en = "Rarely crowded." },
      sources = { Chest("Mossy Footlocker", 225, 250) } },

    { id = "tanaris", map = 1446, x = 72, y = 48, r = 0.045,
      fr = "Lost Rigger Cove, est des Grottes du temps", en = "Lost Rigger Cove, east of the Caverns of Time",
      note = { fr = "Plus lent que la Fosse aux scories.", en = "Slower than the Slag Pit." },
      sources = { Chest("Dented Footlocker", 225, 250),
                  Pick("Pirates de la Mer du Sud", "Southsea pirates", 43, 47, 16884) } },

    { id = "tyrshand", map = 1423, x = 83, y = 78, r = 0.045, elites = true,
      fr = "Main de Tyr", en = "Tyr's Hand",
      sources = { Chest("Scarlet Footlocker", 250, 280),
                  Pick("Croisade écarlate", "Scarlet Crusade", 53, 60, 16885) } },

    { id = "brd", map = 1427, x = 43, y = 88, r = 0.03, instance = true,
      fr = "Profondeurs de Rochenoire (entrée)", en = "Blackrock Depths (entrance)",
      note = { fr = "3 portes à l'entrée. Sortir et réinitialiser l'instance pour recommencer.",
               en = "3 doors at the entrance. Leave and reset the instance to repeat." },
      sources = { { kind = "door", req = 280, max = 300 },
                  Pick("Sombrefer", "Dark Iron", 52, 60, 16885) } },
}
