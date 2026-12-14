-- Poisons (module de RogueTips) :
--  1. État des deux armes (poison, temps et charges restants) et stock des sacs.
--  2. Un bouton sécurisé qui applique le poison du set à l'arme qui en a besoin :
--     un clic par arme (main droite puis main gauche). Macro « Poisons » : /click.
--  3. Icônes d'état, une par arme, en ligne ou en colonne, déplaçables dans le
--     Mode Édition (LibEditMode).
--  4. Alerte visuelle et sonore en arène, champ de bataille, raid et donjon.
--  5. Sets (poison par arme), partagés entre personnages, avec un code de partage.
--  6. Achat automatique des composants chez le marchand ; bouton Fabriquer.
--  7. Fenêtre Poisons et page « Poisons » de la fenêtre de réglages.
-- Les armes ne se changent pas en combat (règle du jeu) : le bouton garde ce
-- qu'il avait préparé avant le combat.

local ADDON, ns = ...
ns.modules = ns.modules or {}
ns.onLoad = ns.onLoad or {}
ns.modules[#ns.modules + 1] = function()
local _, class = UnitClass("player")
if class ~= "ROGUE" then return end

local FR = ns.lang == "frFR"
local function T(fr, en) return FR and fr or en end
local function Print(msg) print("|cff33ff99RogueTips|r : " .. msg) end
local function Secret(v) return issecretvalue and issecretvalue(v) end

local FAMILIES, REAGENTS, SOUNDS = ns.poisonFamilies or {}, ns.poisonReagents or {}, ns.poisonSounds or {}
local SLOTS = { 16, 17 }
local SLOT_KEY = { [16] = "mh", [17] = "oh" }
local POISONS_SPELL = 2842
local ICON = "Interface\\Icons\\Ability_Poisons"
local LEM = LibStub and LibStub("LibEditMode", true)

local DEFAULTS = {
    bar = true, vertical = false, swap = false, hideOk = false, scale = 100, sizeOk = 30, sizeLow = 48, point = { "CENTER", "CENTER", 0, -200 },
    useTime = true, minTime = 5, useCharges = true, minCharges = 10,
    rank = "strong", lowStock = 5,
    alertArena = true, alertPvp = true, alertRaid = true, alertParty = true,
    soundOn = true, sound = 1, volume = 80,
    autoBuy = false,
}
local cfg = CopyTable(DEFAULTS)
local db = { sets = {}, active = {}, enchants = {}, buy = {} }
local P = {}           -- fonctions partagées entre les sections
ns.poisons = P

local byItem, famByKey = {}, {}
for _, f in ipairs(FAMILIES) do
    f.label = T(f.fr, f.en)
    famByKey[f.key] = f
    for i, id in ipairs(f.ranks) do byItem[id] = { fam = f, rank = i } end
end
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII" }

local function ItemName(id)
    if C_Item and C_Item.GetItemNameByID then return C_Item.GetItemNameByID(id) end
    return (GetItemInfo(id))
end
local function ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    return GetItemIcon and GetItemIcon(id)
end
local function Usable(id)
    local f = (C_Item and C_Item.IsUsableItem) or IsUsableItem
    if not f then return true end
    local ok = f(id)
    return ok ~= false
end
local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end

local function Known()
    if IsPlayerSpell and IsPlayerSpell(POISONS_SPELL) then return true end
    if IsSpellKnown and IsSpellKnown(POISONS_SPELL) then return true end
    return (UnitLevel("player") or 0) >= 20
end

local function Duration(sec)
    sec = math.max(0, math.floor(sec))
    if sec >= 3600 then return ("%dh"):format(math.floor(sec / 3600)) end
    if sec >= 60 then return ("%dm"):format(math.floor(sec / 60)) end
    return ("%ds"):format(sec)
end

---------------------------------------------------------------------------
-- 1. Stock des sacs et état des armes
---------------------------------------------------------------------------

local stock = {}  -- itemID -> nombre dans les sacs

function P.ScanBags()
    wipe(stock)
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n = (C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots)(bag) or 0
        for slot = 1, n do
            local id, count
            if C_Container and C_Container.GetContainerItemInfo then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info then id, count = info.itemID, info.stackCount end
            else
                local _, c, _, _, _, _, _, _, _, i = GetContainerItemInfo(bag, slot)
                id, count = i, c
            end
            if id and not Secret(id) then stock[id] = (stock[id] or 0) + (count or 1) end
        end
    end
end

function P.FamilyStock(f)
    local n = 0
    for _, id in ipairs(f.ranks) do n = n + (stock[id] or 0) end
    return n
end

-- Le poison à utiliser pour une famille, selon le réglage du rang.
function P.Pick(f)
    local best, bestRank, bestCount
    for i, id in ipairs(f.ranks) do
        local c = stock[id] or 0
        if c > 0 and Usable(id) then
            local better = not best
                or (cfg.rank == "strong" and i > bestRank)
                or (cfg.rank == "weak" and i < bestRank)
                or (cfg.rank == "stock" and (c > bestCount or (c == bestCount and i > bestRank)))
            if better then best, bestRank, bestCount = id, i, c end
        end
    end
    return best
end

-- Nom du poison écrit dans l'infobulle de l'arme : « Poison instantané VI (30 min) ».
local scan
local function TooltipLines(slot)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local data = C_TooltipInfo.GetInventoryItem("player", slot)
        for _, l in ipairs(data and data.lines or {}) do
            if l.leftText and not Secret(l.leftText) then lines[#lines + 1] = l.leftText end
        end
        return lines
    end
    scan = scan or CreateFrame("GameTooltip", "RogueTipsPoisonScan", nil, "GameTooltipTemplate")
    scan:SetOwner(WorldFrame, "ANCHOR_NONE")
    scan:SetInventoryItem("player", slot)
    for i = 1, scan:NumLines() do
        local fs = _G["RogueTipsPoisonScanTextLeft" .. i]
        local text = fs and fs:GetText()
        if text and not Secret(text) then lines[#lines + 1] = text end
    end
    scan:Hide()
    return lines
end

local function TooltipPoison(slot)
    for _, text in ipairs(TooltipLines(slot)) do
        for id in pairs(byItem) do
            local name = ItemName(id)
            if name and text:sub(1, #name + 2) == name .. " (" then return id end
        end
    end
end

local ItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)
local function IsWeapon(slot)
    local id = GetInventoryItemID("player", slot)
    if not id or Secret(id) then return false end
    local classID = select(6, ItemInfoInstant(id))
    return classID == (Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2)
end

local weapon = { [16] = { left = 0, charges = 0 }, [17] = { left = 0, charges = 0 } }
P.weapon = weapon

function P.ReadWeapons()
    local r = { GetWeaponEnchantInfo() }
    for i, slot in ipairs(SLOTS) do
        local w, o = weapon[slot], (i - 1) * 4
        local has, exp, charges, ench = r[o + 1], r[o + 2], r[o + 3], r[o + 4]
        if not (Secret(has) or Secret(exp) or Secret(charges) or Secret(ench)) then
            w.equipped = IsWeapon(slot)
            w.has = has and true or false
            w.left = has and (exp or 0) / 1000 or 0
            w.charges = has and (charges or 0) or 0
            w.at = GetTime()
            w.item = nil
            if has then
                local item = ench and db.enchants[ench]
                if not item then
                    item = TooltipPoison(slot)
                    if item and ench then db.enchants[ench] = item end
                end
                w.item = item
            end
        end
    end
end

function P.Left(w) return math.max(0, (w.left or 0) - (GetTime() - (w.at or GetTime()))) end

---------------------------------------------------------------------------
-- 2. Sets et besoins
---------------------------------------------------------------------------

function P.ActiveName()
    local name = db.active[CharKey()]
    if name and db.sets[name] then return name end
end
function P.ActiveSet() local n = P.ActiveName(); return n and db.sets[n] end

function P.Wanted(slot)
    local s = P.ActiveSet()
    return s and famByKey[s[SLOT_KEY[slot]] or ""]
end

function P.IsLow(w)
    if not w.has then return true end
    if cfg.useTime and P.Left(w) < cfg.minTime * 60 then return true end
    if cfg.useCharges and w.charges > 0 and w.charges < cfg.minCharges then return true end
    return false
end

-- Famille à appliquer sur cette arme maintenant (nil : rien à faire).
function P.Needs(slot)
    local w, f = weapon[slot], P.Wanted(slot)
    if not f or not w.equipped then return nil end
    if not w.item or byItem[w.item].fam ~= f then return f end
    if P.IsLow(w) then return f end
end

-- Arme sans poison ou presque vide (pour l'alerte, avec ou sans set).
function P.Missing(slot)
    local w = weapon[slot]
    if not w.equipped then return false end
    if P.ActiveSet() then return P.Needs(slot) ~= nil end
    return P.IsLow(w)
end

local function Macro(slot, f)
    local id = f and P.Pick(f)
    if id then return ("/use item:%d\n/use %d"):format(id, slot), id end
end

---------------------------------------------------------------------------
-- 3. Bouton sécurisé « appliquer » et icônes d'état
---------------------------------------------------------------------------

local CVarBool = GetCVarBool or (C_CVar and C_CVar.GetCVarBool)
local CLICKS = CVarBool and CVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp"

-- Ce qui empêche d'appliquer, dit au joueur quand le bouton n'a rien à faire.
local apply = {}
local function Explain()
    if InCombatLockdown() or apply.next then return end
    if not P.ActiveSet() then
        Print(T("Aucun set de poisons choisi : ouvrez la fenêtre Poisons (/roguetips poisons).",
                "No poison set chosen: open the Poisons window (/roguetips poisons)."))
    elseif apply.reason then
        Print(apply.reason)
    end
end

-- Bouton invisible cliqué par la macro « Poisons » (/click RogueTipsPoisonApply) ;
-- il écoute l'appui et le relâchement, /click n'envoie que l'un des deux.
local applyButton = CreateFrame("Button", "RogueTipsPoisonApply", UIParent, "SecureActionButtonTemplate")
applyButton:SetSize(1, 1)
applyButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
applyButton:SetAlpha(0)
applyButton:EnableMouse(false)
applyButton:SetAttribute("type", "macro")
applyButton:SetAttribute("macrotext", "")
applyButton:RegisterForClicks("AnyUp", "AnyDown")
applyButton:HookScript("OnClick", function(_, _, down) if not down then Explain() end end)
local appliers = { applyButton }  -- boutons qui appliquent « le poison suivant »

local bar = CreateFrame("Frame", "RogueTipsPoisonBar", UIParent)
bar:SetSize(80, 40)
bar:SetClampedToScreen(true)
bar:SetMovable(true)
bar.editModeName = T("Poisons (RogueTips)", "Poisons (RogueTips)")
local icons = {}

local function NewIcon(slot)
    local b = CreateFrame("Button", "RogueTipsPoison" .. slot, bar, "SecureActionButtonTemplate")
    b:SetSize(36, 36)
    b:RegisterForClicks(CLICKS)
    b:SetAttribute("type1", "macro")
    b:SetAttribute("macrotext1", "")
    -- Maj + clic gauche sert à déplacer : il n'applique rien.
    b:SetAttribute("shift-type1", "macro")
    b:SetAttribute("shift-macrotext1", "")
    -- Le visuel est un cadre simple : sa taille peut changer même en combat
    -- (pas celle du bouton sécurisé).
    local face = CreateFrame("Frame", nil, b)
    face:SetPoint("CENTER")
    face:SetSize(36, 36)
    b.face = face
    b.icon = face:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.border = face:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.border:SetBlendMode("ADD")
    b.border:SetPoint("CENTER")
    b.border:SetSize(64, 64)
    b.time = face:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.time:SetPoint("TOP", face, "BOTTOM", 0, -1)
    b.charges = face:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.charges:SetPoint("BOTTOMRIGHT", -2, 2)
    b.hand = face:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.hand:SetPoint("TOPLEFT", 2, -2)
    b.hand:SetText(slot == 16 and T("D", "M") or T("G", "O"))
    -- Clignotement de l'alerte.
    b.flash = face:CreateTexture(nil, "OVERLAY")
    b.flash:SetAllPoints()
    b.flash:SetColorTexture(1, 0.1, 0.1, 0.45)
    b.flash:Hide()
    local ag = b.flash:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0.1); a:SetToAlpha(1); a:SetDuration(0.5)
    b.pulse = ag
    b.slot = slot
    b:HookScript("OnClick", function(_, button)
        -- (clic droit seul : le rack, géré en code sécurisé plus bas)
        if button == "RightButton" and IsShiftKeyDown() and P.ToggleWindow then P.ToggleWindow() end
    end)
    b:SetScript("OnEnter", function(self) self.hover = true; P.Paint(); P.IconTooltip(self) end)
    b:SetScript("OnLeave", function(self) self.hover = false; P.Paint(); GameTooltip:Hide() end)
    -- Roulette : set suivant ou précédent.
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(self, delta) P.WheelSet(delta, self) end)
    -- Maj + clic gauche maintenu : déplace la barre (hors combat), en plus du Mode Édition.
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function()
        if IsShiftKeyDown() and not InCombatLockdown() then
            bar.moving = true
            bar:StartMoving()
        end
    end)
    b:SetScript("OnDragStop", function()
        if not bar.moving then return end
        bar.moving = false
        bar:StopMovingOrSizing()
        local point, _, rel, x, y = bar:GetPoint()
        cfg.point = { point, rel, x, y }
    end)
    return b
end
-- Boutons qui appliquent le poison du set sur une arme donnée (icône, fenêtre).
local slotAppliers = { [16] = {}, [17] = {} }
for _, slot in ipairs(SLOTS) do
    icons[slot] = NewIcon(slot)
    slotAppliers[slot][1] = icons[slot]
end

---------------------------------------------------------------------------
-- Rack : clic droit sur une icône, les poisons des sacs s'ouvrent à côté ;
-- un clic applique celui-là sur cette arme. Ouverture et fermeture en code
-- sécurisé : marche aussi en combat (le contenu, lui, se prépare hors combat).
---------------------------------------------------------------------------

local RACK_SIZE, RACK_PER_ROW = 32, 3
local secure = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
local racks = {}

local function NewRack(slot)
    local icon = icons[slot]
    local rack = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    rack:SetFrameStrata("DIALOG")
    rack:Hide()
    if rack.SetBackdrop then
        rack:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        rack:SetBackdropColor(0.05, 0.05, 0.05, 0.85)
        rack:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)
    end
    rack.buttons = {}
    for i, fam in ipairs(FAMILIES) do
        local b = CreateFrame("Button", nil, rack, "SecureActionButtonTemplate")
        b:SetSize(RACK_SIZE, RACK_SIZE)
        b:RegisterForClicks(CLICKS)
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", "")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexture(ItemIcon(fam.ranks[#fam.ranks]) or ICON)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.count:SetPoint("BOTTOMRIGHT", -1, 1)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b.fam = fam
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.item and ItemName(self.item) or fam.label)
            GameTooltip:AddLine((T("Appliquer sur la %s", "Apply to the %s")):format(
                slot == 16 and T("main droite", "main hand") or T("main gauche", "off hand")), 1, 1, 1)
            GameTooltip:AddLine((T("%d dans les sacs", "%d in your bags")):format(P.FamilyStock(fam)), 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        -- Après le clic, le rack se referme.
        secure:WrapScript(b, "OnClick", [[ return nil, "close" ]], [[ self:GetParent():Hide() ]])
        rack.buttons[i] = b
    end
    -- (SetFrameRef n'est une méthode que des cadres SecureHandler : fonction globale)
    SecureHandlerSetFrameRef(icon, "rack", rack)
    -- Clic droit seul : ouvre ou ferme le rack (et n'applique rien).
    secure:WrapScript(icon, "OnClick", [[
        if button == "RightButton" and not IsShiftKeyDown() then
            local rack = self:GetFrameRef("rack")
            if rack:IsShown() then rack:Hide() else rack:Show() end
            return false
        end
    ]])
    return rack
end
for _, slot in ipairs(SLOTS) do racks[slot] = NewRack(slot) end

-- Contenu et place des racks (hors combat) : les poisons en stock, 3 par ligne,
-- au-dessus de l'icône (à côté si les icônes sont en colonne).
local function FillRacks()
    for _, slot in ipairs(SLOTS) do
        local rack, shown = racks[slot], {}
        for _, b in ipairs(rack.buttons) do
            local id = P.Pick(b.fam)
            b.item = id
            b:SetAttribute("macrotext", id and ("/use item:%d\n/use %d"):format(id, slot) or "")
            b.count:SetText(id and P.FamilyStock(b.fam) or "")
            b:SetShown(id ~= nil)
            if id then shown[#shown + 1] = b end
        end
        local n = #shown
        local cols = math.max(1, math.min(RACK_PER_ROW, n))
        local rows = math.max(1, math.ceil(n / RACK_PER_ROW))
        for i, b in ipairs(shown) do
            local row, col = math.floor((i - 1) / RACK_PER_ROW), (i - 1) % RACK_PER_ROW
            local inRow = math.min(RACK_PER_ROW, n - row * RACK_PER_ROW)
            b:ClearAllPoints()
            b:SetPoint("TOP", rack, "TOP", (col - (inRow - 1) / 2) * (RACK_SIZE + 4), -6 - row * (RACK_SIZE + 4))
        end
        rack:SetSize(cols * (RACK_SIZE + 4) + 8, rows * (RACK_SIZE + 4) + 8)
        rack:ClearAllPoints()
        if cfg.vertical then
            rack:SetPoint("RIGHT", icons[slot], "LEFT", -6, 0)
        else
            rack:SetPoint("BOTTOM", icons[slot], "TOP", 0, 8)
        end
        if n == 0 then rack:Hide() end
    end
end

-- Taille d'une icône : grande quand l'arme manque de poison, petite sinon.
local function IconSize(slot)
    local w = weapon[slot]
    return (w.equipped and P.Missing(slot)) and cfg.sizeLow or cfg.sizeOk
end

-- Place les icônes à leur taille du moment (hors combat : le bouton suit le visuel).
local function Arrange()
    if InCombatLockdown() then P.dirty = true return end
    local order = cfg.swap and { 17, 16 } or { 16, 17 }
    local s1, s2 = IconSize(order[1]), IconSize(order[2])
    local a, b = icons[order[1]], icons[order[2]]
    a:SetSize(s1, s1); b:SetSize(s2, s2)
    a:ClearAllPoints(); b:ClearAllPoints()
    if cfg.vertical then
        local w = math.max(s1, s2)
        a:SetPoint("TOP", bar, "TOP", 0, -2)
        b:SetPoint("TOP", a, "BOTTOM", 0, -18)
        bar:SetSize(w + 4, s1 + s2 + 40)
    else
        local h = math.max(s1, s2)
        a:SetPoint("LEFT", bar, "LEFT", 2, 7)
        b:SetPoint("LEFT", a, "RIGHT", 6, 0)
        bar:SetSize(s1 + s2 + 10, h + 20)
    end
end
P.Arrange = Arrange

function P.Layout()
    if InCombatLockdown() then P.dirty = true return end
    Arrange()
    bar:SetScale((cfg.scale or 100) / 100)
    bar:ClearAllPoints()
    local p = cfg.point or DEFAULTS.point
    bar:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    bar:SetShown(cfg.bar and Known())
end

function P.IconTooltip(b, inWindow)
    local w, slot = weapon[b.slot], b.slot
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(slot == 16 and T("Main droite", "Main hand") or T("Main gauche", "Off hand"))
    local link = GetInventoryItemLink("player", slot)
    if link and not Secret(link) then GameTooltip:AddLine(link) end
    if not w.equipped then
        GameTooltip:AddLine(T("Pas d'arme", "No weapon"), 0.6, 0.6, 0.6)
    elseif w.has then
        GameTooltip:AddLine(((w.item and ItemName(w.item)) or T("Enchantement temporaire", "Temporary enchant"))
            .. ("  |cffffffff%s|r"):format(Duration(P.Left(w))), 0.3, 1, 0.3)
        if w.charges > 0 then GameTooltip:AddLine((T("%d charges", "%d charges")):format(w.charges), 1, 1, 1) end
    else
        GameTooltip:AddLine(T("Aucun poison", "No poison"), 1, 0.3, 0.3)
    end
    local f = P.Wanted(slot)
    if f then
        GameTooltip:AddLine((T("Set « %s » : %s (%d en stock)", "Set \"%s\": %s (%d in bags)")):format(
            P.ActiveName(), f.label, P.FamilyStock(f)), 1, 0.82, 0)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(T("Clic gauche : appliquer le poison du set", "Left-click: apply the set's poison"), 0.8, 0.8, 0.8)
    if inWindow then GameTooltip:Show() return end
    GameTooltip:AddLine(T("Clic droit : choisir un poison", "Right-click: pick a poison"), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(T("Maj + clic droit : fenêtre Poisons", "Shift + right-click: Poisons window"), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(T("Roulette : changer de set", "Mouse wheel: change set"), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(T("Maj + clic gauche glissé : déplacer", "Shift + left-drag: move"), 0.6, 0.6, 0.6)
    if LEM then GameTooltip:AddLine(T("(ou dans le Mode Édition)", "(or in Edit Mode)"), 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

local function Paint()
    local resize = false
    for _, slot in ipairs(SLOTS) do
        local b, w = icons[slot], weapon[slot]
        local size = IconSize(slot)
        if b.face:GetWidth() ~= size then
            b.face:SetSize(size, size)
            b.border:SetSize(size * 64 / 36, size * 64 / 36)
            resize = true
        end
        local tex = w.item and ItemIcon(w.item)
        if not tex then
            local f = P.Wanted(slot)
            tex = f and ItemIcon(f.ranks[#f.ranks]) or GetInventoryItemTexture("player", slot) or ICON
        end
        b.icon:SetTexture(tex)
        local low = w.equipped and P.Missing(slot)
        b.icon:SetDesaturated(not w.has)
        b.border:SetShown(w.equipped)
        if low then b.border:SetVertexColor(1, 0.15, 0.15) else b.border:SetVertexColor(0.3, 1, 0.3) end
        b.time:SetText(w.has and Duration(P.Left(w)) or "")
        if low and w.has then b.time:SetTextColor(1, 0.3, 0.3) else b.time:SetTextColor(1, 1, 1) end
        b.charges:SetText(w.has and w.charges > 0 and w.charges or "")
        b:SetAlpha(w.equipped and 1 or 0.35)
        -- Option : l'icône s'efface quand son poison est en place (réapparaît au
        -- survol et dans le Mode Édition). Transparence seulement : permise en combat.
        local editing = LEM and LEM.IsInEditMode and LEM:IsInEditMode()
        b.face:SetAlpha((cfg.hideOk and not low and not b.hover and not editing) and 0 or 1)
    end
    if resize then Arrange() end
end
P.Paint = Paint

-- Prépare les macros des boutons (hors combat seulement).
function P.Update()
    P.ReadWeapons()
    Paint()
    if InCombatLockdown() then P.dirty = true return end
    P.dirty = false
    apply.next, apply.reason = nil, nil
    for _, slot in ipairs(SLOTS) do
        local f = P.Needs(slot)
        local text = Macro(slot, f)
        if text and not apply.next then
            for _, b in ipairs(appliers) do b:SetAttribute("macrotext", text) end
            apply.next = slot
        elseif f and not text and not apply.reason then
            apply.reason = (T("Plus de %s dans les sacs.", "No %s left in your bags.")):format(f.label)
        end
        -- L'icône applique toujours le poison voulu, même si le seuil n'est pas atteint.
        local text1 = Macro(slot, P.Wanted(slot)) or ""
        for _, b in ipairs(slotAppliers[slot]) do b:SetAttribute("macrotext1", text1) end
    end
    FillRacks()
    if not apply.next then
        for _, b in ipairs(appliers) do b:SetAttribute("macrotext", "") end
        if P.ActiveSet() and not apply.reason then
            apply.reason = T("Les deux armes ont leur poison.", "Both weapons have their poison.")
        end
    end
    if P.RefreshWindow then P.RefreshWindow() end
end

---------------------------------------------------------------------------
-- 4. Alerte en instance
---------------------------------------------------------------------------

local ALERT_KIND = { arena = "alertArena", pvp = "alertPvp", raid = "alertRaid", party = "alertParty" }
local lastSignature, restoreAt = nil, nil

-- test : appelé depuis les réglages ; dit si le client n'a pas ce son.
function P.PlayAlert(test)
    if not cfg.soundOn and not test then return end
    local s = SOUNDS[cfg.sound] or SOUNDS[1]
    local kit = s and ((SOUNDKIT and SOUNDKIT[s.kit]) or s.id)
    if not kit then return end
    -- Le volume passe par le canal « Dialogue », remis comme avant 4 s plus tard.
    if not restoreAt then
        restoreAt = { GetCVar("Sound_DialogVolume"), GetCVar("Sound_EnableDialog") }
        C_Timer.After(4, function()
            SetCVar("Sound_DialogVolume", restoreAt[1])
            SetCVar("Sound_EnableDialog", restoreAt[2])
            restoreAt = nil
        end)
    end
    SetCVar("Sound_EnableDialog", 1)
    SetCVar("Sound_DialogVolume", (cfg.volume or 80) / 100)
    local ok, willPlay = pcall(PlaySound, kit, "Dialog")
    if test and (not ok or willPlay == false) then
        Print((T("Le son « %s » n'existe pas sur ce client : choisissez-en un autre.",
            "The sound \"%s\" doesn't exist on this client: pick another one.")):format(T(s.fr, s.en)))
    end
end

local function Flash(on)
    for _, slot in ipairs(SLOTS) do
        local b = icons[slot]
        local show = on and P.Missing(slot)
        b.flash:SetShown(show)
        if show then b.pulse:Play() else b.pulse:Stop() end
    end
end

-- force : en entrant dans l'instance ou à l'appel ; sinon seulement si l'état change.
function P.CheckAlert(force)
    if not Known() then return end
    local inside, kind = IsInInstance()
    if not inside or not cfg[ALERT_KIND[kind] or ""] then lastSignature = nil; Flash(false) return end
    local names = {}
    for _, slot in ipairs(SLOTS) do
        if P.Missing(slot) then names[#names + 1] = slot == 16 and T("main droite", "main hand") or T("main gauche", "off hand") end
    end
    local signature = table.concat(names, ",")
    if #names == 0 then lastSignature = nil; Flash(false) return end
    if not force and signature == lastSignature then return end
    lastSignature = signature
    local text = (T("Poison à appliquer : %s", "Poison needed: %s")):format(table.concat(names, T(" et ", " and ")))
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.3, b = 0.3 })
    else
        UIErrorsFrame:AddMessage(text, 1, 0.3, 0.3)
    end
    Flash(true)
    C_Timer.After(10, function() Flash(false) end)
    P.PlayAlert()
end

---------------------------------------------------------------------------
-- 5. Codes de partage des sets : « RTP1:nom:mh:oh », plusieurs séparés par « ; »
---------------------------------------------------------------------------

local function CleanName(s) return (strtrim((s or ""):gsub("[:;|\n]", " "))):sub(1, 40) end

function P.Export(name)
    local s = db.sets[name]
    if not s then return "" end
    return ("RTP1:%s:%s:%s"):format(name, s.mh or "-", s.oh or "-")
end

function P.Import(code)
    local n = 0
    for part in (code or ""):gmatch("[^;]+") do
        local name, mh, oh = strtrim(part):match("^RTP1:([^:]+):([%w%-]+):([%w%-]+)$")
        name = name and CleanName(name)
        if name and name ~= "" then
            db.sets[name] = { mh = famByKey[mh] and mh or nil, oh = famByKey[oh] and oh or nil }
            n = n + 1
            db.active[CharKey()] = db.active[CharKey()] or name
        end
    end
    return n
end

function P.NewSet(name)
    name = CleanName(name)
    if name == "" then return end
    if db.sets[name] then
        Print((T("Un set s'appelle déjà « %s ».", "A set is already named \"%s\".")):format(name))
        return
    end
    db.sets[name] = {}
    db.active[CharKey()] = name
    P.Update()
    return name
end

local function FreeName(base)
    if not db.sets[base] then return base end
    for i = 2, 99 do
        local n = ("%s (%d)"):format(base, i)
        if not db.sets[n] then return n end
    end
end

function P.RenameSet(old, new)
    new = CleanName(new)
    if not db.sets[old] or new == "" or new == old then return end
    if db.sets[new] then
        Print((T("Un set s'appelle déjà « %s ».", "A set is already named \"%s\".")):format(new))
        return
    end
    db.sets[new], db.sets[old] = db.sets[old], nil
    for k, v in pairs(db.active) do if v == old then db.active[k] = new end end
    P.Update()
end

function P.DuplicateSet(name)
    local s = db.sets[name]
    if not s then return end
    local copy = FreeName(name)
    if not copy then return end
    db.sets[copy] = { mh = s.mh, oh = s.oh }
    db.active[CharKey()] = copy
    P.Update()
end

function P.SelectSet(name)
    if not db.sets[name] then return end
    db.active[CharKey()] = name
    P.Update()
end

function P.DeleteSet(name)
    db.sets[name] = nil
    for k, v in pairs(db.active) do if v == name then db.active[k] = nil end end
    P.Update()
end

function P.SetNames()
    local list = {}
    for name in pairs(db.sets) do list[#list + 1] = name end
    table.sort(list)
    return list
end

-- Choisit le poison d'une arme dans le set actif, sans rien appliquer.
function P.CyclePoison(slot, step)
    local s = P.ActiveSet()
    if not s then return end
    local key = SLOT_KEY[slot]
    local idx = 0
    for i, f in ipairs(FAMILIES) do if f.key == s[key] then idx = i end end
    idx = (idx + step) % (#FAMILIES + 1)
    s[key] = idx > 0 and FAMILIES[idx].key or nil
    P.Update()
end

---------------------------------------------------------------------------
-- 6. Achat automatique des composants
---------------------------------------------------------------------------

function P.AutoBuy()
    if not cfg.autoBuy or not GetMerchantNumItems then return end
    P.ScanBags()
    local bought = {}
    for i = 1, GetMerchantNumItems() do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        local want = id and tonumber(db.buy[id])
        if want and want > 0 then
            local need = want - (stock[id] or 0)
            local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)) or 1
            local total = 0
            while need > 0 do
                local q = math.min(need, math.max(1, maxStack))
                BuyMerchantItem(i, q)
                need, total = need - q, total + q
            end
            if total > 0 then bought[#bought + 1] = ("%d × %s"):format(total, ItemName(id) or ("#" .. id)) end
        end
    end
    if #bought > 0 then Print(T("Acheté : ", "Bought: ") .. table.concat(bought, ", ")) end
end

---------------------------------------------------------------------------
-- 7. Fenêtre Poisons
---------------------------------------------------------------------------

local win
local function Button(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

local function Box(self) return (self.GetEditBox and self:GetEditBox()) or self.editBox or self.EditBox end

StaticPopupDialogs["ROGUETIPS_POISON_NEWSET"] = {
    text = T("Nom du nouveau set de poisons :", "Name of the new poison set:"),
    button1 = OKAY, button2 = CANCEL, hasEditBox = true, maxLetters = 40,
    OnAccept = function(self) P.NewSet(Box(self):GetText()) end,
    EditBoxOnEnterPressed = function(self) P.NewSet(self:GetText()); self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["ROGUETIPS_POISON_RENAME"] = {
    text = T("Nouveau nom du set « %s » :", "New name for the set \"%s\":"),
    button1 = OKAY, button2 = CANCEL, hasEditBox = true, maxLetters = 40,
    OnShow = function(self, name)
        local eb = Box(self)
        eb:SetText(name or ""); eb:HighlightText(); eb:SetFocus()
    end,
    OnAccept = function(self, name) P.RenameSet(name, Box(self):GetText()) end,
    EditBoxOnEnterPressed = function(self)
        local dialog = self:GetParent()
        P.RenameSet(dialog.data, self:GetText()); dialog:Hide()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["ROGUETIPS_POISON_DELETE"] = {
    text = T("Supprimer le set « %s » ?", "Delete the set \"%s\"?"),
    button1 = YES, button2 = NO,
    OnAccept = function(_, name) P.DeleteSet(name) end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["ROGUETIPS_POISON_EXPORT"] = {
    text = T("Code du set (Ctrl+C pour copier) :", "Set code (Ctrl+C to copy):"),
    button1 = CLOSE, hasEditBox = true, editBoxWidth = 260,
    OnShow = function(self, code)
        local eb = Box(self)
        eb:SetText(code or ""); eb:HighlightText(); eb:SetFocus()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["ROGUETIPS_POISON_IMPORT"] = {
    text = T("Collez un code de set (RTP1:…) :", "Paste a set code (RTP1:…):"),
    button1 = OKAY, button2 = CANCEL, hasEditBox = true, editBoxWidth = 260, maxLetters = 1000,
    OnAccept = function(self)
        local n = P.Import(Box(self):GetText())
        Print(n > 0 and (T("%d set(s) importé(s).", "%d set(s) imported.")):format(n)
            or T("Code non reconnu.", "Code not recognized."))
        P.Update()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Met un poison (clé de famille, ou nil) sur une arme dans le set actif, sans rien
-- appliquer. Sans set, en crée un.
function P.SetPoison(slot, key)
    if not P.ActiveSet() then P.NewSet(T("Mon set", "My set")) end
    local s = P.ActiveSet()
    if not s then return end
    s[SLOT_KEY[slot]] = key
    PlaySound(SOUNDKIT.IG_ABILITY_ICON_DROP or 838)
    P.Update()
end

local function Backdrop(f, alpha)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.05, 0.05, 0.05, alpha or 0.7)
    f:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)
end

-- Glisser-déposer : l'icône du poison suit la souris ; lâchée sur une arme, elle
-- s'y range dans le set. Un poison tiré des sacs se dépose aussi sur une arme.
local dragIcon, dragFam
local function StartDrag(fam)
    dragFam = fam
    if not dragIcon then
        dragIcon = CreateFrame("Frame", nil, UIParent)
        dragIcon:SetSize(36, 36)
        dragIcon:SetFrameStrata("TOOLTIP")
        dragIcon.tex = dragIcon:CreateTexture(nil, "ARTWORK")
        dragIcon.tex:SetAllPoints()
        dragIcon:SetScript("OnUpdate", function(self)
            local x, y = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            self:ClearAllPoints()
            self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
        end)
    end
    dragIcon.tex:SetTexture(ItemIcon(fam.ranks[#fam.ranks]) or ICON)
    dragIcon:Show()
    PlaySound(SOUNDKIT.IG_ABILITY_ICON_PICKUP or 837)
end
local function StopDrag()
    if dragIcon then dragIcon:Hide() end
    local fam = dragFam
    dragFam = nil
    if not fam or not win then return end
    for slot, s in pairs(win.slots) do
        if s:IsMouseOver() then P.SetPoison(slot, fam.key) return end
    end
end

local function NewSlot(slot)
    local b = CreateFrame("Button", "RogueTipsPoisonSlot" .. slot, win, "SecureActionButtonTemplate")
    b:SetSize(58, 58)
    b:RegisterForClicks(CLICKS)
    b:SetAttribute("type1", "macro")
    b:SetAttribute("macrotext1", "")
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(slot == 16 and "Interface\\PaperDoll\\UI-PaperDoll-Slot-MainHand"
        or "Interface\\PaperDoll\\UI-PaperDoll-Slot-SecondaryHand")
    b.bg:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    b.border:SetPoint("CENTER")
    b.border:SetSize(100, 100)
    -- Poison voulu par le set, en coin.
    b.poison = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.poison:SetSize(26, 26)
    b.poison:SetPoint("BOTTOMRIGHT", 6, -6)
    b.poisonRing = b:CreateTexture(nil, "OVERLAY", nil, 3)
    b.poisonRing:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.poisonRing:SetBlendMode("ADD")
    b.poisonRing:SetPoint("CENTER", b.poison)
    b.poisonRing:SetSize(48, 48)
    b.hand = b:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    b.hand:SetPoint("BOTTOM", b, "TOP", 0, 6)
    b.hand:SetText(slot == 16 and T("Main droite", "Main hand") or T("Main gauche", "Off hand"))
    b.state = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.state:SetPoint("TOP", b, "BOTTOM", 0, -8)
    b.state:SetWidth(150)
    b.state:SetSpacing(2)
    b.slot = slot
    b:HookScript("OnClick", function(_, button)
        if button == "RightButton" and not InCombatLockdown() then P.SetPoison(slot, nil) end
    end)
    -- Un poison tiré des sacs.
    local function Receive()
        local kind, id = GetCursorInfo()
        if kind == "item" and byItem[id] then
            ClearCursor()
            P.SetPoison(slot, byItem[id].fam.key)
        end
    end
    b:SetScript("OnReceiveDrag", Receive)
    b:HookScript("OnMouseUp", function() if GetCursorInfo() == "item" then Receive() end end)
    b:SetScript("OnEnter", function(self)
        P.IconTooltip(self, true)
        GameTooltip:AddLine(T("Déposez un poison ici pour l'ajouter au set ; clic droit : le retirer.",
            "Drop a poison here to put it in the set; right-click: remove it."), 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    slotAppliers[slot][#slotAppliers[slot] + 1] = b
    return b
end

local function NewPoison(fam)
    local b = CreateFrame("Button", nil, win)
    b:SetSize(42, 42)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    b.border:SetPoint("CENTER")
    b.border:SetSize(72, 72)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.name = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.name:SetPoint("TOP", b, "BOTTOM", 0, -3)
    b.name:SetWidth(96)
    b.name:SetHeight(24)
    b.name:SetJustifyV("TOP")
    b.name:SetText(fam.label)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() StartDrag(fam) end)
    b:SetScript("OnDragStop", StopDrag)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(fam.label)
        for i = #fam.ranks, 1, -1 do
            local c = stock[fam.ranks[i]] or 0
            if c > 0 then GameTooltip:AddDoubleLine(ItemName(fam.ranks[i]) or (fam.label .. " " .. ROMAN[i]), "×" .. c, 1, 1, 1, 1, 1, 1) end
        end
        if P.FamilyStock(fam) == 0 then GameTooltip:AddLine(T("Aucun dans les sacs", "None in your bags"), 0.6, 0.6, 0.6) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(T("Glissez-le sur une arme pour l'ajouter au set.", "Drag it onto a weapon to put it in the set."), 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b.fam = fam
    return b
end

local NewSetRow
-- Une ligne de la liste des sets : ses deux poisons, son nom. Clic : le choisir ;
-- double-clic : renommer ; clic droit : menu ; au survol, renommer et supprimer.
local SET_ROWS = 10
local function SetMenu(owner, name)
    local items = {
        { T("Renommer", "Rename"), function() StaticPopup_Show("ROGUETIPS_POISON_RENAME", name, nil, name) end },
        { T("Dupliquer", "Duplicate"), function() P.DuplicateSet(name) end },
        { T("Partager (code)", "Share (code)"), function() StaticPopup_Show("ROGUETIPS_POISON_EXPORT", nil, nil, P.Export(name)) end },
        { T("Supprimer", "Delete"), function() StaticPopup_Show("ROGUETIPS_POISON_DELETE", name, nil, name) end },
    }
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(name)
            for _, it in ipairs(items) do root:CreateButton(it[1], it[2]) end
        end)
    else
        items[3][2]()  -- sans menu : le code du set
    end
end

local function TinyButton(parent, texture, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    b:SetNormalTexture(texture)
    b:SetHighlightTexture(texture, "ADD")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(tip); GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) GameTooltip:Hide(); if not parent:IsMouseOver() then parent.tools:Hide() end end)
    return b
end

NewSetRow = function(list, i)
    local r = CreateFrame("Button", nil, list)
    r:SetSize(150, 28)
    r:SetPoint("TOPLEFT", 8, -28 - (i - 1) * 30)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(1, 0.82, 0, 0.18)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.mh = r:CreateTexture(nil, "ARTWORK")
    r.mh:SetSize(20, 20)
    r.mh:SetPoint("LEFT", 2, 0)
    r.oh = r:CreateTexture(nil, "ARTWORK")
    r.oh:SetSize(20, 20)
    r.oh:SetPoint("LEFT", r.mh, "RIGHT", 2, 0)
    r.name = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    r.name:SetPoint("LEFT", r.oh, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", -2, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.tools = CreateFrame("Frame", nil, r)
    r.tools:SetAllPoints()
    r.tools:Hide()
    local del = TinyButton(r, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", T("Supprimer", "Delete"),
        function() StaticPopup_Show("ROGUETIPS_POISON_DELETE", r.set, nil, r.set) end)
    del:SetParent(r.tools)
    del:SetPoint("RIGHT", -2, 0)
    local ren = TinyButton(r, "Interface\\Buttons\\UI-GuildButton-PublicNote-Up", T("Renommer", "Rename"),
        function() StaticPopup_Show("ROGUETIPS_POISON_RENAME", r.set, nil, r.set) end)
    ren:SetParent(r.tools)
    ren:SetPoint("RIGHT", del, "LEFT", -2, 0)
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" then SetMenu(self, self.set) else P.SelectSet(self.set) end
    end)
    r:SetScript("OnDoubleClick", function(self) StaticPopup_Show("ROGUETIPS_POISON_RENAME", self.set, nil, self.set) end)
    r:SetScript("OnEnter", function(self)
        self.tools:Show()
        self.name:SetPoint("RIGHT", -40, 0)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.set)
        local s = db.sets[self.set] or {}
        GameTooltip:AddDoubleLine(T("Main droite", "Main hand"), s.mh and famByKey[s.mh] and famByKey[s.mh].label or "-", 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine(T("Main gauche", "Off hand"), s.oh and famByKey[s.oh] and famByKey[s.oh].label or "-", 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(T("Clic : choisir · double-clic : renommer · clic droit : menu",
            "Click: choose · double-click: rename · right-click: menu"), 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        if not self:IsMouseOver() then self.tools:Hide(); self.name:SetPoint("RIGHT", -2, 0) end
    end)
    return r
end

function P.RefreshSetList()
    if not win then return end
    local names, active = P.SetNames(), P.ActiveName()
    win.setOffset = math.min(win.setOffset, math.max(0, #names - SET_ROWS))
    for i, r in ipairs(win.setRows) do
        local name = names[i + win.setOffset]
        r.set = name
        r:SetShown(name ~= nil)
        if name then
            local s = db.sets[name]
            r.name:SetText(name)
            r.sel:SetShown(name == active)
            for _, k in ipairs({ "mh", "oh" }) do
                local fam = famByKey[s[k] or ""]
                r[k]:SetTexture(fam and ItemIcon(fam.ranks[#fam.ranks]) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
            end
        end
    end
end

local function BuildWindow()
    local ok, f = pcall(CreateFrame, "Frame", "RogueTipsPoisons", UIParent, "PortraitFrameTemplate")
    if not ok or not f then f = CreateFrame("Frame", "RogueTipsPoisons", UIParent, "BasicFrameTemplateWithInset") end
    win = f
    f:SetSize(570, 500)
    f:SetPoint("CENTER", 200, 0)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "RogueTipsPoisons")
    local portrait = f.PortraitContainer and f.PortraitContainer.portrait or f.portrait
    if portrait then portrait:SetTexture(ICON) end
    local title = f.TitleContainer and f.TitleContainer.TitleText or f.TitleText
    if not title then
        title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", 0, -6)
    end
    title:SetText("Poisons")

    -- Liste des sets, à gauche.
    local list = CreateFrame("Frame", nil, f, "BackdropTemplate")
    list:SetPoint("TOPLEFT", 12, -64)
    list:SetPoint("BOTTOMLEFT", 12, 42)
    list:SetWidth(166)
    Backdrop(list)
    local lt = list:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    lt:SetPoint("TOPLEFT", 10, -9)
    lt:SetText(T("Sets", "Sets"))
    f.setRows, f.setOffset = {}, 0
    for i = 1, SET_ROWS do f.setRows[i] = NewSetRow(list, i) end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        local max = math.max(0, #P.SetNames() - SET_ROWS)
        f.setOffset = math.min(max, math.max(0, f.setOffset - delta))
        P.RefreshSetList()
    end)
    local bImport = Button(list, T("Importer un code", "Import a code"), 150, function() StaticPopup_Show("ROGUETIPS_POISON_IMPORT") end)
    bImport:SetPoint("BOTTOM", 0, 8)
    local bNew = Button(list, T("+ Nouveau set", "+ New set"), 150, function() StaticPopup_Show("ROGUETIPS_POISON_NEWSET") end)
    bNew:SetPoint("BOTTOM", bImport, "TOP", 0, 4)

    -- Les deux armes : main gauche à gauche, main droite à droite.
    local arms = CreateFrame("Frame", nil, f, "BackdropTemplate")
    arms:SetPoint("TOPLEFT", 186, -30)
    arms:SetPoint("TOPRIGHT", -12, -30)
    arms:SetHeight(150)
    Backdrop(arms)
    f.slots = { [17] = NewSlot(17), [16] = NewSlot(16) }
    f.slots[17]:SetPoint("TOP", arms, "TOPLEFT", 94, -32)
    f.slots[16]:SetPoint("TOP", arms, "TOPRIGHT", -94, -32)

    -- Bouton qui enchaîne les deux armes.
    local go = CreateFrame("Button", "RogueTipsPoisonApplyWindow", f, "UIPanelButtonTemplate,SecureActionButtonTemplate")
    go:SetSize(260, 28)
    go:SetPoint("TOP", arms, "BOTTOM", 0, -8)
    go:RegisterForClicks(CLICKS)
    go:SetAttribute("type", "macro")
    go:SetAttribute("macrotext", "")
    go:HookScript("OnClick", Explain)
    appliers[#appliers + 1] = go
    f.go = go

    -- Les poisons : 3 par ligne, la dernière centrée.
    local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
    box:SetPoint("TOP", go, "BOTTOM", 0, -8)
    box:SetPoint("LEFT", 186, 0)
    box:SetPoint("RIGHT", -12, 0)
    box:SetHeight(176)
    Backdrop(box)
    local head = box:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    head:SetPoint("TOPLEFT", 12, -10)
    head:SetText(T("Poisons (glissez-les sur une arme)", "Poisons (drag them onto a weapon)"))
    f.poisons = {}
    local perRow, n = 3, #FAMILIES
    for i, fam in ipairs(FAMILIES) do
        local b = NewPoison(fam)
        local row, col = math.floor((i - 1) / perRow), (i - 1) % perRow
        local inRow = math.min(perRow, n - row * perRow)
        local x = (col - (inRow - 1) / 2) * 112
        b:SetPoint("TOP", box, "TOP", x, -34 - row * 72)
        f.poisons[i] = b
    end

    -- Composants et boutons du bas.
    f.reagents = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.reagents:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 6, -8)
    f.reagents:SetWidth(360)
    f.reagents:SetJustifyH("LEFT")
    f.reagents:SetSpacing(2)

    local craft = CreateFrame("Button", "RogueTipsPoisonCraft", f, "UIPanelButtonTemplate,SecureActionButtonTemplate")
    craft:SetSize(130, 22)
    craft:SetPoint("BOTTOMLEFT", 16, 12)
    craft:SetText(T("Fabriquer", "Craft"))
    craft:RegisterForClicks(CLICKS)
    craft:SetAttribute("type", "spell")
    craft:SetAttribute("spell", POISONS_SPELL)
    local settings = Button(f, T("Réglages", "Settings"), 130, function()
        if P.panel and ns.Options then ns.Options.Open(P.panel) end
    end)
    settings:SetPoint("BOTTOMRIGHT", -16, 12)
end

-- Nom du set affiché un instant au-dessus des icônes.
local setLabel = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
setLabel:SetPoint("BOTTOM", bar, "TOP", 0, 2)
setLabel:Hide()
local labelUntil = 0

function P.WheelSet(delta, icon)
    if #P.SetNames() < 2 then
        if #P.SetNames() == 0 then Print(T("Aucun set : créez-en un dans la fenêtre Poisons.", "No set: create one in the Poisons window.")) end
        return
    end
    P.CycleSet(delta > 0 and -1 or 1)
    setLabel:SetText(P.ActiveName() .. (InCombatLockdown() and T(" |cffff9933(après le combat)|r", " |cffff9933(after combat)|r") or ""))
    setLabel:Show()
    labelUntil = GetTime() + 2
    C_Timer.After(2.1, function() if GetTime() >= labelUntil then setLabel:Hide() end end)
    if icon and GameTooltip:IsOwned(icon) then P.IconTooltip(icon) end
end

function P.CycleSet(step)
    local names = P.SetNames()
    if #names == 0 then return end
    local cur, idx = P.ActiveName(), 0
    for i, n in ipairs(names) do if n == cur then idx = i end end
    idx = (idx - 1 + step) % #names + 1
    db.active[CharKey()] = names[idx]
    P.Update()
end

function P.RefreshWindow()
    if not win or not win:IsShown() then return end
    P.ScanBags()
    local name = P.ActiveName()
    P.RefreshSetList()
    for slot, b in pairs(win.slots) do
        local w = weapon[slot]
        local tex = GetInventoryItemTexture("player", slot)
        b.icon:SetTexture(tex)
        b.icon:SetShown(tex ~= nil)
        local f = P.Wanted(slot)
        b.poison:SetTexture(f and ItemIcon(f.ranks[#f.ranks]) or nil)
        b.poison:SetShown(f ~= nil)
        b.poisonRing:SetShown(f ~= nil)
        if f then
            local empty = P.FamilyStock(f) == 0
            b.poison:SetDesaturated(empty)
            if empty then b.poisonRing:SetVertexColor(1, 0.2, 0.2) else b.poisonRing:SetVertexColor(0.3, 1, 0.3) end
        end
        local now
        if not w.equipped then
            now = T("|cff888888Pas d'arme|r", "|cff888888No weapon|r")
        elseif w.has then
            now = ("%s%s|r  %s%s"):format(P.IsLow(w) and "|cffff5555" or "|cff55ff55",
                (w.item and ItemName(w.item)) or T("Enchantement", "Enchant"), Duration(P.Left(w)),
                w.charges > 0 and (" · %d"):format(w.charges) or "")
        else
            now = T("|cffff5555Aucun poison|r", "|cffff5555No poison|r")
        end
        b.state:SetText(now .. "\n" .. (f and ("|cffffd100%s :|r %s"):format(T("Set", "Set"), f.label)
            or T("|cff888888Set : rien|r", "|cff888888Set: none|r")))
    end
    if InCombatLockdown() then
        win.go:SetText(T("En combat", "In combat"))
    elseif apply.next then
        win.go:SetText((T("Appliquer : %s", "Apply: %s")):format(apply.next == 16 and T("main droite", "main hand") or T("main gauche", "off hand")))
    else
        win.go:SetText(T("Rien à appliquer", "Nothing to apply"))
    end
    for _, b in ipairs(win.poisons) do
        local fam = b.fam
        local total = P.FamilyStock(fam)
        b.icon:SetTexture(ItemIcon(fam.ranks[#fam.ranks]) or ICON)
        b.icon:SetDesaturated(total == 0)
        b.count:SetText(total > 0 and total or "")
        if total > 0 and total < cfg.lowStock then b.count:SetTextColor(1, 0.6, 0.2) else b.count:SetTextColor(1, 1, 1) end
        local best = total > 0 and P.Pick(fam)
        b.name:SetText(fam.label .. (best and ("\n|cffaaaaaa%s|r"):format(ROMAN[byItem[best].rank] or "") or ""))
    end
    local parts = {}
    for _, r in ipairs(REAGENTS) do
        local c, want = stock[r.id] or 0, tonumber(db.buy[r.id]) or 0
        if c > 0 or want > 0 then
            parts[#parts + 1] = ("%s %d%s"):format(ItemName(r.id) or T(r.fr, r.en), c, want > 0 and ("/" .. want) or "")
        end
    end
    win.reagents:SetText("|cffffd100" .. T("Composants : ", "Reagents: ") .. "|r" .. (#parts > 0 and table.concat(parts, "  ·  ")
        or T("|cff888888aucun dans les sacs|r", "|cff888888none in your bags|r")))
end

-- La fenêtre a des boutons sécurisés : elle ne s'ouvre ni ne se ferme en combat.
function P.ToggleWindow()
    if InCombatLockdown() then
        Print(T("La fenêtre Poisons ne s'ouvre pas en combat.", "The Poisons window can't open in combat."))
        return
    end
    if not win then BuildWindow() end
    if win:IsShown() then win:Hide() else win:Show(); P.Update() end
end

---------------------------------------------------------------------------
-- 8. Page « Poisons » de la fenêtre de réglages
---------------------------------------------------------------------------

local panel = CreateFrame("Frame")
panel.name = "Poisons"
P.panel = panel
local refreshers = {}
local function Refresh() for _, r in ipairs(refreshers) do r() end end

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("Poisons")
local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
sub:SetWidth(680)
sub:SetJustifyH("LEFT")
sub:SetText(T("Icônes d'état des armes, application en un clic, alertes en instance, sets et achat des composants. Macro « Poisons » : applique le poison suivant.",
    "Weapon status icons, one-click application, instance alerts, sets and reagent buying. \"Poisons\" macro: applies the next poison."))

local function Changed() P.Layout(); P.Update() end

local function Check(anchor, x, y, label, key, after)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    text:SetText(label)
    text:SetWidth(290); text:SetJustifyH("LEFT"); text:SetWordWrap(false)
    cb:SetScript("OnClick", function(self) cfg[key] = self:GetChecked() and true or false; (after or Changed)() end)
    refreshers[#refreshers + 1] = function() cb:SetChecked(cfg[key]) end
    return cb
end

local sliders = 0
local function Slider(anchor, x, y, min, max, step, label, key)
    sliders = sliders + 1
    local name = "RogueTipsPoisonSlider" .. sliders
    local s = CreateFrame("Slider", name, panel, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    s:SetWidth(240)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    _G[name .. "Low"]:SetText(min)
    _G[name .. "High"]:SetText(max)
    local function Label(v) _G[name .. "Text"]:SetText(label(v)) end
    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v / step + 0.5) * step
        Label(v)
        if v == cfg[key] then return end
        cfg[key] = v
        Changed()
    end)
    refreshers[#refreshers + 1] = function() s:SetValue(cfg[key]); Label(cfg[key]) end
    return s
end

local function Header(anchor, x, y, text)
    local h = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    h:SetText(text)
    return h
end

-- Colonne de gauche : icônes, seuils, rang.
local hBar = Header(sub, 0, -18, T("Icônes", "Icons"))
local cbBar = Check(hBar, -4, -4, T("Afficher les icônes des armes", "Show the weapon icons"), "bar")
local cbHide = Check(cbBar, 0, -2, T("Cacher l'icône quand le poison est en place", "Hide an icon while its poison is fine"), "hideOk")
local cbVert = Check(cbHide, 0, -2, T("En colonne", "In a column"), "vertical")
local cbSwap = Check(cbBar, 0, -2, T("Inverser l'ordre", "Swap the order"), "swap")
cbSwap:SetPoint("TOPLEFT", cbVert, "TOPLEFT", 150, 0)
local sLowSize = Slider(cbVert, 8, -22, 20, 80, 2, function(v) return (T("Poison manquant : %d px", "Poison missing: %d px")):format(v) end, "sizeLow")
local sScale = Slider(sLowSize, 0, -34, 16, 64, 2, function(v) return (T("Poison appliqué : %d px", "Poison applied: %d px")):format(v) end, "sizeOk")

local hRe = Header(sScale, -4, -24, T("Réappliquer quand il reste…", "Reapply when there is…"))
local cbTime = Check(hRe, -4, -4, T("moins de X minutes", "less than X minutes"), "useTime")
local sTime = Slider(cbTime, 8, -20, 1, 30, 1, function(v) return (T("%d min", "%d min")):format(v) end, "minTime")
local cbCharges = Check(sTime, -8, -22, T("moins de X charges", "fewer than X charges"), "useCharges")
local sCharges = Slider(cbCharges, 8, -20, 1, 60, 1, function(v) return (T("%d charges", "%d charges")):format(v) end, "minCharges")

local hRank = Header(sCharges, -4, -24, T("Poison utilisé dans les sacs", "Poison used from your bags"))
local RANKS = {
    { "strong", T("Le rang le plus fort", "The strongest rank") },
    { "weak", T("Le rang le plus faible", "The weakest rank") },
    { "stock", T("Le plus en stock", "The one with the most in bags") },
}
local radios, prevRadio = {}, hRank
for i, r in ipairs(RANKS) do
    local rb = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
    rb:SetPoint("TOPLEFT", prevRadio, "BOTTOMLEFT", i == 1 and 2 or 0, i == 1 and -8 or -4)
    local text = rb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", rb, "RIGHT", 4, 0)
    text:SetText(r[2])
    rb:SetScript("OnClick", function() cfg.rank = r[1]; Refresh(); P.Update() end)
    rb.value = r[1]
    radios[i], prevRadio = rb, rb
end
refreshers[#refreshers + 1] = function() for _, rb in ipairs(radios) do rb:SetChecked(rb.value == cfg.rank) end end
local sLow = Slider(prevRadio, 6, -24, 0, 20, 1, function(v) return (T("Stock bas sous : %d", "Low stock under: %d")):format(v) end, "lowStock")

-- Colonne de droite : alertes, son, achat.
local hAlert = Header(sub, 370, -18, T("Alerte quand une arme manque de poison", "Alert when a weapon lacks poison"))
local cbArena = Check(hAlert, -4, -4, T("Arène", "Arena"), "alertArena")
local cbPvp = Check(cbArena, 0, -2, T("Champ de bataille", "Battleground"), "alertPvp")
local cbRaid = Check(cbPvp, 0, -2, T("Raid", "Raid"), "alertRaid")
local cbParty = Check(cbRaid, 0, -2, T("Donjon", "Dungeon"), "alertParty")
local cbSound = Check(cbParty, 0, -8, T("Avec un son", "With a sound"), "soundOn")

-- Liste déroulante des sons (choisir un son le fait entendre) ; à défaut, < nom >.
local function SoundLabel(i) local s = SOUNDS[i]; return s and T(s.fr, s.en) or "?" end
local function ChooseSound(i) cfg.sound = i; Refresh(); P.PlayAlert(true) end
local okDrop, soundMenu = pcall(CreateFrame, "DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
if okDrop and soundMenu and soundMenu.SetupMenu then
    soundMenu:SetWidth(200)
    soundMenu:SetPoint("TOPLEFT", cbSound, "BOTTOMLEFT", 28, -4)
    soundMenu:SetupMenu(function(_, root)
        for i in ipairs(SOUNDS) do
            root:CreateRadio(SoundLabel(i), function() return cfg.sound == i end, function() ChooseSound(i) end, i)
        end
    end)
    refreshers[#refreshers + 1] = function() if soundMenu.GenerateMenu then soundMenu:GenerateMenu() end end
else
    soundMenu = Button(panel, "<", 24, function() ChooseSound((cfg.sound - 2) % #SOUNDS + 1) end)
    soundMenu:SetPoint("TOPLEFT", cbSound, "BOTTOMLEFT", 28, -4)
    local soundName = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    soundName:SetPoint("LEFT", soundMenu, "RIGHT", 8, 0)
    soundName:SetWidth(150)
    local soundNext = Button(panel, ">", 24, function() ChooseSound(cfg.sound % #SOUNDS + 1) end)
    soundNext:SetPoint("LEFT", soundName, "RIGHT", 8, 0)
    refreshers[#refreshers + 1] = function() soundName:SetText(SoundLabel(cfg.sound)) end
end
local sVol = Slider(soundMenu, 0, -24, 0, 100, 5, function(v) return (T("Volume : %d %%", "Volume: %d%%")):format(v) end, "volume")
local test = Button(panel, T("Tester l'alerte", "Test the alert"), 130, function()
    Flash(true)
    C_Timer.After(5, function() Flash(false) end)
    P.PlayAlert(true)
end)
test:SetPoint("TOPLEFT", sVol, "BOTTOMLEFT", -4, -22)

local hBuy = Header(test, -24, -22, T("Composants", "Reagents"))
local cbBuy = Check(hBuy, -4, -4, T("Acheter chez le marchand jusqu'à :", "Buy at the vendor up to:"), "autoBuy")
local prevBox = cbBuy
for i, r in ipairs(REAGENTS) do
    local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    box:SetSize(40, 18)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
    box:SetPoint("TOPLEFT", cbBuy, "BOTTOMLEFT", 14 + col * 170, -6 - rowN * 22)
    local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    label:SetWidth(120)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    local function Save(self)
        local v = tonumber(self:GetText()) or 0
        db.buy[r.id] = v > 0 and v or nil
        self:ClearFocus()
    end
    box:SetScript("OnEnterPressed", Save)
    box:SetScript("OnEditFocusLost", Save)
    refreshers[#refreshers + 1] = function()
        box:SetText(tostring(db.buy[r.id] or 0))
        label:SetText(ItemName(r.id) or T(r.fr, r.en))
    end
    prevBox = box
end

local openWin = Button(panel, T("Ouvrir la fenêtre Poisons", "Open the Poisons window"), 220, function() P.ToggleWindow() end)
openWin:SetPoint("TOPRIGHT", -16, -16)
local known = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
known:SetPoint("BOTTOMRIGHT", -16, 16)
known:SetWidth(220)
known:SetJustifyH("RIGHT")
refreshers[#refreshers + 1] = function()
    known:SetText(Known() and "" or T("Les poisons s'apprennent au niveau 20 : le module s'affichera alors.",
        "Poisons are learned at level 20: the module will show up then."))
end
panel:SetScript("OnShow", function() P.ScanBags(); Refresh() end)

---------------------------------------------------------------------------
-- 9. Mode Édition, commande, événements
---------------------------------------------------------------------------

local function RegisterEditMode()
    if not LEM or P.inEditMode then return end
    P.inEditMode = true
    local d = DEFAULTS.point
    LEM:AddFrame(bar, function(_, _, point, x, y)
        cfg.point = { point, point, x, y }
    end, { point = d[1], x = d[3], y = d[4] }, bar.editModeName)
    -- Les icônes cachées réapparaissent pendant le Mode Édition.
    LEM:RegisterCallback("enter", function() C_Timer.After(0, P.Paint) end)
    LEM:RegisterCallback("exit", function() C_Timer.After(0, P.Paint) end)
    local sel = LEM.frameSelections and LEM.frameSelections[bar]
    if sel then sel:SetFrameLevel(bar:GetFrameLevel() + 20) end
    LEM:AddFrameSettings(bar, {
        { kind = LEM.SettingType.Checkbox, name = T("En colonne", "In a column"), default = false,
          get = function() return cfg.vertical end,
          set = function(_, v) cfg.vertical = v and true or false; P.Layout(); Refresh() end },
        { kind = LEM.SettingType.Checkbox, name = T("Cacher si poison en place", "Hide while poison is fine"), default = false,
          get = function() return cfg.hideOk end,
          set = function(_, v) cfg.hideOk = v and true or false; P.Update(); Refresh() end },
        { kind = LEM.SettingType.Checkbox, name = T("Inverser l'ordre", "Swap the order"), default = false,
          get = function() return cfg.swap end,
          set = function(_, v) cfg.swap = v and true or false; P.Layout(); Refresh() end },
        { kind = LEM.SettingType.Slider, name = T("Poison manquant", "Poison missing"), default = DEFAULTS.sizeLow,
          minValue = 20, maxValue = 80, valueStep = 2,
          get = function() return cfg.sizeLow end,
          set = function(_, v) cfg.sizeLow = v; P.Update(); Refresh() end },
        { kind = LEM.SettingType.Slider, name = T("Poison appliqué", "Poison applied"), default = DEFAULTS.sizeOk,
          minValue = 16, maxValue = 64, valueStep = 2,
          get = function() return cfg.sizeOk end,
          set = function(_, v) cfg.sizeOk = v; P.Update(); Refresh() end },
        { kind = LEM.SettingType.Slider, name = T("Échelle", "Scale"), default = 100,
          minValue = 50, maxValue = 200, valueStep = 5,
          get = function() return cfg.scale end,
          set = function(_, v) cfg.scale = v; P.Layout(); Refresh() end },
    })
end

function P.Debug()
    P.ScanBags()
    Print(T("Objets « poison » dans les sacs :", "\"Poison\" items in your bags:"))
    for id, c in pairs(stock) do
        local name = ItemName(id) or ""
        if name:lower():find("poison") then
            Print(("  %s (#%d) ×%d %s"):format(name, id, c, byItem[id] and "|cff55ff55ok|r" or T("|cffff5555inconnu|r", "|cffff5555unknown|r")))
        end
    end
    P.ReadWeapons()
    for _, slot in ipairs(SLOTS) do
        local w = weapon[slot]
        Print(("  %d : %s, %s, %d charges, %s"):format(slot, tostring(w.has), Duration(P.Left(w)), w.charges,
            w.item and ItemName(w.item) or "-"))
    end
end

local ev = CreateFrame("Frame")
local didLoad = false
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UNIT_INVENTORY_CHANGED", "BAG_UPDATE_DELAYED",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "READY_CHECK", "MERCHANT_SHOW",
    "PLAYER_EQUIPMENT_CHANGED", "SPELLS_CHANGED", "PLAYER_LEVEL_UP" }) do
    ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" then
        if didLoad then return end
        didLoad = true
        RogueTipsDB = RogueTipsDB or {}
        local saved = RogueTipsDB.poisons or {}
        RogueTipsDB.poisons = saved
        saved.cfg = saved.cfg or {}
        for k, v in pairs(DEFAULTS) do if saved.cfg[k] == nil then saved.cfg[k] = v end end
        for _, k in ipairs({ "sets", "active", "enchants", "buy" }) do saved[k] = saved[k] or {} end
        cfg, db = saved.cfg, saved
        for _, f in ipairs(FAMILIES) do
            for _, id in ipairs(f.ranks) do
                if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            end
        end
        for _, r in ipairs(REAGENTS) do
            if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(r.id) end
        end
        ns.Options.AddPage(panel, "Poisons", ICON, 5)
        RegisterEditMode()
        P.Layout()
        return
    end
    if event == "UNIT_INVENTORY_CHANGED" and arg ~= "player" then return end
    if event == "MERCHANT_SHOW" then P.AutoBuy() return end
    if event == "PLAYER_REGEN_DISABLED" then
        if win and win:IsShown() then win:Hide() end  -- (encore permis à cet instant)
        if dragIcon then StopDrag() end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" and P.dirty then P.Layout() end
    if event == "SPELLS_CHANGED" or event == "PLAYER_LEVEL_UP" then P.Layout() end
    P.ScanBags()
    P.Update()
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(4, function() P.Update(); P.CheckAlert(true) end)
    elseif event == "READY_CHECK" then
        P.CheckAlert(true)
    else
        P.CheckAlert(false)
    end
end)

-- Temps restant : les icônes et les seuils suivent, sans attendre un événement.
C_Timer.NewTicker(5, function()
    if not Known() then return end
    P.Update()
    P.CheckAlert(false)
end)

ns.onLoad[#ns.onLoad + 1] = function() ev:GetScript("OnEvent")(ev, "ADDON_LOADED", ADDON) end
end
