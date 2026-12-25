--[[ Pathwatch Raid Tools - Modules/Temporizadores.lua
     Temporizadores de auras (ideas de ClassTimer, código propio): barras con lo que dura cada bufo, DoT,
     control o debilitamiento, en grupos separados para ti, tu objetivo, tu foco y tu mascota.
       · Listas por clase ya hechas (las de tu clase), más hechizos propios por nombre o id.
       · «Siempre visibles»: se ven aunque los lance otro (Heroísmo, Debilitar armadura, una Maldición...).
       · Pegajosos: al caer, la barra se queda en rojo («¡Renueva!») hasta que lo vuelves a poner.
       · Aviso con sonido cuando a uno de los elegidos le quedan pocos segundos.
       · Colores por tipo, crecer hacia arriba o abajo, orden por tiempo, icono, tamaño, ancho y opacidad. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

local T = P:Module({
  key = "timers", name = "Temporizadores de auras", group = "personaje", order = 20,
  icon = "Interface\\Icons\\Spell_Holy_BorrowedTime",
  desc = "Barras con la duración de tus bufos, DoT y controles en ti, tu objetivo, tu foco y tu mascota. Pegajosos y aviso al acabar.",
  defaults = {
    units = { player = true, target = true, focus = true, pet = false },
    points = { player = { "CENTER", "CENTER", -260, -120 }, target = { "CENTER", "CENTER", 260, -120 }, focus = { "CENTER", "CENTER", 260, 60 }, pet = { "CENTER", "CENTER", -260, 60 } },
    off = {}, custom = {}, always = {}, sticky = {}, alert = {}, alertAt = 3, alertSound = "Sound\\Interface\\AlarmClockWarning3.wav",
    width = 200, height = 18, grow = "UP", scale = 1, alpha = 1, icon = true, sort = true, locked = true, maxBars = 10,
    allShort = false, shortMax = 60,
  },
})
local function mdb() return P.db.timers end

-------------------------------------------------------------------------------
-- Listas por clase (id del hechizo; se compara por nombre para valer todos los rangos)
-------------------------------------------------------------------------------
local LIST = {
  WARRIOR = { buff = { 12292, 18499, 1719, 871, 12975, 2565, 46924, 52437, 46916, 23920, 12328, 60503, 29801 },
              debuff = { 47465, 47486, 7386, 47502, 1715, 12294, 47437, 46968, 12809, 64382, 25275 } },
  PALADIN = { buff = { 31884, 54428, 20216, 498, 642, 59578, 31842, 53489, 20053, 53563, 64205, 54149, 31821 },
              debuff = { 10308, 20066, 20184, 20185, 20186, 31803, 53742, 61840, 25771 } },
  HUNTER  = { buff = { 3045, 34692, 56453, 53220, 19574, 70728, 34501, 34477, 6150 },
              debuff = { 49001, 63672, 60053, 53338, 49050, 3043, 49012, 34490, 14309, 60210, 13810, 19306 } },
  ROGUE   = { buff = { 6774, 13750, 51690, 13877, 31224, 5277, 26669, 57934, 2983, 63848, 14177 },
              debuff = { 48672, 57993, 57970, 48674, 8647, 26866, 1833, 408, 2094, 51722, 6770, 1776 } },
  PRIEST  = { buff = { 10060, 33206, 47585, 59887, 47930, 15257, 63735, 47788, 48068, 48066, 6346, 33151 },
              debuff = { 48125, 48300, 48160, 48156, 15487, 64044, 10890, 48158, 47585 } },
  DEATHKNIGHT = { buff = { 49016, 48792, 55233, 49222, 51271, 48707, 50461, 49039, 51124, 59052, 45529 },
                  debuff = { 55095, 55078, 51735, 50536, 49206, 47476, 56222, 45524, 49005 } },
  SHAMAN  = { buff = { 32182, 2825, 16166, 30823, 53390, 51566, 61301, 53817, 16188, 49284, 57960 },
              debuff = { 49233, 49231, 17364, 3600, 51514, 64695 } },
  MAGE    = { buff = { 12472, 12042, 11129, 45438, 44544, 57761, 48108, 36032, 54648, 43039, 12043 },
              debuff = { 42833, 55360, 12654, 44614, 33395, 118, 31589, 122, 22959, 12579 } },
  WARLOCK = { buff = { 47241, 17941, 63167, 54277, 47197, 18093, 34936 },
              debuff = { 47813, 47864, 47811, 59164, 47843, 47865, 47836, 6215, 17928, 6789, 47867, 48181, 18708, 60948, 30108, 47860 } },
  DRUID   = { buff = { 48441, 48443, 53251, 48450, 29166, 22812, 61336, 50334, 5229, 52610, 16870, 48518, 48517, 69369, 33357 },
              debuff = { 48463, 48468, 48466, 49800, 48574, 33876, 48566, 770, 16857, 49803, 53308, 33786, 61384, 48568 } },
}
local GENERAL = { 32182, 2825, 10060, 29166, 6346, 1022, 1044, 6940, 47788, 33206, 64843, 64901, 70940 }   -- lo importante que te ponen otros

local names = {}   -- [nombre] = { kind = "buff"|"debuff", id }
local always = {}  -- [nombre] = true
local function Rebuild()
  wipe(names); wipe(always)
  local class = select(2, UnitClass("player"))
  local l = LIST[class] or {}
  for _, kind in ipairs({ "buff", "debuff" }) do
    for _, id in ipairs(l[kind] or {}) do local n = GetSpellInfo(id); if n and not mdb().off[n] then names[n] = { kind = kind, id = id } end end
  end
  for _, id in ipairs(GENERAL) do local n = GetSpellInfo(id); if n and not mdb().off[n] then always[n] = true; names[n] = names[n] or { kind = "buff", id = id } end end
  for n, kind in pairs(mdb().custom) do names[n] = { kind = kind } end
  for n in pairs(mdb().always) do always[n] = true; names[n] = names[n] or { kind = "debuff" } end
end
T.LIST = LIST

-------------------------------------------------------------------------------
-- Grupos de barras
-------------------------------------------------------------------------------
local UNITS = { { "player", "Tú" }, { "target", "Objetivo" }, { "focus", "Foco" }, { "pet", "Mascota" } }
local groups = {}
local KINDCOL = { buff = { 0.36, 0.86, 0.46 }, debuff = { 0.85, 0.3, 0.3 }, magic = { 0.2, 0.6, 1 }, sticky = { 1, 0.25, 0.25 } }
local lastAlert = {}

local function Group(unit)
  if groups[unit] then return groups[unit] end
  local g = CreateFrame("Frame", "PathwatchRT_Timers_" .. unit, UIParent)
  g:SetSize(200, 20); g:SetMovable(true); g:SetClampedToScreen(true)
  g.mover = CreateFrame("Frame", nil, g); g.mover:SetAllPoints(); g.mover:EnableMouse(true); g.mover:RegisterForDrag("LeftButton")
  g.mover.bg = UI.Tex(g.mover, "BACKGROUND", C.accent, 0.3); g.mover.bg:SetAllPoints()
  g.mover.t = UI.Text(g.mover, 10, C.text, "OUTLINE"); g.mover.t:SetPoint("CENTER")
  for _, u in ipairs(UNITS) do if u[1] == unit then g.mover.t:SetText("Temporizadores: " .. u[2]) end end
  g.mover:SetScript("OnDragStart", function() g:StartMoving() end)
  g.mover:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then mdb().locked = true; T:Apply(); P:Print("temporizadores fijados.") end end)
  g.mover:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine("Arrastra para mover", 1, 1, 1); GameTooltip:AddLine("Clic derecho: fijar (o /prt timers)", 0.6, 0.65, 0.7); GameTooltip:Show() end)
  g.mover:SetScript("OnLeave", function() GameTooltip:Hide() end)
  g.mover:SetScript("OnDragStop", function() g:StopMovingOrSizing(); local p, _, rp, x, y = g:GetPoint(); mdb().points[unit] = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) } end)
  g.bars, g.list, g.sticky, g.unit = {}, {}, {}, unit
  groups[unit] = g
  return g
end

local function Bar(g, i)
  local b = g.bars[i]
  if b then return b end
  b = CreateFrame("Frame", nil, g)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.sb = CreateFrame("StatusBar", nil, b); b.sb:SetStatusBarTexture(P.MEDIA .. "Bar")
  b.sb.bg = UI.Tex(b.sb, "BACKGROUND", C.bg, 0.7); b.sb.bg:SetAllPoints()
  b.name = UI.Text(b.sb, 10, C.text, "OUTLINE"); b.name:SetPoint("LEFT", 4, 0)
  b.time = UI.Text(b.sb, 10, C.text, "OUTLINE"); b.time:SetPoint("RIGHT", -4, 0); b.time:SetJustifyH("RIGHT")
  b.name:SetPoint("RIGHT", b.time, "LEFT", -4, 0)
  b.spark = b.sb:CreateTexture(nil, "OVERLAY"); b.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark"); b.spark:SetBlendMode("ADD"); b.spark:SetWidth(12)
  g.bars[i] = b
  return b
end

function T:Apply()
  local d = mdb()
  for _, u in ipairs(UNITS) do
    local g = Group(u[1])
    local p = d.points[u[1]]
    g:ClearAllPoints(); g:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    g:SetScale(d.scale); g:SetAlpha(d.alpha); g:SetWidth(d.width + (d.icon and d.height + 2 or 0)); g:SetHeight(d.height)
    UI.Shown(g.mover, not d.locked)
    if P:Active("timers") and d.units[u[1]] then g:Show() else g:Hide() end
  end
  self:ScanAll()
end

-- Lee las auras de una unidad
function T:Scan(unit)
  local g = groups[unit]
  if not g or not g:IsShown() then return end
  local d = mdb()
  local list = {}
  local seen = {}
  local exists = UnitExists(unit)
  local function take(filter, kindDefault)
    for i = 1, 40 do
      local n, _, icon, count, dtype, dur, exp, caster, _, _, id = UnitAura(unit, i, filter)
      if not n then break end
      local entry = names[n]
      local mine = caster == "player" or caster == "pet" or caster == "vehicle"
      local ok = entry and (mine or always[n])
      if not ok and d.allShort and mine and dur and dur > 0 and dur <= (d.shortMax or 60) then ok = true end
      if ok and dur and dur > 0 then
        seen[n] = true
        list[#list + 1] = { name = n, icon = icon, count = count, dur = dur, exp = exp, kind = (entry and entry.kind) or kindDefault, dtype = dtype, id = id }
      elseif ok and (not dur or dur == 0) and unit == "player" then
        seen[n] = true
      end
    end
  end
  if exists then
    if unit == "player" or unit == "pet" then take("HELPFUL", "buff"); take("HARMFUL", "debuff")
    else take("HARMFUL", "debuff"); take("HELPFUL", "buff") end
  end
  -- pegajosos: lo que estaba y ha caído (en la misma unidad)
  local guid = exists and UnitGUID(unit)
  if g.guid ~= guid then wipe(g.sticky); g.guid = guid end
  for n, info in pairs(g.sticky) do if seen[n] then g.sticky[n] = nil end end
  for _, x in ipairs(g.list) do
    if d.sticky[x.name] and not seen[x.name] and exists and not x.isSticky then g.sticky[x.name] = { name = x.name, icon = x.icon, kind = "sticky", isSticky = true, dur = 1, exp = 0 } end
  end
  for _, s in pairs(g.sticky) do list[#list + 1] = s end
  if d.sort then table.sort(list, function(a, b) if a.isSticky ~= b.isSticky then return b.isSticky and true or false end return (a.exp or 0) < (b.exp or 0) end) end
  while #list > (d.maxBars or 10) do table.remove(list) end
  g.list = list
  self:Draw(g)
end
function T:ScanAll() for _, u in ipairs(UNITS) do self:Scan(u[1]) end end

function T:Draw(g)
  local d = mdb()
  local h, w = d.height, d.width
  for i, x in ipairs(g.list) do
    local b = Bar(g, i)
    b.x = x
    b:SetSize(w + (d.icon and h + 2 or 0), h)
    b:ClearAllPoints()
    local off = (i - 1) * (h + 2)
    if d.grow == "UP" then b:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 0, off) else b:SetPoint("TOPLEFT", g, "TOPLEFT", 0, -off) end
    b.icon:SetSize(h, h); b.icon:ClearAllPoints(); b.icon:SetPoint("LEFT"); b.icon:SetTexture(x.icon); UI.Shown(b.icon, d.icon)
    b.sb:ClearAllPoints(); b.sb:SetPoint("TOPLEFT", d.icon and (h + 2) or 0, 0); b.sb:SetPoint("BOTTOMRIGHT")
    local col = (x.kind == "sticky" and KINDCOL.sticky) or (x.kind == "buff" and KINDCOL.buff) or (x.dtype == "Magic" and x.kind == "debuff" and g.unit == "player" and KINDCOL.magic) or KINDCOL.debuff
    b.sb:SetStatusBarColor(col[1], col[2], col[3])
    b.name:SetText(x.name .. ((x.count or 0) > 1 and (" (" .. x.count .. ")") or ""))
    b.spark:SetHeight(h * 2.2)
    b:Show()
  end
  for i = #g.list + 1, #g.bars do g.bars[i]:Hide() end
end

-- tiempos (cada décima)
local function Tick()
  local d = mdb()
  local now = GetTime()
  for _, g in pairs(groups) do
    if g:IsShown() then
      for i = 1, #g.list do
        local b, x = g.bars[i], g.list[i]
        if b and x then
          if x.isSticky then
            b.sb:SetMinMaxValues(0, 1); b.sb:SetValue(1); b.time:SetText("|cffff6666¡Renueva!|r"); b.spark:Hide()
          else
            local left = math.max(0, (x.exp or 0) - now)
            b.sb:SetMinMaxValues(0, x.dur); b.sb:SetValue(left)
            b.time:SetText(left >= 60 and UI.Clock(left) or (left < 10 and ("%.1f"):format(left) or ("%d"):format(left)))
            b.spark:ClearAllPoints(); b.spark:SetPoint("CENTER", b.sb, "LEFT", b.sb:GetWidth() * left / x.dur, 0); b.spark:Show()
            if d.alert[x.name] and left > 0 and left <= (d.alertAt or 3) then
              local key = g.unit .. x.name .. math.floor(x.exp or 0)
              if not lastAlert[key] then lastAlert[key] = true; D.PlaySound(d.alertSound) end
            end
          end
        end
      end
    end
  end
end

P:On("UNIT_AURA", function(unit) if P:Active("timers") and groups[unit] then T:Scan(unit) end end)
P:On("PLAYER_TARGET_CHANGED", function() if P:Active("timers") then T:Scan("target") end end)
P:On("PLAYER_FOCUS_CHANGED", function() if P:Active("timers") then T:Scan("focus") end end)
P:On("UNIT_PET", function(u) if u == "player" and P:Active("timers") then T:Scan("pet") end end)

function T.enable()
  Rebuild(); T:Apply()
  T.ticker = T.ticker or P:Every(0.05, function() if P:Active("timers") then Tick() end end)
  T.slow = T.slow or P:Every(1, function() if P:Active("timers") then T:ScanAll() end end)
end
function T.disable() for _, g in pairs(groups) do g:Hide() end end
P:OnLogin(function() Rebuild(); if P.db.timers then P.db.timers.locked = true end end)   -- mover es solo para el momento
P:Slash({ "timers", "temporizadores" }, "mueve los temporizadores de auras", function() mdb().locked = not mdb().locked; T:Apply() end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
function T.build(page)
  page.ctl = {}
  local top = UI.Card(page, "Barras", "Interface\\Icons\\Spell_Holy_BorrowedTime")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(210)
  local mv = UI.Button(top, "Mover", 80, 24, "primary", function() mdb().locked = not mdb().locked; T:Apply() end); mv:SetPoint("TOPRIGHT", -14, -10)
  for k, u in ipairs(UNITS) do
    local t = UI.Toggle(top, u[2], nil, function() return mdb().units[u[1]] end, function(v) mdb().units[u[1]] = v; T:Apply() end)
    t:SetPoint("TOPLEFT", 16 + (k - 1) * 150, -44); t:SetWidth(140); page.ctl[#page.ctl + 1] = t
  end
  for k, o in ipairs({ { "icon", "Icono" }, { "sort", "Ordenar por tiempo" }, { "allShort", "Todas mis auras cortas" } }) do
    local t = UI.Toggle(top, o[2], nil, function() return mdb()[o[1]] end, function(v) mdb()[o[1]] = v; T:Apply() end)
    t:SetPoint("TOPLEFT", 16 + (k - 1) * 200, -74); t:SetWidth(190); page.ctl[#page.ctl + 1] = t
  end
  local cg = UI.Choice(top, 120, { { "UP", "Crecen arriba" }, { "DOWN", "Crecen abajo" } }, function() return mdb().grow end, function(v) mdb().grow = v; T:Apply() end)
  cg:SetPoint("TOPLEFT", 620, -74); page.ctl[#page.ctl + 1] = cg
  local sl = { { "width", "Ancho", 100, 400, 10 }, { "height", "Alto", 10, 32, 1 }, { "maxBars", "Barras como mucho", 3, 20, 1 }, { "scale", "Tamaño", 0.6, 1.6, 0.05 }, { "alpha", "Opacidad", 0.3, 1, 0.05 }, { "alertAt", "Aviso a los (s)", 1, 10, 1 } }
  for k, s in ipairs(sl) do
    local l = UI.Label(top, s[2]); l:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 220, -108 - math.floor((k - 1) / 3) * 46)
    local x = UI.Slider(top, 180, s[3], s[4], s[5], mdb()[s[1]], function(v) mdb()[s[1]] = v; T:Apply() end)
    x:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 220, -124 - math.floor((k - 1) / 3) * 46)
  end

  local lc = UI.Card(page, "Hechizos", "Interface\\Icons\\INV_Misc_Book_11")
  lc:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12); lc:SetPoint("BOTTOMRIGHT")
  local help = UI.Text(lc, 10, C.dim); help:SetPoint("TOPLEFT", 16, -40); help:SetPoint("RIGHT", -16, 0)
  help:SetText("Interruptor: se ve o no · P: pegajoso (se queda en rojo al caer) · A: aviso con sonido al acabar · S: siempre visible aunque lo ponga otro.")
  local add = UI.Field(lc, "Añadir (nombre o id del hechizo)", 220, "Ej.: Escudo de hielo o 43039"); add:SetPoint("TOPLEFT", 16, -76)
  local function addSpell(kind)
    local t = add:GetText() or ""
    local n = tonumber(t) and GetSpellInfo(tonumber(t)) or t
    if n and n ~= "" then mdb().custom[n] = kind; mdb().off[n] = nil; add:SetText(""); Rebuild(); T.show(page) end
  end
  local ab = UI.ButtonRow(lc, { { "Bufo", "ghost", function() addSpell("buff") end }, { "Debilitamiento", "ghost", function() addSpell("debuff") end } }, 24)
  ab[1]:SetPoint("LEFT", add, "RIGHT", 8, 0)
  page.list = UI.List(lc, 28, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 8, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.t = UI.Text(r, 11, C.text); r.t:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.t:SetPoint("RIGHT", -230, 0)
    r.sw = UI.Switch(r, true, function(on) local n = r.data.name; mdb().off[n] = (not on) or nil; Rebuild(); T:ScanAll() end); r.sw:SetPoint("RIGHT", -170, 0)
    local function flag(label, key, x)
      local b = UI.Button(r, label, 26, 20, "ghost", function() local n = r.data.name; mdb()[key][n] = (not mdb()[key][n]) or nil; Rebuild(); T.show(page) end)
      b:SetPoint("RIGHT", x, 0); return b
    end
    r.p = flag("P", "sticky", -120); r.a = flag("A", "alert", -90); r.s = flag("S", "always", -60)
    r.del = UI.Button(r, "x", 24, 20, "flat", function() local n = r.data.name; mdb().custom[n] = nil; mdb().always[n] = nil; Rebuild(); T.show(page) end); r.del:SetPoint("RIGHT", -10, 0)
  end, function(r, e)
    r.icon:SetTexture(e.icon); r.t:SetText(e.name .. " |cff8c99a8" .. (e.kind == "buff" and "bufo" or "debilitamiento") .. (e.custom and " · propio" or "") .. "|r")
    r.sw:SetChecked(not mdb().off[e.name])
    r.p:SetActive(mdb().sticky[e.name]); r.a:SetActive(mdb().alert[e.name]); r.s:SetActive(always[e.name])
    UI.Shown(r.del, e.custom)
  end)
  page.list:SetPoint("TOPLEFT", 12, -110); page.list:SetPoint("BOTTOMRIGHT", -16, 12)
end
function T.show(page)
  for _, c in ipairs(page.ctl) do c:Refresh() end
  local rows, seen = {}, {}
  local class = select(2, UnitClass("player"))
  local l = LIST[class] or {}
  local function add(id, kind, custom, name)
    local n, _, icon = GetSpellInfo(id or 0)
    n = name or n
    if n and not seen[n] then seen[n] = true; rows[#rows + 1] = { name = n, icon = icon or (id and select(3, GetSpellInfo(id))) or "Interface\\Icons\\INV_Misc_QuestionMark", kind = kind, custom = custom } end
  end
  for _, id in ipairs(l.buff or {}) do add(id, "buff") end
  for _, id in ipairs(l.debuff or {}) do add(id, "debuff") end
  for _, id in ipairs(GENERAL) do add(id, "buff") end
  for n, kind in pairs(mdb().custom) do add(nil, kind, true, n) end
  for n in pairs(mdb().always) do add(nil, "debuff", true, n) end
  table.sort(rows, function(a, b) if a.kind ~= b.kind then return a.kind == "buff" end return a.name < b.name end)
  page.list:SetData(rows)
end
function T.status() local n = 0; for _ in pairs(names) do n = n + 1 end; return n .. " hechizos vigilados" end
