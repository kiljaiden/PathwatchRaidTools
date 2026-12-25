--[[ Pathwatch Raid Tools - Modules/Estado.lua
     Estado de la banda (idea de «Raid Status» de Nova Raid Companion, código propio): una tabla con cada jugador
     y lo que lleva: frasco o elixires, comida, pergamino, los bufos de banda, durabilidad, resistencias, aceite o
     piedra en el arma, talentos, nivel de objeto, encantamientos y gemas que faltan, gema meta activa, munición y
     versión de Pathwatch. Lo que no se puede ver desde fuera lo mandan los que llevan Pathwatch; al resto se les
     inspecciona en cola. Se abre sola en el pase de lista y se oculta al terminar; bufos a punto de acabar en
     naranja; grupos de colores; informe de lo que falta a la banda. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data
local U = P.Util

local E = P:Module({
  key = "estado", name = "Estado de la banda", group = "banda", order = 15,
  icon = "Interface\\Icons\\INV_Potion_131",
  desc = "Frascos, comida, bufos, durabilidad, resistencias, encantamientos, gemas, talentos y nivel de objeto de toda la banda.",
  defaults = { onReady = true, hideAfterReady = true, hideCombat = true, lowMin = 5, scale = 1, sort = "group", colorGroups = true,
               duraWarn = 30, cols = {}, point = { "CENTER", "CENTER", 0, 80 } },
})
local function mdb() return P.db.estado end

-------------------------------------------------------------------------------
-- Columnas
-------------------------------------------------------------------------------
local function setOf(ids) local s = {}; for _, id in ipairs(ids) do s[id] = true end; return s end
local FLASK, BATTLE, GUARD, FOOD, SCROLL = setOf(D.FLASKS), setOf(D.ELIXIR_BATTLE), setOf(D.ELIXIR_GUARD), setOf(D.FOOD), setOf(D.SCROLLS)
local BUFFSET = {}
for _, b in ipairs(D.RAID_BUFFS) do BUFFSET[b[1]] = setOf(b[3]) end
local FOODNAME = {}
P:OnLoad(function() for _, id in ipairs(D.FOOD) do local n = GetSpellInfo(id); if n then FOODNAME[n] = true end end end)

local COLS = {
  { "flask", "Frasco o elixires", 53755 }, { "food", "Comida", 57399, icon = "Interface\\Icons\\INV_Misc_Fish_52" }, { "scroll", "Pergamino", 58449, off = true },
}
for _, b in ipairs(D.RAID_BUFFS) do COLS[#COLS + 1] = { b[1], b[2], b[3][2] or b[3][1], off = (b[1] == "sanc" or b[1] == "might") } end
for _, x in ipairs({
  { "dura", "Durabilidad", nil, icon = "Interface\\Icons\\Trade_BlackSmithing" },
  { "res2", "Res. Fuego", nil, icon = "Interface\\Icons\\Spell_Fire_FireArmor", off = true }, { "res3", "Res. Naturaleza", nil, icon = "Interface\\Icons\\Spell_Nature_ResistNature", off = true },
  { "res4", "Res. Escarcha", nil, icon = "Interface\\Icons\\Spell_Frost_FrostWard", off = true }, { "res5", "Res. Sombras", nil, icon = "Interface\\Icons\\Spell_Shadow_AntiShadow", off = true },
  { "res6", "Res. Arcano", nil, icon = "Interface\\Icons\\Spell_Nature_StarFall", off = true },
  { "weapon", "Aceite o piedra", nil, icon = "Interface\\Icons\\INV_Potion_101", off = true },
  { "talents", "Talentos", nil, icon = "Interface\\Icons\\Ability_Marksmanship", wide = 54 }, { "ilvl", "Nivel de objeto", nil, icon = "Interface\\Icons\\INV_Chest_Plate06", wide = 34 },
  { "ench", "Encantamientos", nil, icon = "Interface\\Icons\\Trade_Engraving" }, { "gems", "Gemas", nil, icon = "Interface\\Icons\\INV_Misc_Gem_Diamond_07" },
  { "meta", "Gema meta activa", nil, icon = "Interface\\Icons\\INV_Misc_Gem_Diamond_06" }, { "ammo", "Munición (cazadores)", nil, icon = "Interface\\Icons\\INV_Ammo_Arrow_02", off = true },
  { "version", "Versión de Pathwatch", nil, icon = P.MEDIA .. "Logo", wide = 38 },
}) do COLS[#COLS + 1] = x end
E.COLS = COLS
local function ColOn(c) local v = mdb().cols[c[1]]; if v ~= nil then return v end; return not c.off end
local function ColIcon(c) if c.icon then return c.icon end; local _, _, ic = GetSpellInfo(c[3] or 0); return ic or "Interface\\Icons\\INV_Misc_QuestionMark" end

-------------------------------------------------------------------------------
-- Lectura de un jugador
-------------------------------------------------------------------------------
local OK, NO, UNK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t", "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t", "|cff5c6670?|r"
local function Left(exp)
  if not exp or exp == 0 then return nil end
  return exp - GetTime()
end
local function Timed(left, tip)
  if not left then return OK end
  local low = (mdb().lowMin or 5) * 60
  if left < low then return ("|cffffbd42%d|r"):format(math.max(1, math.floor(left / 60))) end
  return OK
end

function E:Read(unit, name, class)
  local r = { cells = {}, tips = {}, missing = {} }
  local buffs = {}
  for i = 1, 40 do
    local n, _, icon, _, _, dur, exp, caster, _, _, id = UnitBuff(unit, i)
    if not n then break end
    buffs[#buffs + 1] = { n = n, icon = icon, exp = exp, id = id, caster = caster }
  end
  local function find(set) for _, b in ipairs(buffs) do if b.id and set[b.id] then return b end end end
  -- frasco o elixires
  local fl = find(FLASK)
  if fl then r.cells.flask = Timed(Left(fl.exp)); r.tips.flask = fl.n
  else
    local b, g = find(BATTLE), find(GUARD)
    if b and g then r.cells.flask = Timed(math.min(Left(b.exp) or 9e9, Left(g.exp) or 9e9)); r.tips.flask = b.n .. " + " .. g.n
    elseif b or g then r.cells.flask = "|cffffbd421/2|r"; r.tips.flask = (b or g).n; r.missing.flask = true
    else r.cells.flask = NO; r.missing.flask = true end
  end
  -- comida
  local food
  for _, b in ipairs(buffs) do if (b.id and FOOD[b.id]) or FOODNAME[b.n] or b.icon == D.FOOD_ICON then food = b end end
  if food then r.cells.food = Timed(Left(food.exp)); r.tips.food = food.n else r.cells.food = NO; r.missing.food = true end
  local sc = find(SCROLL)
  if sc then r.cells.scroll = Timed(Left(sc.exp)); r.tips.scroll = sc.n else r.cells.scroll = NO end
  for _, rb in ipairs(D.RAID_BUFFS) do
    local b = find(BUFFSET[rb[1]])
    if b then r.cells[rb[1]] = Timed(Left(b.exp)); r.tips[rb[1]] = b.n .. (b.caster and UnitName(b.caster) and (" (" .. UnitName(b.caster) .. ")") or "")
    else r.cells[rb[1]] = NO; r.missing[rb[1]] = true end
  end
  -- lo que mandan o se inspecciona
  local i = P.Info[name]
  if name == P.player then i = P:MyInfo() end
  if i and i.dura then
    local col = i.dura < (mdb().duraWarn or 30) and "|cffff6666" or (i.dura < 60 and "|cffffbd42" or "|cff5cdb75")
    r.cells.dura = col .. i.dura .. "|r"; r.tips.dura = ("Peor pieza %d%% · media %d%%"):format(i.dura, i.duraAvg or i.dura)
  else r.cells.dura = UNK; r.tips.dura = "Solo lo sabemos si lleva Pathwatch." end
  for _, x in ipairs(D.RESIST) do
    local v = i and i.resist and i.resist[x[1]]
    r.cells["res" .. x[1]] = v and tostring(v) or UNK
  end
  if i and i.weapon then
    local want = class == "ROGUE" and 3 or 1
    r.cells.weapon = i.weapon >= want and OK or (i.weapon > 0 and "|cffffbd421/2|r" or NO)
    if i.weapon == 0 then r.missing.weapon = true end
  else r.cells.weapon = UNK end
  if i and i.talents then
    r.cells.talents = table.concat(i.talents, "/")
    local trees = {}
    r.tips.talents = (D.ROLE_NAMES[P:Role(name, unit)] or "") .. (i.src == "inspect" and " · inspeccionado" or " · lo manda él")
  else r.cells.talents = UNK; r.tips.talents = "Sin inspeccionar todavía." end
  r.cells.ilvl = i and i.ilvl and tostring(i.ilvl) or UNK
  if i and i.noEnchant then
    local n = #i.noEnchant
    r.cells.ench = n == 0 and OK or ("|cffff6666" .. n .. "|r")
    if n > 0 then local t = {}; for _, s in ipairs(i.noEnchant) do t[#t + 1] = D.SLOT_NAMES[s] or s end; r.tips.ench = "Sin encantar: " .. table.concat(t, ", "); r.missing.ench = true end
  else r.cells.ench = UNK end
  if i and i.noGems then
    r.cells.gems = i.noGems == 0 and OK or ("|cffff6666" .. i.noGems .. "|r"); if i.noGems > 0 then r.tips.gems = i.noGems .. " ranuras vacías"; r.missing.gems = true end
  else r.cells.gems = UNK end
  if i and i.src == "addon" and i.meta ~= nil then r.cells.meta = i.meta and OK or NO; if not i.meta then r.tips.meta = "La gema meta no está activa"; r.missing.meta = true end
  else r.cells.meta = UNK end
  if class == "HUNTER" then
    if i and i.ammo then r.cells.ammo = i.ammo < 200 and ("|cffff6666" .. i.ammo .. "|r") or tostring(i.ammo) else r.cells.ammo = UNK end
  else r.cells.ammo = "" end
  local v = (name == P.player and P.version) or (i and i.src == "addon" and i.version)
  r.cells.version = v and ("|cff40dcc8" .. v .. "|r") or "|cff5c6670-|r"
  return r
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local win
local NAME_W, CELL_W, ROW_H = 120, 26, 18
local GROUP_COL = { { 0.25, 0.86, 0.78 }, { 1, 0.74, 0.26 }, { 0.58, 0.48, 1 }, { 0.36, 0.86, 0.46 }, { 1, 0.4, 0.4 }, { 0.3, 0.6, 1 }, { 1, 0.5, 0.9 }, { 0.8, 0.8, 0.8 } }

local function Cols() local t = {}; for _, c in ipairs(COLS) do if ColOn(c) then t[#t + 1] = c end end; return t end

local function Build()
  win = CreateFrame("Frame", "PathwatchRT_Estado", UIParent)
  win:SetFrameStrata("HIGH"); win:SetClampedToScreen(true); win:SetMovable(true); win:EnableMouse(true); win:Hide()
  win.bg = UI.Tex(win, "BACKGROUND", C.bg, 0.95); win.bg:SetAllPoints(); win.edge = UI.Border(win, C.lineHi); UI.Shadow(win, 10)
  tinsert(UISpecialFrames, "PathwatchRT_Estado")
  local h = CreateFrame("Frame", nil, win); h:SetPoint("TOPLEFT", 1, -1); h:SetPoint("TOPRIGHT", -1, -1); h:SetHeight(30)
  h.bg = UI.Tex(h, "BACKGROUND", C.card, 1); h.bg:SetAllPoints()
  h:EnableMouse(true); h:RegisterForDrag("LeftButton")
  h:SetScript("OnDragStart", function() win:StartMoving() end)
  h:SetScript("OnDragStop", function() win:StopMovingOrSizing(); local p, _, rp, x, y = win:GetPoint(); mdb().point = { p, rp, x, y } end)
  h.icon = h:CreateTexture(nil, "ARTWORK"); h.icon:SetSize(20, 20); h.icon:SetPoint("LEFT", 8, 0); h.icon:SetTexture(P.MEDIA .. "Logo")
  h.title = UI.Text(h, 13, C.text); h.title:SetPoint("LEFT", h.icon, "RIGHT", 6, 0); h.title:SetText("Estado de la banda")
  h.sub = UI.Text(h, 10, C.dim); h.sub:SetPoint("LEFT", h.title, "RIGHT", 8, -1)
  local btns = UI.ButtonRow(h, {
    { "Informar", "ghost", function() E:Report() end, { "Informar", "Manda a la banda quién no tiene frasco, comida o bufos." } },
    { "Pedir datos", "ghost", function() P:AskInfo(); P:QueueInspect(true); P:Print("pidiendo datos e inspeccionando...") end,
      { "Pedir datos", "Los que llevan Pathwatch mandan sus datos; al resto se les inspecciona poco a poco." } },
    { "X", "ghost", function() win:Hide() end },
  }, 22)
  btns[3]:SetWidth(24)
  btns[1]:ClearAllPoints(); btns[1]:SetPoint("RIGHT", h, "RIGHT", -(btns[2]:GetWidth() + btns[3]:GetWidth() + 18), 0)
  win.head = h
  win.colHead = CreateFrame("Frame", nil, win); win.colHead:SetPoint("TOPLEFT", 6, -34); win.colHead:SetHeight(22)
  win.colIcons = {}
  local sf = UI.Scroll(win)
  local child = sf.child
  sf:SetPoint("TOPLEFT", 6, -58); sf:SetPoint("BOTTOMRIGHT", -12, 8)
  win.sf, win.child = sf, child
  win.rows = {}
  win:SetScript("OnShow", function() E:Refresh() end)
  local acc = 0
  win:SetScript("OnUpdate", function(_, el) acc = acc + el; if acc > 1 then acc = 0; E:Refresh() end end)
  E:Apply()
end

function E:Apply()
  if not win then return end
  local p = mdb().point
  win:ClearAllPoints(); win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  win:SetScale(mdb().scale or 1)
end

local function CellW(c) return c.wide or CELL_W end

function E:Refresh()
  if not win or not win:IsShown() then return end
  local cols = Cols()
  -- cabeceras con icono
  local x = NAME_W
  for k, c in ipairs(cols) do
    local b = win.colIcons[k]
    if not b then
      b = CreateFrame("Frame", nil, win.colHead); b:SetSize(20, 20)
      b.t = b:CreateTexture(nil, "ARTWORK"); b.t:SetAllPoints(); b.t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      b:EnableMouse(true)
      b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.c[2], 1, 1, 1); GameTooltip:Show() end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      win.colIcons[k] = b
    end
    b.c = c
    b.t:SetTexture(ColIcon(c))
    b:ClearAllPoints(); b:SetPoint("LEFT", win.colHead, "LEFT", x + (CellW(c) - 20) / 2, 0); b:Show()
    x = x + CellW(c)
  end
  for k = #cols + 1, #win.colIcons do win.colIcons[k]:Hide() end
  local width = x + 20
  win:SetWidth(width); win.colHead:SetWidth(width)
  -- filas
  local list = {}
  P:ForGroup(function(unit, name, class, sub, online) list[#list + 1] = { unit = unit, name = name, class = class, sub = sub or 1, online = online } end)
  local s = mdb().sort
  table.sort(list, function(a, b)
    if s == "class" and a.class ~= b.class then return (a.class or "") < (b.class or "") end
    if s == "group" and a.sub ~= b.sub then return a.sub < b.sub end
    return a.name < b.name
  end)
  local missing = 0
  for i, pl in ipairs(list) do
    local r = win.rows[i]
    if not r then
      r = CreateFrame("Frame", nil, win.child); r:SetHeight(ROW_H)
      r.bg = UI.Tex(r, "BACKGROUND", C.card, 0.6); r.bg:SetAllPoints()
      r.gbar = UI.Tex(r, "BORDER", C.accent, 1); r.gbar:SetWidth(3); r.gbar:SetPoint("TOPLEFT"); r.gbar:SetPoint("BOTTOMLEFT")
      r.name = UI.Text(r, 11, C.text); r.name:SetPoint("LEFT", 8, 0); r.name:SetWidth(NAME_W - 12)
      r.cells = {}
      win.rows[i] = r
    end
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + 1)); r:SetWidth(width - 14)
    local gc = GROUP_COL[pl.sub] or C.accent
    if mdb().colorGroups and s == "group" then r.bg:SetVertexColor(gc[1] * 0.12, gc[2] * 0.12, gc[3] * 0.12, 0.9); r.gbar:SetVertexColor(gc[1], gc[2], gc[3]); r.gbar:Show()
    else r.bg:SetVertexColor(C.card[1], C.card[2], C.card[3], i % 2 == 0 and 0.75 or 0.45); r.gbar:Hide() end
    r.name:SetText(P:ColorName(pl.name, pl.class) .. (pl.online and "" or " |cff666666(desc.)|r"))
    local data = E:Read(pl.unit, pl.name, pl.class)
    if data.missing.flask or data.missing.food then missing = missing + 1 end
    local cx = NAME_W
    for k, c in ipairs(cols) do
      local cell = r.cells[k]
      if not cell then
        cell = CreateFrame("Frame", nil, r); cell:SetHeight(ROW_H)
        cell.t = UI.Text(cell, 10, C.text); cell.t:SetAllPoints(); cell.t:SetJustifyH("CENTER")
        cell:EnableMouse(true)
        cell:SetScript("OnEnter", function(self)
          if not self.tip then return end
          GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.col, C.accent[1], C.accent[2], C.accent[3]); GameTooltip:AddLine(self.tip, 1, 1, 1, true); GameTooltip:Show()
        end)
        cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.cells[k] = cell
      end
      cell:ClearAllPoints(); cell:SetPoint("LEFT", r, "LEFT", cx, 0); cell:SetWidth(CellW(c))
      cell.t:SetText(data.cells[c[1]] or "")
      cell.col, cell.tip = c[2], data.tips[c[1]]
      cell:Show()
      cx = cx + CellW(c)
    end
    for k = #cols + 1, #r.cells do r.cells[k]:Hide() end
    r:Show()
  end
  for i = #list + 1, #win.rows do win.rows[i]:Hide() end
  local hgt = #list * (ROW_H + 1)
  win.sf:SetContentHeight(hgt)
  win:SetHeight(math.min(66 + hgt, 66 + 25 * (ROW_H + 1)))
  win.head.sub:SetText(("%d jugadores · %d sin frasco o comida"):format(#list, missing))
end

function E:Toggle() if not win then Build() end if win:IsShown() then win:Hide() else win:Show(); P:AskInfo(); P:QueueInspect() end end
function E:Open() if not win then Build() end win:Show() end

function E:Report()
  local noFlask, noFood, noBuffs = {}, {}, {}
  P:ForGroup(function(unit, name, class, _, online)
    if not online then return end
    local d = E:Read(unit, name, class)
    if d.missing.flask then noFlask[#noFlask + 1] = name end
    if d.missing.food then noFood[#noFood + 1] = name end
  end)
  local any = false
  if #noFlask > 0 then P:Say("Sin frasco: " .. table.concat(noFlask, ", "), "GROUP"); any = true end
  if #noFood > 0 then P:Say("Sin comida: " .. table.concat(noFood, ", "), "GROUP"); any = true end
  -- bufos de banda: quién falta de cada uno (solo si falta a pocos)
  for _, rb in ipairs(D.RAID_BUFFS) do
    if ColOn({ rb[1], off = (rb[1] == "sanc" or rb[1] == "might") }) then
      local miss = {}
      P:ForGroup(function(unit, name, class, _, online) if online and not UnitIsDeadOrGhost(unit) then local d = E:Read(unit, name, class); if d.missing[rb[1]] then miss[#miss + 1] = name end end end)
      if #miss > 0 and #miss <= 8 then P:Say("Sin " .. rb[2] .. ": " .. table.concat(miss, ", "), "GROUP"); any = true end
    end
  end
  if not any then P:Say("Estado de la banda: todo el mundo con frasco, comida y bufos.", "GROUP") end
end

-- pase de lista y combate
local readyEnd
P:On("READY_CHECK", function()
  if not P:Active("estado") or not mdb().onReady then return end
  E:Open(); P:QueueInspect()
  if readyEnd then readyEnd:Cancel() end
end)
P:On("READY_CHECK_FINISHED", function()
  if not P:Active("estado") or not mdb().hideAfterReady or not win then return end
  readyEnd = P:After(6, function() if win then win:Hide() end end)
end)
P:On("PLAYER_REGEN_DISABLED", function() if win and win:IsShown() and mdb().hideCombat then win.wasShown = true; win:Hide() end end)
P:On("PLAYER_REGEN_ENABLED", function() if win and win.wasShown then win.wasShown = nil end end)
P:Listen("INFO", function() if win and win:IsShown() then E:Refresh() end end)
P:Slash({ "estado", "status" }, "abre el estado de la banda", function() E:Toggle() end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
function E.build(page)
  local top = UI.Card(page, "Estado de la banda", "Interface\\Icons\\INV_Potion_131")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(250)
  local b = UI.ButtonRow(top, {
    { "Abrir la tabla", "primary", function() E:Toggle() end },
    { "Informar a la banda", "ghost", function() E:Report() end },
    { "Inspeccionar a todos", "ghost", function() P:AskInfo(); P:QueueInspect(true) end },
  }, 28)
  b[1]:SetPoint("TOPLEFT", 16, -46)
  page.toggles = {}
  local y = -86
  for k, o in ipairs({
    { "onReady", "Abrir en cada pase de lista" }, { "hideAfterReady", "Ocultar al terminar el pase de lista" },
    { "hideCombat", "Ocultar en combate" }, { "colorGroups", "Grupos de colores" },
  }) do
    local t = UI.Toggle(top, o[2], nil, function() return mdb()[o[1]] end, function(v) mdb()[o[1]] = v; E:Refresh() end)
    t:SetPoint("TOPLEFT", 16 + ((k - 1) % 2) * 300, y - math.floor((k - 1) / 2) * 30); t:SetWidth(280)
    page.toggles[#page.toggles + 1] = t
  end
  local l1 = UI.Label(top, "Bufo a punto de acabar (minutos)"); l1:SetPoint("TOPLEFT", 16, -156)
  local s1 = UI.Slider(top, 180, 1, 20, 1, mdb().lowMin, function(v) mdb().lowMin = v end); s1:SetPoint("TOPLEFT", 16, -174)
  local l2 = UI.Label(top, "Tamaño"); l2:SetPoint("TOPLEFT", 316, -156)
  local s2 = UI.Slider(top, 180, 0.6, 1.4, 0.05, mdb().scale, function(v) mdb().scale = v; E:Apply() end, function(v) return ("%d%%"):format(v * 100 + 0.5) end)
  s2:SetPoint("TOPLEFT", 316, -174)
  local l3 = UI.Label(top, "Orden"); l3:SetPoint("TOPLEFT", 16, -204)
  local ch = UI.Choice(top, 180, { { "group", "Por grupo" }, { "class", "Por clase" }, { "name", "Por nombre" } }, function() return mdb().sort end, function(v) mdb().sort = v; E:Refresh() end)
  ch:SetPoint("TOPLEFT", 16, -218)

  local cols = UI.Card(page, "Columnas", "Interface\\Icons\\INV_Misc_Note_01")
  cols:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12); cols:SetPoint("BOTTOMRIGHT")
  page.colT = {}
  for k, c in ipairs(COLS) do
    local t = UI.Toggle(cols, ("|T%s:14:14:0:0|t  %s"):format(ColIcon(c), c[2]), nil, function() return ColOn(c) end, function(v) mdb().cols[c[1]] = v; E:Refresh() end)
    t:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 200, -44 - math.floor((k - 1) / 3) * 28); t:SetWidth(186)
    page.colT[#page.colT + 1] = t
  end
end
function E.show(page) for _, t in ipairs(page.toggles) do t:Refresh() end; for _, t in ipairs(page.colT) do t:Refresh() end end
function E.status()
  local n = 0
  P:ForGroup(function(unit, name, class) local d = E:Read(unit, name, class); if d.missing.flask then n = n + 1 end end)
  return P:InGroup() and (n .. " sin frasco") or "sin grupo"
end
