-- LockpickMap (module de RogueTips) : spots de crochetage sur la carte du monde.
--  1. Repères des spots (LockpickData.lua), colorés selon la compétence de Crochetage.
--  2. Relevé automatique : position et contenu des coffres ouverts après un Crochetage,
--     position, cible et niveau des coffrets obtenus par Vol à la tire (via StealHistory).
--  3. Minuteur : temps écoulé depuis l'ouverture d'un coffre, réapparition estimée.
--  4. Page « Crochetage » de la fenêtre de réglages.
--  5. Synchro des relevés avec le groupe et la guilde (messages d'add-on).
-- Les relevés sont partagés entre personnages (RogueTipsDB.lockpickMap) pour pouvoir
-- être fusionnés dans les données d'une prochaine version.

local ADDON, ns = ...
ns.modules = ns.modules or {}  -- exécutés par Init.lua, une fois la langue choisie connue
ns.onLoad = ns.onLoad or {}
ns.modules[#ns.modules + 1] = function()
local _, class = UnitClass("player")
if class ~= "ROGUE" then return end

local FR = ns.lang == "frFR"
local function T(fr, en) return FR and fr or en end
local function Print(msg) print("|cff33ff99RogueTips|r : " .. msg) end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function Readable(v)
    if Secret(v) or v == nil or v == "" then return nil end
    return v
end

local SPOTS = ns.lockpickSpots or {}
local JUNKBOX = ns.lockpickJunkboxes or {}
local PICK_LOCK = 1804
local CHEST_NEAR = 0.002   -- deux ouvertures plus proches = le même coffre
local STEAL_NEAR = 0.02    -- regroupement des coffrets volés
local DEFAULT_RESPAWN = 600 -- tant que la réapparition n'est pas connue (s)

local DEFAULTS = { pins = true, mode = "useful", recorded = true, otherFaction = false, mapPanel = true,
                   syncGroup = true, syncGuild = true }
local cfg = CopyTable(DEFAULTS)
local rec = { chests = {}, steals = {} }
local lp = {}
ns.lockpick = lp

local debug = false
local function Debug(msg) if debug then Print("|cffaaaaaa[crochetage] " .. msg .. "|r") end end

---------------------------------------------------------------------------
-- Compétence et couleurs
---------------------------------------------------------------------------

-- Nom de la ligne de compétence selon la langue du client.
local SKILL_NAMES = { Lockpicking = true, Crochetage = true, Schlossknacken = true,
    ["Forzar cerraduras"] = true, ["Взлом замков"] = true }
local skill  -- nil tant qu'elle n'est pas trouvée

local LOCKPICKING_SKILL = 633  -- identifiant de la ligne de compétence Crochetage

local SessionSkill  -- défini plus bas (points gagnés par session)

local function ReadSkillLine()
    skill = nil
    -- WoW Forever : la compétence par son identifiant (comme OpenMap et Lueur).
    local byID = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if byID then
        local ok, info = pcall(byID, LOCKPICKING_SKILL)
        if ok and type(info) == "table" and not Secret(info.rank) and type(info.rank) == "number"
            and not Secret(info.maxRank) and (info.maxRank or 0) > 0 then
            skill = info.rank
            return
        end
    end
    -- Clients plus anciens : les lignes de compétence par leur nom.
    if not (GetNumSkillLines and GetSkillLineInfo) then return end
    for i = 1, GetNumSkillLines() do
        local name, header, _, rank = GetSkillLineInfo(i)
        if not header and name and SKILL_NAMES[name] then skill = rank or 0 return end
    end
end

local function ReadSkill()
    ReadSkillLine()
    if SessionSkill then SessionSkill() end
end

---------------------------------------------------------------------------
-- Points gagnés par session. Une session = une connexion ; un /reload ou un retour
-- dans les 30 minutes la prolonge. Les 5 dernières sont gardées par personnage
-- (RogueTipsDB.lockpickMap.sessions["Nom-Royaume"]).
---------------------------------------------------------------------------

local SESSION_GAP, SESSION_KEEP = 30 * 60, 5
local session, sessionHistory = nil, {}

local function SessionCount(field)
    if not session then return end
    session[field] = (session[field] or 0) + 1
    session.last = time()
end

SessionSkill = function()
    if not session or not skill then return end
    session.from = session.from or skill
    session.to = skill
    session.last = time()
end

local function SessionGain(s) return (s.from and s.to) and (s.to - s.from) or 0 end

local function StartSession(saved)
    saved.sessions = saved.sessions or {}
    local key = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
    local mine = saved.sessions[key] or { history = {} }
    saved.sessions[key] = mine
    local cur, now = mine.current, time()
    if cur and now - (cur.last or 0) < SESSION_GAP then
        session = cur                                   -- /reload : même session
    else
        if cur and (SessionGain(cur) > 0 or (cur.opens or 0) > 0 or (cur.boxes or 0) > 0) then
            table.insert(mine.history, 1, cur)
            while #mine.history > SESSION_KEEP do table.remove(mine.history) end
        end
        session = { start = now, last = now, opens = 0, boxes = 0 }
        mine.current = session
    end
    sessionHistory = mine.history
    SessionSkill()
end

local function Minutes(sec)
    local m = math.floor(sec / 60)
    if m < 60 then return ("%d min"):format(m) end
    return ("%d h %02d"):format(math.floor(m / 60), m % 60)
end

local function Count(n, fr1, frN, en1, enN)
    return ("%d %s"):format(n, FR and (n > 1 and frN or fr1) or (n > 1 and enN or en1))
end

local function SessionText()
    if not session then return "" end
    local gain = SessionGain(session)
    local range = session.from and (" (%d → %d)"):format(session.from, session.to) or ""
    return ("%s %s+%s|r%s %s %s · %s · %s"):format(
        T("Cette session :", "This session:"),
        gain > 0 and "|cff4dd94d" or "|cffaaaaaa", Count(gain, "point", "points", "point", "points"), range,
        T("en", "in"), Minutes(time() - session.start),
        Count(session.opens or 0, "coffre ouvert", "coffres ouverts", "chest opened", "chests opened"),
        Count(session.boxes or 0, "coffret volé", "coffrets volés", "junkbox stolen", "junkboxes stolen"))
end

local function HistoryText()
    if #sessionHistory == 0 then return nil end
    local parts = {}
    for _, h in ipairs(sessionHistory) do
        parts[#parts + 1] = ("%s |cff4dd94d+%d|r"):format(date("%d/%m", h.start), SessionGain(h))
    end
    return T("Sessions précédentes : ", "Previous sessions: ") .. table.concat(parts, "  ·  ")
end

-- Trois couleurs : vert = fait monter la compétence, rougeâtre = compétence trop faible,
-- gris = coffres trop faciles, plus de points. (yellow : coffres relevés disponibles.)
local COLORS = {
    green = { 0.3, 0.85, 0.3 }, red = { 0.85, 0.35, 0.3 }, gray = { 0.55, 0.55, 0.55 },
    unknown = { 1, 1, 1 }, yellow = { 1, 0.82, 0 },
}
local RANK = { green = 1, unknown = 2, red = 3, gray = 4 }

local function SourceColor(src)
    if not skill then return "unknown" end
    if skill < src.req then return "red" end
    if skill >= src.max then return "gray" end
    return "green"
end

local function SpotColor(spot)
    local best = "gray"
    for _, src in ipairs(spot.sources) do
        local c = SourceColor(src)
        if RANK[c] < RANK[best] then best = c end
    end
    return best
end

local function SpotRange(spot)
    local lo, hi = 999, 0
    for _, src in ipairs(spot.sources) do lo, hi = math.min(lo, src.req), math.max(hi, src.max) end
    return lo, hi
end

local function Hex(c) local v = COLORS[c]; return ("|cff%02x%02x%02x"):format(v[1] * 255, v[2] * 255, v[3] * 255) end
local function Txt(t) return t and (FR and t.fr or t.en) end

---------------------------------------------------------------------------
-- Quels spots montrer (option « mode »)
---------------------------------------------------------------------------

local function FactionOK(spot)
    if cfg.otherFaction or not spot.faction then return true end
    return spot.faction == UnitFactionGroup("player")
end

local USEFUL = { green = true, unknown = true }

-- « next » (Prochain conseillé) : tous les spots verts, plus le prochain spot à débloquer
-- (rougeâtre de plus petit palier). « Utiles », lui, ne montre que les verts.
-- best : "green", "red" (rien de vert), "unknown" (compétence introuvable) ou "gray".
local function NextSpots()
    local green, red, unknown = {}, {}, {}
    local rLow = 999
    for _, s in ipairs(SPOTS) do
        if FactionOK(s) then
            local g, r
            for _, src in ipairs(s.sources) do
                local c = SourceColor(src)
                if c == "green" then g = math.max(g or -1, src.req)
                elseif c == "red" then r = math.min(r or 999, src.req)
                elseif c == "unknown" then unknown[#unknown + 1] = s; break end
            end
            if g then
                green[#green + 1] = s
            elseif r then
                if r < rLow then rLow, red = r, { s } elseif r == rLow then red[#red + 1] = s end
            end
        end
    end
    if #unknown > 0 then return unknown, "unknown" end
    local list = {}
    for _, s in ipairs(green) do list[#list + 1] = s end
    for _, s in ipairs(red) do list[#list + 1] = s end
    if #green > 0 then return list, "green" end
    if #red > 0 then return list, "red" end
    return list, "gray"
end

-- Les spots du mode choisi (« Spots affichés »), les utiles d'abord : vert, puis rougeâtre (le plus
-- proche d'abord), puis gris (le plus récent d'abord).
local VisibleSpots
local function SortedSpots()
    local list, shown = {}, VisibleSpots()
    for _, s in ipairs(SPOTS) do if shown[s] then list[#list + 1] = s end end
    local color, lo, hi = {}, {}, {}
    for _, s in ipairs(list) do color[s] = SpotColor(s); lo[s], hi[s] = SpotRange(s) end
    table.sort(list, function(a, b)
        local ra, rb = RANK[color[a]], RANK[color[b]]
        if ra ~= rb then return ra < rb end
        if color[a] == "gray" then return hi[a] > hi[b] end
        if lo[a] ~= lo[b] then return lo[a] < lo[b] end
        return Txt(a) < Txt(b)
    end)
    return list, color
end

VisibleSpots = function()
    if cfg.mode == "next" then
        local set = {}
        for _, s in ipairs((NextSpots())) do set[s] = true end
        return set
    end
    local set = {}
    for _, s in ipairs(SPOTS) do
        if FactionOK(s) and (cfg.mode == "all" or USEFUL[SpotColor(s)]) then set[s] = true end
    end
    return set
end

---------------------------------------------------------------------------
-- Relevés
---------------------------------------------------------------------------

local function PlayerPos()
    if not (C_Map and C_Map.GetBestMapForUnit) then return end
    local m = C_Map.GetBestMapForUnit("player")
    local p = m and C_Map.GetPlayerMapPosition(m, "player")
    if not p then return end
    local x, y = p:GetXY()
    if not x or (x == 0 and y == 0) then return end
    return m, math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000
end

local function Near(list, m, x, y, d)
    for _, s in ipairs(list) do
        if s.m == m and (s.x - x) ^ 2 + (s.y - y) ^ 2 < d * d then return s end
    end
end

local function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end

-- Coffre ouvert : on attend le butin qui suit un Crochetage réussi (2 min max).
local pickName, pickAt = nil, 0
local looting, lootHandled, lootEnd = nil, false, 0
local moneyBefore = 0

-- Une ouverture de coffre à cet endroit (la vôtre, ou celle d'un joueur du groupe ou de
-- la guilde : by = son nom).
function lp.RecordSpawn(c, m, x, y, by)
    local s = Near(c.spawns, m, x, y, CHEST_NEAR)
    local now = time()
    if s then
        local gap = now - (s.t or now)
        -- Réapparition : le plus court délai observé entre deux ouvertures du même coffre.
        if gap > 60 and (not c.respawn or gap < c.respawn) then c.respawn = gap end
        s.n, s.t, s.by = s.n + 1, now, by
    else
        c.spawns[#c.spawns + 1] = { m = m, x = x, y = y, n = 1, t = now, by = by }
    end
end

local function OnLoot()
    if lootHandled then return end
    lootHandled = true
    if GetTime() - pickAt > 120 or not GetLootSourceInfo then return end
    local guid = Readable(GetLootSourceInfo(1))
    if not guid then return end
    local kind, _, _, _, _, id = strsplit("-", guid)
    id = tonumber(id)
    if kind ~= "GameObject" or not id then
        Debug("butin hors coffre au sol : " .. tostring(kind))
        return
    end
    pickAt = 0
    local c = rec.chests[id] or { n = 0, money = 0, loot = {}, spawns = {} }
    rec.chests[id] = c
    c.name = pickName or c.name
    c.n = c.n + 1
    SessionCount("opens")
    for i = 1, GetNumLootItems() do
        local link = Readable(GetLootSlotLink(i))
        local itemID = ItemID(link)
        if itemID then
            local _, _, qty = GetLootSlotInfo(i)
            local it = c.loot[itemID] or { n = 0 }
            it.n, it.link = it.n + (tonumber(qty) or 1), link
            c.loot[itemID] = it
            if lp.SendLoot then lp.SendLoot(id, itemID, tonumber(qty) or 1) end
        end
    end
    local m, x, y = PlayerPos()
    if m then lp.RecordSpawn(c, m, x, y) end
    if lp.SendOpen then lp.SendOpen(id, c, m, x, y) end
    looting, moneyBefore = c, GetMoney()
    Debug(("coffre %s (%d) relevé en %s %.3f %.3f"):format(tostring(c.name), id, tostring(m), x or 0, y or 0))
    if lp.Refresh then lp.Refresh() end
end

-- Appelé par StealHistory pour chaque objet volé.
function lp.OnSteal(link, target, level)
    local id = ItemID(link)
    if not id or not JUNKBOX[id] then return end
    local m, x, y = PlayerPos()
    if not m then return end
    local st = rec.steals[id] or { n = 0, spots = {} }
    rec.steals[id] = st
    st.n, st.link = st.n + 1, link
    SessionCount("boxes")
    local s = Near(st.spots, m, x, y, STEAL_NEAR)
    if not s then
        s = { m = m, x = x, y = y, n = 0, targets = {} }
        st.spots[#st.spots + 1] = s
    end
    -- Centre du groupe : moyenne des positions.
    s.x = (s.x * s.n + x) / (s.n + 1)
    s.y = (s.y * s.n + y) / (s.n + 1)
    s.n = s.n + 1
    if target then s.targets[target] = (s.targets[target] or 0) + 1 end
    level = tonumber(level)
    if level and level > 0 then
        s.lo = math.min(s.lo or level, level)
        s.hi = math.max(s.hi or level, level)
    end
    if lp.SendSteal then lp.SendSteal(id, m, x, y, level, target) end
    Debug(("coffret %d volé sur %s (niv. %s)"):format(id, tostring(target), tostring(level)))
    if lp.Refresh then lp.Refresh() end
end

---------------------------------------------------------------------------
-- Infobulles
---------------------------------------------------------------------------

local function Ago(sec)
    if sec < 60 then return T("moins d'une minute", "less than a minute") end
    if sec < 3600 then return ("%d min"):format(sec / 60) end
    if sec < 86400 then return ("%d h"):format(sec / 3600) end
    return ("%d " .. T("j", "d")):format(sec / 86400)
end

local function Coins(c)
    if GetCoinTextureString then return GetCoinTextureString(c) end
    return ("%dg %ds %dc"):format(c / 10000, (c / 100) % 100, c % 100)
end

local function BoxName(id)
    local name = GetItemInfo and GetItemInfo(id)
    return name or (JUNKBOX[id] and JUNKBOX[id].en) or ("#" .. id)
end

-- Butin cumulé, trié du plus fréquent au plus rare.
local function AddLoot(tt, loot, opens, money)
    local list = {}
    for _, it in pairs(loot) do list[#list + 1] = it end
    table.sort(list, function(a, b) return a.n > b.n end)
    for i = 1, math.min(6, #list) do
        tt:AddDoubleLine("  " .. (list[i].link or "?"), ("× %d"):format(list[i].n), 1, 1, 1, 0.8, 0.8, 0.8)
    end
    if #list > 6 then tt:AddLine(("  … +%d"):format(#list - 6), 0.6, 0.6, 0.6) end
    if money and money > 0 and opens > 0 then
        tt:AddLine("  " .. T("Pièces en moyenne : ", "Average coins: ") .. Coins(math.floor(money / opens)), 1, 1, 1)
    end
end

-- Coffres relevés dont une ouverture tombe dans le cercle du spot.
local function ChestsInSpot(spot)
    local loot, opens, money, n = {}, 0, 0, 0
    for _, c in pairs(rec.chests) do
        for _, s in ipairs(c.spawns) do
            if s.m == spot.map and (s.x - spot.x / 100) ^ 2 + (s.y - spot.y / 100) ^ 2 < spot.r * spot.r then
                n = n + 1
                opens, money = opens + c.n, money + c.money
                for id, it in pairs(c.loot) do
                    local l = loot[id] or { n = 0, link = it.link }
                    l.n = l.n + it.n
                    loot[id] = l
                end
                break
            end
        end
    end
    return loot, opens, money, n
end

local function SpotTooltip(tt, spot)
    tt:AddLine(Txt(spot), 1, 0.82, 0)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(spot.map)
    if info then tt:AddLine(info.name, 0.7, 0.7, 0.7) end
    for _, src in ipairs(spot.sources) do
        local c = Hex(SourceColor(src))
        local range = ("%d–%d"):format(src.req, src.max)
        if src.kind == "chest" then
            local where = src.fr and (" (" .. (FR and src.fr or src.en) .. ")") or ""
            tt:AddDoubleLine(c .. src.name .. where .. "|r", c .. range .. "|r")
        elseif src.kind == "door" then
            tt:AddDoubleLine(c .. T("Portes verrouillées", "Locked doors") .. "|r", c .. range .. "|r")
        else
            tt:AddDoubleLine(c .. T("Vol à la tire : ", "Pick Pocket: ") .. (FR and src.fr or src.en)
                .. (" (%s %d–%d)"):format(T("niv.", "lvl"), src.lo, src.hi) .. "|r", c .. range .. "|r")
            tt:AddLine("  → " .. BoxName(src.box), 0.8, 0.8, 0.8)
        end
    end
    local lo, hi = SpotRange(spot)
    tt:AddLine((T("Niveau du personnage : %d pour commencer, %d pour finir",
        "Character level: %d to start, %d to finish")):format(math.max(16, math.ceil(lo / 5)), math.ceil(hi / 5)), 0.8, 0.8, 0.8)
    if spot.faction then tt:AddLine(spot.faction == "Alliance" and FACTION_ALLIANCE or FACTION_HORDE, 0.6, 0.6, 1) end
    if spot.underwater then tt:AddLine(T("Sous l'eau", "Underwater"), 0.4, 0.7, 1) end
    if spot.elites then tt:AddLine(T("Élites dangereux", "Dangerous elites"), 1, 0.4, 0.4) end
    if spot.instance then tt:AddLine(T("Donjon", "Dungeon"), 1, 0.6, 0.2) end
    if spot.camped then tt:AddLine(T("Souvent campé par d'autres voleurs", "Often camped by other rogues"), 1, 0.6, 0.2) end
    if spot.note then tt:AddLine(Txt(spot.note), 1, 1, 1, true) end

    local loot, opens, money, n = ChestsInSpot(spot)
    if opens > 0 then
        tt:AddLine(" ")
        tt:AddLine((T("Contenu relevé (%d ouvertures, %d coffres) :", "Recorded loot (%d opens, %d chests):")):format(opens, n), 1, 0.82, 0)
        AddLoot(tt, loot, opens, money)
    else
        tt:AddLine(T("Contenu : inconnu (aucun coffre relevé ici)", "Loot: unknown (no chest recorded here)"), 0.6, 0.6, 0.6)
    end
end

local function ChestTooltip(tt, c, s)
    tt:AddLine(c.name or T("Coffre", "Chest"), 1, 0.82, 0)
    local now = time()
    tt:AddLine((T("Ouvert il y a %s (%d fois ici)", "Opened %s ago (%d times here)")):format(Ago(now - s.t), s.n), 1, 1, 1)
    if s.by then tt:AddLine((T("Dernière ouverture par %s", "Last opened by %s")):format(s.by), 0.5, 0.8, 1) end
    if c.respawn then
        local left = c.respawn - (now - s.t)
        tt:AddLine((T("Réapparition estimée : ~%s", "Estimated respawn: ~%s")):format(Ago(c.respawn)), 0.8, 0.8, 0.8)
        if left > 0 then tt:AddLine((T("Revient dans ~%s", "Back in ~%s")):format(Ago(left)), 1, 0.6, 0.2) end
    else
        tt:AddLine(T("Réapparition : inconnue (ouvrir le même coffre deux fois)",
            "Respawn: unknown (open the same chest twice)"), 0.6, 0.6, 0.6)
    end
    tt:AddLine((T("Contenu relevé (%d ouvertures) :", "Recorded loot (%d opens):")):format(c.n), 1, 0.82, 0)
    AddLoot(tt, c.loot, c.n, c.money)
end

local function StealTooltip(tt, id, st, s)
    tt:AddLine(st.link or BoxName(id), 1, 0.82, 0)
    tt:AddLine((T("Volé %d fois ici", "Stolen %d times here")):format(s.n), 1, 1, 1)
    if s.lo then tt:AddLine((T("Monstres niv. %d–%d", "Mobs lvl %d–%d")):format(s.lo, s.hi), 0.8, 0.8, 0.8) end
    local list = {}
    for name, n in pairs(s.targets) do list[#list + 1] = { name, n } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    for i = 1, math.min(5, #list) do
        tt:AddDoubleLine("  " .. list[i][1], ("× %d"):format(list[i][2]), 1, 1, 1, 0.8, 0.8, 0.8)
    end
end

---------------------------------------------------------------------------
-- Repères sur la carte du monde
---------------------------------------------------------------------------
-- Cadres posés sur le canevas de la carte : les cercles suivent le zoom,
-- les icônes gardent leur taille à l'écran (échelle inverse du canevas).

local CHEST_ICON = "Interface\\Icons\\INV_Box_02"
local DOOR_ICON = "Interface\\Icons\\INV_Misc_Key_03"
local POCKET_ICON = "Interface\\Icons\\INV_Misc_Bag_11"
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local areas, pins, usedAreas, usedPins = {}, {}, 0, 0

local function Masked(frame, layer, size)
    local t = frame:CreateTexture(nil, layer)
    t:SetPoint("CENTER")
    if size then t:SetSize(size, size) else t:SetAllPoints() end
    if frame.CreateMaskTexture then
        local m = frame:CreateMaskTexture()
        m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(t)
        t:AddMaskTexture(m)
    end
    return t
end

local function PinEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    self.fill(GameTooltip)
    GameTooltip:Show()
end

-- Niveau de cadre : au-dessus du dessin d'OpenMap quand sa carte assemblée est affichée.
-- (Les niveaux de cadre de la carte sont verrouillés en combat : on ne les touche pas alors.)
local function Level(f, level)
    if f:GetFrameLevel() ~= level and not InCombatLockdown() then f:SetFrameLevel(level) end
end

local function Area(canvas, base)
    usedAreas = usedAreas + 1
    local a = areas[usedAreas]
    if not a then
        a = CreateFrame("Frame", nil, canvas)
        a:EnableMouse(false)
        a.tex = Masked(a, "BACKGROUND")
        a.tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        areas[usedAreas] = a
    end
    a:SetParent(canvas)
    Level(a, base)
    return a
end

local function Pin(canvas, base)
    usedPins = usedPins + 1
    local p = pins[usedPins]
    if not p then
        p = CreateFrame("Frame", nil, canvas)
        p.ring = Masked(p, "BACKGROUND")
        p.ring:SetTexture("Interface\\Buttons\\WHITE8X8")
        p.icon = Masked(p, "ARTWORK", 1)
        p:EnableMouse(true)
        if p.SetMouseClickEnabled then p:SetMouseClickEnabled(false) end  -- les clics vont à la carte
        p:SetScript("OnEnter", PinEnter)
        p:SetScript("OnLeave", GameTooltip_Hide)
        pins[usedPins] = p
    end
    p:SetParent(canvas)
    Level(p, base + 10)
    return p
end

local function Place(f, canvas, x, y, size, scale)
    local w, h = canvas:GetSize()
    f:SetScale(scale)
    f:SetSize(size, size)
    f:ClearAllPoints()
    f:SetPoint("CENTER", canvas, "TOPLEFT", x * w / scale, -y * h / scale)
    f:Show()
end

local function SetPin(p, icon, color, size, alpha, fill)
    local c = COLORS[color] or COLORS.unknown
    p.ring:SetVertexColor(c[1], c[2], c[3], 1)
    p.icon:SetTexture(icon)
    p.icon:SetSize(size - 6, size - 6)
    p:SetAlpha(alpha or 1)
    p.fill = fill
end

local function SpotIcon(spot)
    local kinds = {}
    for _, src in ipairs(spot.sources) do kinds[src.kind] = true end
    if kinds.door then return DOOR_ICON end
    if kinds.chest then return CHEST_ICON end
    return POCKET_ICON
end

-- OpenMap (carte du monde d'un seul tenant) : le cadre de la carte reste celui de la zone
-- « hôte » sous la vue, et le reste du monde déborde autour. Ses fonctions convertissent une
-- position de zone en position sur ce cadre (OpenMapAPI, docs/api.md d'OpenMap).
local function Stitched()
    local om = OpenMapAPI
    return om and om.IsStitched and om.IsStitched() and om.WorldFromMap and om.MapFromWorld and true or false
end

-- Position (0..1) d'un point d'une zone sur le cadre de la carte affichée ; nil s'il n'y est pas.
local function ToCanvas(m, x, y, host, stitched)
    if not stitched then
        if m == host then return x, y end
        return
    end
    if m == host then return x, y end
    local u, v = OpenMapAPI.WorldFromMap(m, x, y)
    if not u then return end
    local cx, cy = OpenMapAPI.MapFromWorld(host, u, v)
    if not cx or cx < -1 or cx > 2 or cy < -1 or cy > 2 then return end  -- loin de la vue
    return cx, cy
end

-- Encart de la carte du monde : les spots qui font monter la compétence (option mapPanel).
-- Masqué en instance et en champ de bataille.
local inset, insetLines = nil, {}
local INSET_MAX = 6

local function InsetLine(i)
    if insetLines[i] then return insetLines[i] end
    local b = CreateFrame("Button", nil, inset)
    b:SetSize(272, 16)
    b:SetPoint("TOPLEFT", inset.anchor, "TOPLEFT", 0, -(i - 1) * 16)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.text = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.text:SetAllPoints()
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
        if self.spot and WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(self.spot.map) end
    end)
    b:SetScript("OnEnter", function(self)
        if not self.spot then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        SpotTooltip(GameTooltip, self.spot)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(T("Clic : aller à la zone", "Click: go to the zone"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    insetLines[i] = b
    return b
end

local function UpdateInset()
    if not WorldMapFrame then return end
    local holder = WorldMapFrame.ScrollContainer or WorldMapFrame
    if not inset then
        -- Cadre du jeu (barre de titre, croix, fond) ; à défaut, un fond d'infobulle.
        local ok, f = pcall(CreateFrame, "Frame", nil, WorldMapFrame, "BasicFrameTemplateWithInset")
        inset = ok and f or CreateFrame("Frame", nil, WorldMapFrame, "BackdropTemplate")
        if not ok and inset.SetBackdrop then
            inset:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
                insets = { left = 6, right = 6, top = 6, bottom = 6 } })
        end
        inset:SetFrameStrata("DIALOG")
        inset:SetClampedToScreen(true)
        inset.title = inset.TitleText or (inset.TitleContainer and inset.TitleContainer.TitleText)
        if not inset.title then
            inset.title = inset:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            inset.title:SetPoint("TOP", 0, -8)
        end
        -- Croix : coupe l'option (réactivable dans la page Crochetage).
        if inset.CloseButton then
            inset.CloseButton:SetScript("OnClick", function()
                cfg.mapPanel = false
                inset:Hide()
                Print(T("encart masqué. Pour le remettre : /roguetips → Crochetage.",
                        "panel hidden. To bring it back: /roguetips → Lockpicking."))
            end)
        end
        -- Déplaçable à la souris ; position gardée par rapport au coin de la carte.
        inset:SetMovable(true)
        inset:EnableMouse(true)
        inset:RegisterForDrag("LeftButton")
        inset:SetScript("OnDragStart", function(self) self.moving = true; self:StartMoving() end)
        inset:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            self.moving = false
            local s, hs = self:GetEffectiveScale(), holder:GetEffectiveScale()
            cfg.insetX = self:GetLeft() * s / hs - holder:GetLeft()
            cfg.insetY = self:GetTop() * s / hs - holder:GetTop()
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", holder, "TOPLEFT", cfg.insetX, cfg.insetY)
        end)
        inset.anchor = inset:CreateTexture(nil, "ARTWORK")
        inset.anchor:SetSize(1, 1)
        inset.anchor:SetPoint("TOPLEFT", 14, ok and -30 or -16)
        inset.more = inset:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        inset.pad = ok and 40 or 30
    end
    if not inset.moving then  -- (pas de saut pendant un glisser)
        inset:ClearAllPoints()
        inset:SetPoint("TOPLEFT", holder, "TOPLEFT", cfg.insetX or 10, cfg.insetY or -10)
    end
    -- Tous les spots verts ; à défaut, le prochain palier.
    local list, best = {}, "green"
    for _, s in ipairs(SPOTS) do
        if FactionOK(s) and SpotColor(s) == "green" then list[#list + 1] = s end
    end
    if #list == 0 then list, best = NextSpots() end
    local show = cfg.mapPanel and WorldMapFrame:IsShown() and not IsInInstance() and #list > 0
    inset:SetShown(show and true or false)
    if not show then return end
    inset.title:SetText(best == "red" and T("Crochetage : prochain palier", "Lockpicking: next tier")
        or T("Crochetage : où progresser", "Lockpicking: where to level"))
    local n = math.min(#list, INSET_MAX)
    for i = 1, n do
        local s, b = list[i], InsetLine(i)
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(s.map)
        local lo, hi = SpotRange(s)
        b.spot = s
        b.text:SetText(("%s%s|r — %s |cff888888(%d–%d)|r"):format(Hex(SpotColor(s)), Txt(s),
            info and info.name or "?", lo, hi))
        b:Show()
    end
    for i = n + 1, #insetLines do insetLines[i]:Hide() end
    local extra = #list - n
    inset.more:SetShown(extra > 0)
    inset.more:ClearAllPoints()
    inset.more:SetPoint("TOPLEFT", inset.anchor, "TOPLEFT", 0, -2 - n * 16)
    inset.more:SetText((T("+ %d autres (voir /roguetips)", "+ %d more (see /roguetips)")):format(extra))
    inset:SetSize(300, inset.pad + n * 16 + (extra > 0 and 16 or 0))
end

local function Refresh()
    UpdateInset()
    for i = 1, usedAreas do areas[i]:Hide() end
    for i = 1, usedPins do pins[i]:Hide() end
    usedAreas, usedPins = 0, 0
    if not cfg.pins or not WorldMapFrame or not WorldMapFrame:IsShown() then return end
    local canvas = WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
    local map = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if not canvas or not map then return end
    local sc = WorldMapFrame.ScrollContainer
    local inv = 1 / ((sc and sc.GetCanvasScale and sc:GetCanvasScale()) or 1)
    local w, h = canvas:GetSize()
    if not w or w == 0 then return end
    local stitched = Stitched()
    local base = canvas:GetFrameLevel() + 1990
    if stitched and OpenMapAPI.ArtTopLevel then
        local top = OpenMapAPI.ArtTopLevel()
        if top and top + 2 > base then base = top + 2 end
    end

    for spot in pairs(VisibleSpots()) do
        local x, y = ToCanvas(spot.map, spot.x / 100, spot.y / 100, map, stitched)
        if x then
            -- Rayon : mesuré sur la carte affichée (l'échelle d'OpenMap n'est pas celle de la zone).
            local size = spot.r * 2 * w
            if spot.map ~= map then
                local ex = ToCanvas(spot.map, spot.x / 100 + spot.r, spot.y / 100, map, stitched)
                size = ex and math.abs(ex - x) * 2 * w or 0
            end
            local color = SpotColor(spot)
            local c = COLORS[color]
            if size > 0 then
                local a = Area(canvas, base)
                a.tex:SetVertexColor(c[1], c[2], c[3], 0.22)
                Place(a, canvas, x, y, size, 1)
            end
            local p = Pin(canvas, base)
            SetPin(p, SpotIcon(spot), color, 26, 1, function(tt) SpotTooltip(tt, spot) end)
            Place(p, canvas, x, y, 26, inv)
            -- Petit badge bourse quand le spot offre aussi du Vol à la tire.
            local pocket
            for _, src in ipairs(spot.sources) do if src.kind == "pickpocket" then pocket = src end end
            if pocket and SpotIcon(spot) ~= POCKET_ICON then
                local b = Pin(canvas, base)
                SetPin(b, POCKET_ICON, SourceColor(pocket), 16, 1, function(tt) SpotTooltip(tt, spot) end)
                Place(b, canvas, x + 12 * inv / w, y + 10 * inv / h, 16, inv)
            end
        end
    end

    if cfg.recorded then
        local now = time()
        for _, c in pairs(rec.chests) do
            for _, s in ipairs(c.spawns) do
                local x, y = ToCanvas(s.m, s.x, s.y, map, stitched)
                if x then
                    local recent = now - s.t < (c.respawn or DEFAULT_RESPAWN)
                    local p = Pin(canvas, base)
                    SetPin(p, CHEST_ICON, recent and "gray" or "yellow", 14, recent and 0.5 or 1,
                        function(tt) ChestTooltip(tt, c, s) end)
                    Place(p, canvas, x, y, 14, inv)
                end
            end
        end
        for id, st in pairs(rec.steals) do
            for _, s in ipairs(st.spots) do
                local x, y = ToCanvas(s.m, s.x, s.y, map, stitched)
                if x then
                    local p = Pin(canvas, base)
                    local j = JUNKBOX[id]
                    SetPin(p, POCKET_ICON, j and SourceColor(j) or "unknown", 14, 1,
                        function(tt) StealTooltip(tt, id, st, s) end)
                    Place(p, canvas, x, y, 14, inv)
                end
            end
        end
    end
end
lp.Refresh = Refresh

local hooked = false
local function HookMap()
    if hooked or not WorldMapFrame then return end
    hooked = true
    WorldMapFrame:HookScript("OnShow", Refresh)
    for _, method in ipairs({ "OnMapChanged", "OnCanvasScaleChanged", "OnCanvasSizeChanged" }) do
        if WorldMapFrame[method] then hooksecurefunc(WorldMapFrame, method, Refresh) end
    end
    -- OpenMap : redessiner quand sa vue bouge ou qu'il passe de sa carte à celle de Blizzard.
    local om = OpenMapAPI
    if om and om.RegisterCallback then
        local function Again() Refresh() end
        om.RegisterCallback(lp, "OpenMap_ViewChanged", Again)
        om.RegisterCallback(lp, "OpenMap_StitchedChanged", Again)
        om.RegisterCallback(lp, "OpenMap_Showing", Again)
    end
end

---------------------------------------------------------------------------
-- Prochains spots (page d'options et /roguetips crochetage)
---------------------------------------------------------------------------

local function NextText()
    local list = NextSpots()
    if #list == 0 then return T("Aucun spot : la compétence est au maximum.", "No spot: skill is maxed.") end
    local lines = {}
    for _, s in ipairs(list) do
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(s.map)
        local lo, hi = SpotRange(s)
        lines[#lines + 1] = ("%s%s|r — %s (%d–%d)"):format(Hex(SpotColor(s)), Txt(s), info and info.name or "?", lo, hi)
    end
    return table.concat(lines, "\n")
end

local function SkillText()
    if not skill then return T("Compétence de Crochetage : introuvable (ouvrez l'onglet Compétences).",
        "Lockpicking skill: not found (open the Skills tab).") end
    return (T("Compétence de Crochetage : %d (maximum %d au niveau %d)", "Lockpicking skill: %d (max %d at level %d)"))
        :format(skill, math.min(300, UnitLevel("player") * 5), UnitLevel("player"))
end

function lp.PrintNext()
    ReadSkill()
    Print(SkillText())
    Print(SessionText())
    if HistoryText() then Print(HistoryText()) end
    for line in NextText():gmatch("[^\n]+") do Print(line) end
end

---------------------------------------------------------------------------
-- Page « Crochetage » de la fenêtre de réglages
---------------------------------------------------------------------------

local panel = CreateFrame("Frame")
panel.name = T("Crochetage", "Lockpicking")

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText(panel.name)

local subtitle = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
subtitle:SetText(T("Spots de coffres et de Vol à la tire sur la carte du monde, relevés en jeu.",
    "Chest and Pick Pocket spots on the world map, recorded in game."))

local skillLine = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
skillLine:SetJustifyH("LEFT")
skillLine:SetSpacing(3)
skillLine:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -14)

local refreshers = {}
local function CheckBox(anchor, y, label, tip, key)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
    local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    text:SetText(label)
    -- Deux colonnes : les textes ne débordent pas sur la voisine (coupés par « … »).
    text:SetWidth(330); text:SetJustifyH("LEFT"); text:SetWordWrap(false)
    if tip then
        local note = cb:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -2)
        note:SetText(tip)
        note:SetWidth(330); note:SetJustifyH("LEFT"); note:SetWordWrap(false)
    end
    cb:SetScript("OnClick", function(self) cfg[key] = self:GetChecked() and true or false; Refresh() end)
    refreshers[#refreshers + 1] = function() cb:SetChecked(cfg[key]) end
    return cb
end

local cbPins = CheckBox(skillLine, -14, T("Afficher les spots sur la carte du monde", "Show spots on the world map"),
    T("Couleur selon votre compétence ; survol : le détail.",
      "Colored by your skill; hover for details."), "pins")

-- Modes à droite des cases, pour laisser la place à la grille des spots.
local modeTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
modeTitle:SetPoint("TOPLEFT", skillLine, "BOTTOMLEFT", 380, -16)
modeTitle:SetText(T("Spots affichés", "Spots shown"))

local MODES = {
    { "useful", T("Utiles", "Useful"), T("ceux qui rapportent encore des points", "those that still give points") },
    { "all", T("Tous", "All"), T("colorés selon votre compétence", "colored by your skill") },
    { "next", T("Prochain conseillé", "Recommended next"), T("les spots utiles et le prochain à débloquer", "useful spots and the next one to unlock") },
}
local radios = {}
for i, m in ipairs(MODES) do
    local r = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
    r:SetPoint("TOPLEFT", modeTitle, "BOTTOMLEFT", 0, -8 - (i - 1) * 22)
    local text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", r, "RIGHT", 4, 0)
    text:SetText(m[2])
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(m[2])
        GameTooltip:AddLine(m[3], 1, 1, 1)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", function()
        cfg.mode = m[1]
        Refresh()
        panel:GetScript("OnShow")(panel)  -- la grille suit le mode
    end)
    r.mode = m[1]
    radios[i] = r
end
refreshers[#refreshers + 1] = function() for _, o in ipairs(radios) do o:SetChecked(o.mode == cfg.mode) end end

local cbFaction = CheckBox(radios[#radios], -14, T("Montrer aussi les spots de l'autre faction", "Also show the other faction's spots"),
    nil, "otherFaction")
cbFaction:SetPoint("TOPLEFT", cbPins, "BOTTOMLEFT", 0, -20)

local cbInset = CheckBox(radios[#radios], -10, T("Encart sur la carte du monde", "Panel on the world map"),
    T("Les spots où progresser (pas en instance).", "Where to level (not in instances)."), "mapPanel")
cbInset:SetPoint("TOPLEFT", radios[#radios], "BOTTOMLEFT", -4, -10)
local cbRecorded = CheckBox(cbFaction, -6, T("Montrer les coffres et coffrets relevés", "Show recorded chests and junkboxes"),
    T("Coffres ouverts (grisés jusqu'au retour) et lieux des coffrets volés.",
      "Opened chests (grayed until respawn) and where junkboxes were stolen."), "recorded")

local cbSync = CheckBox(cbInset, -20, T("Synchro avec le groupe", "Sync with your group"),
    T("Coffres ouverts, contenus et vols, en direct.", "Opened chests, loot and steals, live."), "syncGroup")
local cbGuild = CheckBox(cbSync, -20, T("Synchro avec la guilde", "Sync with your guild"), nil, "syncGuild")

-- Sous la plus basse des deux colonnes (celle de droite).
local statsText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
statsText:SetPoint("TOPLEFT", cbGuild, "BOTTOMLEFT", -372, -14)
statsText:SetJustifyH("LEFT")
statsText:SetWidth(340)

---------------------------------------------------------------------------
-- Grille des prochains spots : 3 cartes par ligne. Chaque carte : nom et zone,
-- puis la carte de la zone autour du spot.
---------------------------------------------------------------------------

local nextTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
nextTitle:SetPoint("TOPLEFT", statsText, "BOTTOMLEFT", 0, -16)
nextTitle:SetText(T("Spots de crochetage — ceux qui vous font progresser en premier",
    "Lockpicking spots — the ones that raise your skill first"))

local gridScroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
gridScroll:SetPoint("TOPLEFT", nextTitle, "BOTTOMLEFT", -4, -8)
gridScroll:SetPoint("BOTTOMRIGHT", -28, 6)
local grid = CreateFrame("Frame", nil, gridScroll)
grid:SetSize(680, 10)
gridScroll:SetScrollChild(grid)
local gridEmpty = grid:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
gridEmpty:SetPoint("TOPLEFT", 4, -4)

local COLS, CARD_W, CARD_H, GAP = 3, 220, 140, 8
local THUMB_W, THUMB_H = 208, 90
local MAP_ZOOM = 2           -- la vignette montre la moitié de la zone, centrée sur le spot

-- Vignette de carte : les tuiles de la zone, découpées autour du spot, et son cercle.
local function MapThumb(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(THUMB_W, THUMB_H)
    f:SetClipsChildren(true)
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.6)
    f.tiles = {}
    f.ring = Masked(CreateFrame("Frame", nil, f), "OVERLAY")
    f.ring:GetParent():SetFrameLevel(f:GetFrameLevel() + 2)
    f.ring:SetTexture("Interface\\Buttons\\WHITE8X8")
    f.dot = f.ring:GetParent():CreateTexture(nil, "OVERLAY", nil, 2)
    f.dot:SetSize(14, 14)
    f.none = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    f.none:SetPoint("CENTER")
    f.none:SetText(T("Carte indisponible", "No map"))
    return f
end

local function FillMap(f, spot)
    for _, t in ipairs(f.tiles) do t:Hide() end
    local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(spot.map)
    local L = layers and layers[1]
    local files = L and C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(spot.map, 1)
    local ringFrame = f.ring:GetParent()
    if not (L and files and #files > 0 and L.layerWidth > 0) then
        f.none:Show(); ringFrame:Hide()
        return
    end
    f.none:Hide()
    -- Fenêtre vue : 1/MAP_ZOOM de la largeur de la zone (la hauteur suit le format de la
    -- vignette), centrée sur le spot sans sortir de la carte.
    local vw = 1 / MAP_ZOOM
    local scale = THUMB_W / (L.layerWidth * vw)
    local vh = math.min(1, THUMB_H / scale / L.layerHeight)
    local cx = math.min(math.max(spot.x / 100, vw / 2), 1 - vw / 2)
    local cy = math.min(math.max(spot.y / 100, vh / 2), 1 - vh / 2)
    local ox, oy = (cx - vw / 2) * L.layerWidth * scale, (cy - vh / 2) * L.layerHeight * scale
    local cols = math.ceil(L.layerWidth / L.tileWidth)
    local tw, th = L.tileWidth * scale, L.tileHeight * scale
    for i, file in ipairs(files) do
        local t = f.tiles[i]
        if not t then t = f:CreateTexture(nil, "ARTWORK"); f.tiles[i] = t end
        t:SetTexture(file)
        t:SetSize(tw, th)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", ((i - 1) % cols) * tw - ox, -math.floor((i - 1) / cols) * th + oy)
        t:Show()
    end
    -- Le spot sur la vignette.
    local px = spot.x / 100 * L.layerWidth * scale - ox
    local py = spot.y / 100 * L.layerHeight * scale - oy
    local c = COLORS[SpotColor(spot)] or COLORS.unknown
    local d = math.max(12, spot.r * 2 * L.layerWidth * scale)
    ringFrame:SetSize(d, d)
    ringFrame:ClearAllPoints()
    ringFrame:SetPoint("CENTER", f, "TOPLEFT", px, -py)
    ringFrame:Show()
    f.ring:SetVertexColor(c[1], c[2], c[3], 0.45)
    f.dot:SetTexture(SpotIcon(spot))
    f.dot:SetPoint("CENTER", ringFrame, "CENTER")
end

local cards = {}
local function Card(i)
    if cards[i] then return cards[i] end
    local c = CreateFrame("Button", nil, grid, "BackdropTemplate")
    c:SetSize(CARD_W, CARD_H)
    c:SetPoint("TOPLEFT", ((i - 1) % COLS) * (CARD_W + GAP), -math.floor((i - 1) / COLS) * (CARD_H + GAP))
    if c.SetBackdrop then
        c:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        c:SetBackdropColor(0.05, 0.05, 0.05, 0.85)
        c:SetBackdropBorderColor(0.55, 0.45, 0.25)
    end
    c:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    c.name = c:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    c.name:SetPoint("TOPLEFT", 8, -7)
    c.name:SetPoint("RIGHT", -8, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c.zone = c:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    c.zone:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
    c.zone:SetPoint("RIGHT", -8, 0)
    c.zone:SetJustifyH("LEFT")
    c.zone:SetWordWrap(false)
    c.map = MapThumb(c)
    c.map:SetPoint("BOTTOMLEFT", 6, 6)
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        SpotTooltip(GameTooltip, self.spot)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(T("Clic : ouvrir la carte de la zone", "Click: open the zone's map"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", GameTooltip_Hide)
    c:SetScript("OnClick", function(self)
        if not WorldMapFrame then return end
        if not WorldMapFrame:IsShown() then ToggleWorldMap() end
        if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(self.spot.map) end
    end)
    cards[i] = c
    return c
end

local function FillGrid()
    local list, color = SortedSpots()
    gridEmpty:SetShown(#list == 0)
    gridEmpty:SetText(T("Aucun spot pour ce mode : essayez « Tous ».", "No spot in this mode: try \"All\"."))
    for i, s in ipairs(list) do
        local c = Card(i)
        c.spot = s
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(s.map)
        local lo, hi = SpotRange(s)
        c.name:SetText(Hex(SpotColor(s)) .. Txt(s) .. "|r")
        c.zone:SetText(("%s  |cff888888(%d–%d)|r"):format(info and info.name or "?", lo, hi))
        FillMap(c.map, s)
        -- Encadré de la couleur du spot ; les spots gris (plus de points) en retrait.
        local col = COLORS[color[s]] or COLORS.unknown
        if c.SetBackdropBorderColor then c:SetBackdropBorderColor(col[1], col[2], col[3], 1) end
        c:SetAlpha(color[s] == "gray" and 0.55 or 1)
        c:Show()
    end
    for i = #list + 1, #cards do cards[i]:Hide() end
    grid:SetHeight(math.max(10, math.ceil(#list / COLS) * (CARD_H + GAP)))
end

local function Stats()
    local types, opens, spawns, steals = 0, 0, 0, 0
    for _, c in pairs(rec.chests) do types, opens, spawns = types + 1, opens + c.n, spawns + #c.spawns end
    for _, st in pairs(rec.steals) do steals = steals + st.n end
    return (T("Relevés : %d ouvertures de coffres (%d types, %d emplacements) · %d coffrets volés",
        "Records: %d chest opens (%d types, %d locations) · %d junkboxes stolen")):format(opens, types, spawns, steals)
end

StaticPopupDialogs.ROGUETIPS_LOCKPICK_CLEAR = {
    text = T("Effacer tous les relevés de crochetage (coffres et coffrets volés) ? C'est définitif.",
             "Delete all lockpicking records (chests and stolen junkboxes)? This cannot be undone."),
    button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function()
        wipe(rec.chests); wipe(rec.steals)
        Refresh()
        if panel:IsShown() then panel:GetScript("OnShow")(panel) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
local clear = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
clear:SetSize(200, 24)
clear:SetSize(160, 22)
clear:SetPoint("LEFT", statsText, "LEFT", 520, 0)
clear:SetText(T("Effacer les relevés", "Clear records"))

local share = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
share:SetSize(160, 22)
share:SetPoint("RIGHT", clear, "LEFT", -10, 0)
share:SetText(T("Partager mes relevés", "Share my records"))
share:SetScript("OnClick", function() lp.ShareAll() end)
share:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(T("Partager mes relevés", "Share my records"))
    GameTooltip:AddLine(T("Envoie tous vos emplacements de coffres et de vols au groupe et à la guilde (selon les cases de synchro). Il leur faut RogueTips.",
        "Sends all your chest and steal locations to your group and guild (per the sync boxes). They need RogueTips."), 1, 1, 1, true)
    GameTooltip:Show()
end)
share:SetScript("OnLeave", GameTooltip_Hide)
clear:SetScript("OnClick", function() StaticPopup_Show("ROGUETIPS_LOCKPICK_CLEAR") end)

panel:SetScript("OnShow", function()
    ReadSkill()
    local lines = SkillText() .. "\n|cffcccccc" .. SessionText() .. "|r"
    if HistoryText() then lines = lines .. "\n|cff999999" .. HistoryText() .. "|r" end
    skillLine:SetText(lines)
    for _, f in ipairs(refreshers) do f() end
    FillGrid()
    statsText:SetText(Stats())
end)

---------------------------------------------------------------------------
-- Synchro des relevés avec le groupe et la guilde (messages d'add-on, préfixe
-- RogueTipsLP, champs séparés par des tabulations, 255 octets au plus).
--  En direct :  C1 coffre carte x y nom      une ouverture (grise le coffre chez tous)
--               L1 coffre objet quantité      un objet trouvé dedans
--               M1 coffre cuivre              l'argent trouvé dedans
--               S1 coffret carte x y niv cible  un coffret volé
--  En bloc (bouton « Partager mes relevés ») : P1 (emplacement de coffre, âge de la
--  dernière ouverture, réapparition) et Q1 (lieu de vol, niveaux) ; les recevoir
--  plusieurs fois ne compte rien en double.
---------------------------------------------------------------------------
do
local PREFIX, SEND_GAP = "RogueTipsLP", 0.3
local queue, wait = {}, 0
local sender = CreateFrame("Frame")
sender:Hide()
sender:SetScript("OnUpdate", function(self, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    local m = table.remove(queue, 1)
    if not m then self:Hide() return end
    wait = SEND_GAP
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, m[1], m[2])
end)

-- Les canaux ouverts maintenant, selon les réglages.
local function Channels()
    local list = {}
    if cfg.syncGroup then
        if IsInRaid() then list[#list + 1] = "RAID" elseif IsInGroup() then list[#list + 1] = "PARTY" end
    end
    if cfg.syncGuild and IsInGuild() then list[#list + 1] = "GUILD" end
    return list
end

local function Send(text, channels)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return 0 end
    channels = channels or Channels()
    for _, ch in ipairs(channels) do queue[#queue + 1] = { text, ch } end
    if #channels > 0 then sender:Show() end
    return #channels
end

local function Clean(v) return (tostring(v or ""):gsub("[\t\n|]", " "):sub(1, 60)) end
local function Pos(m, x, y) return ("%d\t%.4f\t%.4f"):format(m, x, y) end

function lp.SendOpen(id, c, m, x, y)
    if m then Send(("C1\t%d\t%s\t%s"):format(id, Pos(m, x, y), Clean(c.name))) end
end
function lp.SendLoot(id, item, qty) Send(("L1\t%d\t%d\t%d"):format(id, item, qty)) end
function lp.SendMoney(c, copper)
    for id, o in pairs(rec.chests) do
        if o == c then Send(("M1\t%d\t%d"):format(id, copper)) return end
    end
end
function lp.SendSteal(id, m, x, y, level, target)
    Send(("S1\t%d\t%s\t%d\t%s"):format(id, Pos(m, x, y), tonumber(level) or 0, Clean(target)))
end

-- Tous mes relevés, au groupe et à la guilde. Renvoie le nombre de messages.
local lastShare = 0
function lp.ShareAll()
    local channels = Channels()
    if #channels == 0 then
        Print(T("Ni groupe ni guilde où partager (voir les cases de synchro).",
                "No group or guild to share with (see the sync boxes)."))
        return
    end
    if GetTime() - lastShare < 60 then
        Print(T("Partage déjà en cours ; réessayez dans une minute.", "Already sharing; try again in a minute."))
        return
    end
    lastShare = GetTime()
    local now, n = time(), 0
    for id, c in pairs(rec.chests) do
        for _, s in ipairs(c.spawns) do
            n = n + Send(("P1\t%d\t%s\t%d\t%d\t%s"):format(id, Pos(s.m, s.x, s.y),
                math.max(0, now - (s.t or now)), c.respawn or 0, Clean(c.name)), channels)
        end
    end
    for id, st in pairs(rec.steals) do
        for _, s in ipairs(st.spots) do
            n = n + Send(("Q1\t%d\t%s\t%d\t%d"):format(id, Pos(s.m, s.x, s.y), s.lo or 0, s.hi or 0), channels)
        end
    end
    Print((T("Partage de %d relevés (%s), environ %d s.", "Sharing %d records (%s), about %d s.")):format(
        n / #channels, table.concat(channels, ", "):lower(), math.ceil(n * SEND_GAP)))
end

-- Réception : un rafraîchissement de la carte par seconde au plus.
local pending = false
local function Changed()
    if pending then return end
    pending = true
    C_Timer.After(1, function() pending = false; if lp.Refresh then lp.Refresh() end end)
end

local function Chest(id, name)
    local c = rec.chests[id] or { n = 0, money = 0, loot = {}, spawns = {} }
    rec.chests[id] = c
    if name and name ~= "" and not c.name then c.name = name end
    return c
end

local function StealSpot(id, m, x, y)
    local st = rec.steals[id] or { n = 0, spots = {} }
    rec.steals[id] = st
    local s = Near(st.spots, m, x, y, STEAL_NEAR)
    if not s then
        s = { m = m, x = x, y = y, n = 0, targets = {} }
        st.spots[#st.spots + 1] = s
    end
    return st, s
end

local function Levels(s, lo, hi)
    if lo and lo > 0 then s.lo = math.min(s.lo or lo, lo) end
    if hi and hi > 0 then s.hi = math.max(s.hi or hi, hi) end
end

local HANDLERS = {
    C1 = function(from, id, m, x, y, name)
        local c = Chest(id, name)
        c.n = c.n + 1
        lp.RecordSpawn(c, m, x, y, from)
    end,
    L1 = function(_, id, item, qty)
        local c = Chest(id)
        local it = c.loot[item] or { n = 0 }
        it.n = it.n + math.min(tonumber(qty) or 1, 1000)
        it.link = it.link or select(2, GetItemInfo(item)) or ("item:" .. item)
        c.loot[item] = it
    end,
    M1 = function(_, id, copper)
        local c = Chest(id)
        c.money = c.money + math.min(tonumber(copper) or 0, 10000000)
    end,
    S1 = function(_, id, m, x, y, level, target)
        if not JUNKBOX[id] then return end
        local st, s = StealSpot(id, m, x, y)
        st.n, s.n = st.n + 1, s.n + 1
        level = tonumber(level)
        Levels(s, level, level)
        if target and target ~= "" then s.targets[target] = (s.targets[target] or 0) + 1 end
    end,
    P1 = function(from, id, m, x, y, age, respawn, name)
        local c = Chest(id, name)
        local t = time() - (tonumber(age) or 0)
        local s = Near(c.spawns, m, x, y, CHEST_NEAR)
        if not s then
            c.spawns[#c.spawns + 1] = { m = m, x = x, y = y, n = 0, t = t, by = from }
        elseif t > (s.t or 0) then
            s.t, s.by = t, from
        end
        respawn = tonumber(respawn)
        if respawn and respawn > 60 and (not c.respawn or respawn < c.respawn) then c.respawn = respawn end
    end,
    Q1 = function(_, id, m, x, y, lo, hi)
        if not JUNKBOX[id] then return end
        local _, s = StealSpot(id, m, x, y)
        Levels(s, tonumber(lo), tonumber(hi))
    end,
}

local function OnMessage(prefix, text, channel, from)
    if prefix ~= PREFIX or Secret(text) or Secret(from) or type(text) ~= "string" or type(from) ~= "string" then return end
    if channel == "GUILD" and not cfg.syncGuild then return end
    if (channel == "PARTY" or channel == "RAID") and not cfg.syncGroup then return end
    local name = Ambiguate(from, "none")
    if name == UnitName("player") then return end
    local kind, id, a, b, c, d, e, f = strsplit("\t", text)
    local h = HANDLERS[kind]
    id = tonumber(id)
    if not h or not id then return end
    if kind == "L1" or kind == "M1" then
        h(name, id, tonumber(a), b)
    else
        local m, x, y = tonumber(a), tonumber(b), tonumber(c)
        if not (m and x and y) or x < 0 or x > 1 or y < 0 or y > 1 then return end
        h(name, id, m, x, y, d, e, f)
    end
    Changed()
end

local recv = CreateFrame("Frame")
recv:RegisterEvent("CHAT_MSG_ADDON")
recv:RegisterEvent("PLAYER_LOGIN")
recv:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
        end
    elseif rec then
        OnMessage(...)
    end
end)
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
end

---------------------------------------------------------------------------
-- Événements
---------------------------------------------------------------------------

local ev = CreateFrame("Frame")
local didLoad = false
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("SKILL_LINES_CHANGED")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
ev:RegisterEvent("LOOT_READY")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("PLAYER_MONEY")
ev:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON or didLoad then return end
        didLoad = true
        RogueTipsDB = RogueTipsDB or {}
        local saved = RogueTipsDB.lockpickMap or {}
        RogueTipsDB.lockpickMap = saved
        saved.cfg = saved.cfg or {}
        for k, v in pairs(DEFAULTS) do if saved.cfg[k] == nil then saved.cfg[k] = v end end
        saved.chests = saved.chests or {}
        saved.steals = saved.steals or {}
        cfg, rec = saved.cfg, saved
        StartSession(saved)
        ns.Options.AddPage(panel, panel.name, "Interface\\Icons\\Spell_Nature_MoonKey", 4)
        HookMap()
    elseif event == "PLAYER_ENTERING_WORLD" then
        HookMap()
        ReadSkill()
    elseif event == "SKILL_LINES_CHANGED" then
        local before = skill
        ReadSkill()
        if skill ~= before then Refresh() end
    elseif event == "UNIT_SPELLCAST_SENT" then
        local _, target, _, spellID = ...
        if spellID == PICK_LOCK then pickName = Readable(target) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        if spellID == PICK_LOCK then pickAt = GetTime() end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        OnLoot()
    elseif event == "LOOT_CLOSED" then
        lootHandled = false
        if looting then lootEnd = GetTime() + 2 end  -- l'argent arrive parfois après
    elseif event == "PLAYER_MONEY" then
        if looting then
            local gained = GetMoney() - moneyBefore
            moneyBefore = GetMoney()
            if gained > 0 then
                looting.money = looting.money + gained
                if lp.SendMoney then lp.SendMoney(looting, gained) end
            end
            if lootEnd > 0 and GetTime() > lootEnd then looting, lootEnd = nil, 0 end
        end
    end
end)

-- Fin de la fenêtre d'argent même si PLAYER_MONEY ne revient pas.
C_Timer.NewTicker(5, function()
    if session then session.last = time() end  -- la session reste « en cours » tant qu'on joue
    if looting and lootEnd > 0 and GetTime() > lootEnd then looting, lootEnd = nil, 0 end
end)

function lp.ToggleDebug()
    debug = not debug
    Print("debug " .. T("crochetage ", "lockpicking ") .. (debug and T("activé", "on") or T("désactivé", "off")) .. ".")
end

-- Les SavedVariables sont chargées : Init.lua rejoue ADDON_LOADED pour ce module.
ns.onLoad[#ns.onLoad + 1] = function() ev:GetScript("OnEvent")(ev, "ADDON_LOADED", ADDON) end
end
