-- Données du module Poisons : familles de poisons (objets, du rang I au plus fort),
-- composants vendus par les marchands de poisons, sons d'alerte.
-- Identifiants des objets de WoW classique ; /roguetips poisons debug liste les
-- poisons trouvés dans les sacs si l'un d'eux n'est pas reconnu.

local _, ns = ...

ns.poisonFamilies = {
    { key = "instant",  fr = "Poison instantané",      en = "Instant Poison",      ranks = { 6947, 6949, 6950, 8926, 8927, 8928 } },
    { key = "deadly",   fr = "Poison mortel",          en = "Deadly Poison",       ranks = { 2892, 2893, 8984, 8985, 20844 } },
    { key = "crippling", fr = "Poison affaiblissant",  en = "Crippling Poison",    ranks = { 3775, 3776 } },
    { key = "mind",     fr = "Poison de distraction mentale", en = "Mind-numbing Poison", ranks = { 5237, 6951, 9186 } },
    { key = "wound",    fr = "Poison douloureux",      en = "Wound Poison",        ranks = { 10918, 10920, 10921, 10922 } },
}

-- Composants vendus par les marchands de poisons (achat automatique).
ns.poisonReagents = {
    { id = 3371, fr = "Fiole vide",               en = "Empty Vial" },
    { id = 3372, fr = "Fiole plombée",            en = "Leaded Vial" },
    { id = 8925, fr = "Fiole de cristal",         en = "Crystal Vial" },
    { id = 2928, fr = "Poudre de décomposition",  en = "Dust of Decay" },
    { id = 2930, fr = "Essence de douleur",       en = "Essence of Pain" },
    { id = 5173, fr = "Mortecouille",             en = "Deathweed" },
    { id = 8924, fr = "Poudre de détérioration",  en = "Dust of Deterioration" },
    { id = 8923, fr = "Essence d'agonie",         en = "Essence of Agony" },
    { id = 5140, fr = "Poudre éclipsante",        en = "Flash Powder" },
}

-- Sons d'alerte : nom dans SOUNDKIT si le client l'a, sinon son numéro.
ns.poisonSounds = {
    { kit = "RAID_WARNING",                 id = 8959,  fr = "Avertissement de raid", en = "Raid warning" },
    { kit = "READY_CHECK",                  id = 8960,  fr = "Appel",                 en = "Ready check" },
    { kit = "ALARM_CLOCK_WARNING_3",        id = 12889, fr = "Réveil",                en = "Alarm clock" },
    { kit = "RAID_BOSS_EMOTE_WARNING",      id = 12197, fr = "Emote de boss",         en = "Boss emote" },
    { kit = "UI_RAID_BOSS_WHISPER_WARNING", id = 37666, fr = "Alerte de boss",        en = "Boss warning" },
    { kit = "LEVELUPSOUND",                 id = 888,   fr = "Niveau supérieur",      en = "Level up" },
    { kit = "PVPTHROUGHQUEUE",              id = 8459,  fr = "Entrée en champ de bataille", en = "Battleground ready" },
    { kit = "IG_QUEST_FAILED",              id = 847,   fr = "Quête échouée",         en = "Quest failed" },
    { kit = "TELL_MESSAGE",                 id = 3081,  fr = "Message privé",         en = "Whisper" },
}
