--[[ Pathwatch Raid Tools - Modules/Clase.lua
     Perfiles de clase (ideas de ClassTactics, código propio, hecho para 3.3.5):
       · Builds de talentos: guarda la tuya (con sus glifos), importa un enlace del calculador de Wowhead, ponla de
         golpe con la vista previa de talentos del juego y mira en el marco de talentos qué te falta (x/y).
       · Barras de acción: guarda todas tus barras (hechizos, objetos, macros, monturas, conjuntos de equipo) y
         vuelve a ponerlas cuando quieras.
       · Atajos: guarda y carga juegos de atajos de teclado.
       · Cambio automático: al cambiar de especialización se cargan las barras y los atajos enlazados a ella.
       · Macros: biblioteca propia, macros útiles de tu clase ya hechas (con los nombres de tu idioma) y compartir
         con texto.
       · Guías: enlaces a guías de tu clase para copiarlos.
     Todo se exporta e importa como texto «!PRT2!clase!...». ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local U = P.Util

local CL = P:Module({
  key = "clase", name = "Perfiles de clase", group = "personaje", order = 10,
  icon = "Interface\\Icons\\Ability_Marksmanship",
  desc = "Builds de talentos, barras de acción, atajos y macros guardados por especialización, con cambio automático.",
  defaults = { builds = {}, bars = {}, binds = {}, macros = {}, link = {}, auto = true, markers = true, markBuild = nil, emptyClear = false },
})
local function mdb() return P.db.clase end
local function Class() return select(2, UnitClass("player")) end
local function Group() return GetActiveTalentGroup and GetActiveTalentGroup() or 1 end

-------------------------------------------------------------------------------
-- Talentos
-------------------------------------------------------------------------------
-- talentos de un árbol en el orden de los calculadores (fila y columna)
local function TreeOrder(tab)
  local list = {}
  for i = 1, GetNumTalents(tab) do
    local name, icon, tier, column, rank, max = GetTalentInfo(tab, i, false, false, Group())
    if name then list[#list + 1] = { index = i, name = name, tier = tier, column = column, rank = rank, max = max, icon = icon } end
  end
  table.sort(list, function(a, b) if a.tier ~= b.tier then return a.tier < b.tier end return a.column < b.column end)
  return list
end
function CL:Current()
  local trees = {}
  for tab = 1, GetNumTalentTabs() do
    local s = {}
    for _, t in ipairs(TreeOrder(tab)) do s[#s + 1] = tostring(t.rank) end
    trees[tab] = (table.concat(s):gsub("0+$", ""))
  end
  return table.concat(trees, "-")
end
local function Points(code)
  local p = {}
  local tab = 1
  for part in (code .. "-"):gmatch("([^%-]*)%-") do
    local n = 0
    for d in part:gmatch("%d") do n = n + tonumber(d) end
    p[tab] = n; tab = tab + 1
  end
  return p
end
CL.Points = Points
local function Glyphs()
  local g = {}
  for i = 1, (GetNumGlyphSockets and GetNumGlyphSockets() or 6) do
    local enabled, kind, spell = GetGlyphSocketInfo(i, Group())
    if enabled and spell then g[#g + 1] = spell end
  end
  return g
end
function CL:SaveBuild(name)
  local b = { name = name, class = Class(), code = self:Current(), glyphs = Glyphs(), t = time() }
  for i, x in ipairs(mdb().builds) do if x.name == name and x.class == b.class then mdb().builds[i] = b; return b end end
  table.insert(mdb().builds, b)
  return b
end
--- Convierte un enlace del calculador de Wowhead (o el código suelto) en «árbol-árbol-árbol»
function CL:ParseCode(text)
  text = (text or ""):gsub("%s", "")
  local code = text:match("talent%-calc/%a+/([%d%-]+)") or text:match("#[%a]*([%d%-]+)$") or text:match("^([%d%-]+)$")
  return code
end
--- Lo que falta para la build: { [tab] = { [index] = puntos } }, y si se puede (puntos libres)
function CL:Diff(code)
  local need, total = {}, 0
  local tab = 1
  for part in (code .. "-"):gmatch("([^%-]*)%-") do
    if tab > GetNumTalentTabs() then break end
    local order = TreeOrder(tab)
    need[tab] = {}
    for i = 1, #order do
      local want = tonumber(part:sub(i, i)) or 0
      local t = order[i]
      if want < t.rank then return nil, ("tienes más puntos que la build en %s: hay que reiniciar los talentos."):format(t.name) end
      if want > t.rank then need[tab][#need[tab] + 1] = { index = t.index, points = math.min(want, t.max) - t.rank, name = t.name, tier = t.tier } ; total = total + (want - t.rank) end
    end
    tab = tab + 1
  end
  return need, total
end
function CL:Apply(code)
  if InCombatLockdown() then P:Print("no se pueden cambiar talentos en combate.") return end
  local need, total = self:Diff(code)
  if not need then P:Print(total) return end
  if total == 0 then P:Print("ya tienes esa build.") return end
  local free = UnitCharacterPoints and UnitCharacterPoints("player") or 0
  if free <= 0 then P:Print("no te quedan puntos de talento libres.") return end
  if AddPreviewTalentPoints and LearnPreviewTalents then
    if ResetGroupPreviewTalentPoints then ResetGroupPreviewTalentPoints(false, Group()) end
    local used = 0
    -- por filas, en todos los árboles, para cumplir los requisitos
    for tier = 1, 11 do
      for tab, list in pairs(need) do
        for _, x in ipairs(list) do
          if x.tier == tier and used < free then
            local pts = math.min(x.points, free - used)
            AddPreviewTalentPoints(tab, x.index, pts, false, Group())
            used = used + pts
          end
        end
      end
    end
    StaticPopupDialogs.PATHWATCH_TALENTS = StaticPopupDialogs.PATHWATCH_TALENTS or {
      text = "%s", button1 = "Aprender", button2 = "Cancelar", timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
      OnAccept = function() LearnPreviewTalents(false) end,
      OnCancel = function() if ResetGroupPreviewTalentPoints then ResetGroupPreviewTalentPoints(false, Group()) end end,
    }
    StaticPopup_Show("PATHWATCH_TALENTS", ("Pathwatch: se van a poner %d puntos de talento (te quedan %d).\n¿Aprenderlos?"):format(used, free))
  else
    -- sin vista previa: punto a punto
    local queue = {}
    for tier = 1, 11 do for tab, list in pairs(need) do for _, x in ipairs(list) do if x.tier == tier then for _ = 1, x.points do queue[#queue + 1] = { tab, x.index } end end end end end
    local i = 0
    local tk; tk = P:Every(0.4, function()
      i = i + 1
      local q = queue[i]
      if not q or (UnitCharacterPoints("player") or 0) <= 0 then tk:Cancel() return end
      LearnTalent(q[1], q[2])
    end)
  end
end

-- Marcas en el marco de talentos: x/y de la build elegida
local function MarkTalents(frame)
  if not (P:Active("clase") and mdb().markers and mdb().markBuild) then return end
  frame = frame or PlayerTalentFrame
  if not frame or not frame.GetName then return end
  local b
  for _, x in ipairs(mdb().builds) do if x.name == mdb().markBuild and x.class == Class() then b = x end end
  local tab = PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(frame)
  if not tab or tab > GetNumTalentTabs() then tab = nil end
  local want = {}
  if b and tab then
    local part = ({ strsplit("-", b.code) })[tab] or ""
    for i, t in ipairs(TreeOrder(tab)) do want[t.index] = tonumber(part:sub(i, i)) or 0 end
  end
  for i = 1, (MAX_NUM_TALENTS or 40) do
    local btn = _G[frame:GetName() .. "Talent" .. i]
    if not btn then break end
    if not btn.pwMark then btn.pwMark = UI.Text(btn, 10, C.accent, "OUTLINE", "OVERLAY"); btn.pwMark:SetPoint("TOPRIGHT", 6, 6) end
    local w = tab and want[btn:GetID()]
    if w and w > 0 then
      local rank = select(5, GetTalentInfo(tab, btn:GetID(), false, false, Group())) or 0
      btn.pwMark:SetText(rank >= w and ("|cff5cdb75" .. w .. "|r") or w); btn.pwMark:Show()
    else btn.pwMark:Hide() end
  end
end
P:On("ADDON_LOADED", function(name)
  if name ~= "Blizzard_TalentUI" then return end
  if TalentFrame_Update then hooksecurefunc("TalentFrame_Update", function(f) pcall(MarkTalents, f) end) end
end)

-------------------------------------------------------------------------------
-- Barras de acción
-------------------------------------------------------------------------------
local function SpellBook()
  local map, i = {}, 1
  while true do
    local n = GetSpellName(i, BOOKTYPE_SPELL)
    if not n then break end
    map[n] = i; i = i + 1   -- se queda el último: el rango más alto
  end
  return map
end
function CL:SaveBars(name)
  local set = { name = name, class = Class(), slots = {}, t = time() }
  for slot = 1, 120 do
    local kind, id, sub, extra = GetActionInfo(slot)
    if kind == "spell" then set.slots[slot] = { "spell", GetSpellName(id, sub or BOOKTYPE_SPELL) or (extra and GetSpellInfo(extra)), extra }
    elseif kind == "item" then set.slots[slot] = { "item", id }
    elseif kind == "macro" then set.slots[slot] = { "macro", GetMacroInfo(id) }
    elseif kind == "companion" then local _, _, sp = GetCompanionInfo(sub, id); set.slots[slot] = { "companion", sub, sp }
    elseif kind == "equipmentset" then set.slots[slot] = { "equipmentset", id } end
  end
  for i, x in ipairs(mdb().bars) do if x.name == name and x.class == set.class then mdb().bars[i] = set; return set end end
  table.insert(mdb().bars, set)
  return set
end
function CL:LoadBars(name)
  if InCombatLockdown() then P:Print("las barras se cargan fuera de combate.") return end
  local set
  for _, x in ipairs(mdb().bars) do if x.name == name and x.class == Class() then set = x end end
  if not set then return end
  local book, missing = SpellBook(), {}
  ClearCursor()
  for slot = 1, 120 do
    local s = set.slots[slot]
    local placed = false
    if s then
      if s[1] == "spell" and s[2] and book[s[2]] then PickupSpell(book[s[2]], BOOKTYPE_SPELL); placed = true
      elseif s[1] == "item" then PickupItem(s[2]); placed = true
      elseif s[1] == "macro" and s[2] then local idx = GetMacroIndexByName(s[2]); if idx and idx > 0 then PickupMacro(idx); placed = true end
      elseif s[1] == "companion" then
        for i = 1, GetNumCompanions(s[2]) do local _, _, sp = GetCompanionInfo(s[2], i); if sp == s[3] then PickupCompanion(s[2], i); placed = true; break end end
      elseif s[1] == "equipmentset" and PickupEquipmentSetByName then PickupEquipmentSetByName(s[2]); placed = true end
      if placed and GetCursorInfo() then PlaceAction(slot) end
      if not placed then missing[#missing + 1] = tostring(s[2] or s[1]) end
      ClearCursor()
    elseif mdb().emptyClear and GetActionInfo(slot) then
      PickupAction(slot); ClearCursor()
    end
  end
  P:Print(("barras «%s» puestas%s."):format(name, #missing > 0 and (" (faltan: " .. table.concat(missing, ", ") .. ")") or ""))
end

-------------------------------------------------------------------------------
-- Atajos
-------------------------------------------------------------------------------
function CL:SaveBinds(name)
  local set = { name = name, list = {}, t = time() }
  for i = 1, GetNumBindings() do
    local cmd, k1, k2 = GetBinding(i)
    if k1 then set.list[#set.list + 1] = { cmd, k1, k2 } end
  end
  for i, x in ipairs(mdb().binds) do if x.name == name then mdb().binds[i] = set; return set end end
  table.insert(mdb().binds, set)
  return set
end
function CL:LoadBinds(name)
  if InCombatLockdown() then P:Print("los atajos se cargan fuera de combate.") return end
  local set
  for _, x in ipairs(mdb().binds) do if x.name == name then set = x end end
  if not set then return end
  local want = {}
  for _, b in ipairs(set.list) do want[b[2]] = b[1]; if b[3] then want[b[3]] = b[1] end end
  for i = 1, GetNumBindings() do
    local cmd, k1, k2 = GetBinding(i)
    for _, k in ipairs({ k1, k2 }) do if k and want[k] ~= cmd then SetBinding(k) end end
  end
  for key, cmd in pairs(want) do SetBinding(key, cmd) end
  SaveBindings(GetCurrentBindingSet())
  P:Print(("atajos «%s» puestos."):format(name))
end

-- cambio automático al cambiar de especialización
P:On("ACTIVE_TALENT_GROUP_CHANGED", function()
  if not P:Active("clase") or not mdb().auto then return end
  local l = mdb().link[Class() .. Group()]
  if not l then return end
  P:After(1.5, function()
    if InCombatLockdown() then return end
    if l.bars then CL:LoadBars(l.bars) end
    if l.binds then CL:LoadBinds(l.binds) end
  end)
end)

-------------------------------------------------------------------------------
-- Macros: biblioteca y las de cada clase ({id} se cambia por el nombre del hechizo en tu idioma)
-------------------------------------------------------------------------------
local PRESET = {
  ALL = { { "Bajar de la montura", "/dismount\n/cancelform" }, { "Foco", "/focus [@mouseover,exists][]" }, { "Marca calavera", "/script SetRaidTarget(\"target\", 8)" } },
  WARRIOR = { { "Carga o Intercepción", "#showtooltip\n/cast [stance:1] {11578}; [stance:3] {20252}" }, { "Grito de batalla", "#showtooltip\n/cast {47436}" }, { "Intervenir ratón", "#showtooltip\n/cast [@mouseover,help][help] {3411}" } },
  PALADIN = { { "Mano de salvación ratón", "#showtooltip\n/cast [@mouseover,help][help] {1038}" }, { "Señal de luz ratón", "#showtooltip\n/cast [@mouseover,help][help] {53563}" }, { "Imposición de manos", "#showtooltip\n/cast [@mouseover,help][help][@player] {48788}" } },
  HUNTER  = { { "Redirección al tanque", "#showtooltip\n/cast [@focus,help][@pet,exists] {34477}" }, { "Disparo tranquilizante", "#showtooltip\n/cast [@mouseover,harm][] {19801}" }, { "Mascota ataca", "/petattack" } },
  ROGUE   = { { "Secretos al tanque", "#showtooltip\n/cast [@focus,help][@targettarget,help] {57934}" }, { "Patada al foco", "#showtooltip\n/cast [@focus,harm][] {1766}" }, { "Ceguera ratón", "#showtooltip\n/cast [@mouseover,harm][] {2094}" } },
  PRIEST  = { { "Escudo ratón", "#showtooltip\n/cast [@mouseover,help,nodead][] {48066}" }, { "Infusión de poder", "#showtooltip\n/cast [@mouseover,help][@focus,help][] {10060}" }, { "Disipar ratón", "#showtooltip\n/cast [@mouseover,exists][] {988}" } },
  DEATHKNIGHT = { { "Atracción mortal ratón", "#showtooltip\n/cast [@mouseover,harm][] {49576}" }, { "Helada mental al foco", "#showtooltip\n/cast [@focus,harm][] {47528}" }, { "Resucitar aliado", "#showtooltip\n/cast [@mouseover,dead][] {61999}" } },
  SHAMAN  = { { "Escudo de tierra ratón", "#showtooltip\n/cast [@mouseover,help][@focus,help][] {49284}" }, { "Corte de viento al foco", "#showtooltip\n/cast [@focus,harm][] {57994}" }, { "Heroísmo o Ansia", "#showtooltip\n/cast {32182}\n/cast {2825}" } },
  MAGE    = { { "Contrahechizo al foco", "#showtooltip\n/cast [@focus,harm][] {2139}" }, { "Polimorfia al foco", "#showtooltip\n/cast [@focus,harm][] {118}" }, { "Robar hechizo ratón", "#showtooltip\n/cast [@mouseover,harm][] {30449}" } },
  WARLOCK = { { "Piedra de alma ratón", "#showtooltip\n/cast [@mouseover,help][help][@player] {47884}" }, { "Miedo al foco", "#showtooltip\n/cast [@focus,harm][] {6215}" }, { "Desterrar al foco", "#showtooltip\n/cast [@focus,harm][] {18647}" } },
  DRUID   = { { "Renacer ratón", "#showtooltip\n/cast [@mouseover,dead][] {48477}" }, { "Estimular", "#showtooltip\n/cast [@mouseover,help][@player] {29166}" }, { "Ciclón al foco", "#showtooltip\n/cast [@focus,harm][] {33786}" } },
}
local function Fill(body) return (body:gsub("{(%d+)}", function(id) return GetSpellInfo(tonumber(id)) or id end)) end
function CL:Presets()
  local out = {}
  for _, k in ipairs({ Class(), "ALL" }) do for _, m in ipairs(PRESET[k] or {}) do out[#out + 1] = { name = m[1], body = Fill(m[2]), preset = true } end end
  return out
end
function CL:CreateMacro(m, perChar)
  if InCombatLockdown() then return end
  local name = (m.name or "Pathwatch"):sub(1, 16)
  local general, char = GetNumMacros()
  if (perChar and char >= (MAX_CHARACTER_MACROS or 18)) or (not perChar and general >= (MAX_ACCOUNT_MACROS or 36)) then P:Print("no caben más macros.") return end
  local idx = GetMacroIndexByName(name)
  if idx and idx > 0 then EditMacro(idx, name, 1, m.body)
  else CreateMacro(name, 1, m.body, perChar and 1 or nil, perChar and 1 or nil) end
  P:Print(("macro «%s» creada; arrástrala desde /macro."):format(name))
end

-------------------------------------------------------------------------------
-- Guías
-------------------------------------------------------------------------------
local SLUG = { WARRIOR = "warrior", PALADIN = "paladin", HUNTER = "hunter", ROGUE = "rogue", PRIEST = "priest", DEATHKNIGHT = "death-knight", SHAMAN = "shaman", MAGE = "mage", WARLOCK = "warlock", DRUID = "druid" }
function CL:Guides()
  local s = SLUG[Class()] or "warrior"
  return {
    { "Calculador de talentos (Wowhead WotLK)", "https://www.wowhead.com/wotlk/talent-calc/" .. s },
    { "Guías de clase (Wowhead WotLK)", "https://www.wowhead.com/wotlk/guides/classes/" .. s },
    { "Guías de clase (Icy Veins WotLK)", "https://www.icy-veins.com/wotlk-classic/" .. s .. "-guide" },
    { "Mejor equipo por fase (Wowhead WotLK)", "https://www.wowhead.com/wotlk/guides/" .. s .. "-best-in-slot-gear" },
  }
end

-------------------------------------------------------------------------------
-- Compartir
-------------------------------------------------------------------------------
function CL:Export(kind, item) return U.Export("clase", { kind = kind, item = item }) end
function CL:Import(text)
  local t, err = U.Import(text, "clase")
  if not t then P:Print(err) return end
  local list = ({ build = mdb().builds, bars = mdb().bars, binds = mdb().binds, macro = mdb().macros })[t.kind]
  if not list or type(t.item) ~= "table" then P:Print("texto no válido.") return end
  table.insert(list, t.item)
  P:Print("importado: " .. tostring(t.item.name))
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local page, view = nil, "talentos"
local VIEWS = { { "talentos", "Talentos" }, { "barras", "Barras de acción" }, { "atajos", "Atajos" }, { "macros", "Macros" }, { "guias", "Guías" } }
local function Ask(title, def, fn) UI.Prompt(title, def or "", function(t) if t and t ~= "" then fn(t) end end) end

function CL.build(pg)
  page = pg
  pg.tabs = {}
  local prev
  for _, v in ipairs(VIEWS) do
    local b = UI.Button(pg, v[2], 110, 26, "ghost", function() view = v[1]; CL.show(pg) end)
    UI.Fit(b, 26, 90)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT") end
    pg.tabs[v[1]] = b; prev = b
  end
  local sw = UI.ButtonRow(pg, {
    { "Especialización 1", "ghost", function() if SetActiveTalentGroup then SetActiveTalentGroup(1) end end, { "Cambiar de especialización", "Pasa a tu primera especialización (lanza el cambio del juego)." } },
    { "Especialización 2", "ghost", function() if SetActiveTalentGroup then SetActiveTalentGroup(2) end end },
  }, 26)
  sw[2]:ClearAllPoints(); sw[2]:SetPoint("TOPRIGHT")
  sw[1]:ClearAllPoints(); sw[1]:SetPoint("RIGHT", sw[2], "LEFT", -4, 0)
  pg.spec = sw

  local card = UI.Card(pg)
  card:SetPoint("TOPLEFT", 0, -34); card:SetPoint("BOTTOMRIGHT", 0, 120)
  pg.card = card
  pg.head = UI.Text(card, 13, C.text); pg.head:SetPoint("TOPLEFT", 14, -12)
  pg.sub = UI.Text(card, 10, C.dim); pg.sub:SetPoint("TOPLEFT", pg.head, "BOTTOMLEFT", 0, -3); pg.sub:SetPoint("RIGHT", -14, 0)
  pg.actions = {}
  pg.list = UI.List(card, 40, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 8, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 40, -6); r.t:SetPoint("RIGHT", -300, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 40, 6); r.s:SetPoint("RIGHT", -300, 0)
    r.btns = {}
    for k = 1, 4 do
      local b = UI.Button(r, "", 70, 22, "ghost", function(self) if self.fn then self.fn(r.data) end end)
      b:SetPoint("RIGHT", -8 - (k - 1) * 74, 0); r.btns[k] = b
    end
  end, function(r, e)
    r.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_Note_01")
    r.t:SetText(e.title); r.s:SetText(e.sub or "")
    for k, b in ipairs(r.btns) do
      local a = e.actions and e.actions[k]
      if a then b.text:SetText(a[1]); b.fn = a[2]; b:SetStyle(a[3] or "ghost"); b:Show() else b:Hide() end
    end
  end)
  pg.list:SetPoint("TOPLEFT", 12, -52); pg.list:SetPoint("BOTTOMRIGHT", -16, 12)

  local opt = UI.Card(pg, "Al cambiar de especialización", "Interface\\Icons\\Spell_Nature_Reincarnation")
  opt:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -12); opt:SetPoint("BOTTOMRIGHT")
  local t1 = UI.Toggle(opt, "Cargar solo lo enlazado a la especialización", nil, function() return mdb().auto end, function(v) mdb().auto = v end)
  t1:SetPoint("TOPLEFT", 16, -42); t1:SetWidth(360)
  local t2 = UI.Toggle(opt, "Marcas de la build en el marco de talentos", nil, function() return mdb().markers end, function(v) mdb().markers = v end)
  t2:SetPoint("TOPLEFT", 400, -42); t2:SetWidth(340)
  local t3 = UI.Toggle(opt, "Al cargar barras, vaciar los huecos que estaban vacíos", nil, function() return mdb().emptyClear end, function(v) mdb().emptyClear = v end)
  t3:SetPoint("TOPLEFT", 16, -72); t3:SetWidth(420)
  pg.opts = { t1, t2, t3 }
  pg.linkText = UI.Text(opt, 10, C.dim); pg.linkText:SetPoint("TOPLEFT", 440, -78); pg.linkText:SetPoint("RIGHT", -16, 0)
end

local function LinkOf() local k = Class() .. Group(); mdb().link[k] = mdb().link[k] or {}; return mdb().link[k] end

local function Rows()
  local rows = {}
  local cls = Class()
  if view == "talentos" then
    page.head:SetText("Builds de talentos")
    local cur = CL:Current()
    local p = Points(cur)
    page.sub:SetText(("Ahora (especialización %d): %d/%d/%d  ·  «Aplicar» pone los puntos que te falten con la vista previa del juego."):format(Group(), p[1] or 0, p[2] or 0, p[3] or 0))
    for _, b in ipairs(mdb().builds) do
      if b.class == cls then
        local pp = Points(b.code)
        local gl = {}
        for _, id in ipairs(b.glyphs or {}) do gl[#gl + 1] = GetSpellInfo(id) or id end
        rows[#rows + 1] = { title = b.name .. (mdb().markBuild == b.name and " |cff40dcc8(marcada)|r" or ""), sub = ("%d/%d/%d"):format(pp[1] or 0, pp[2] or 0, pp[3] or 0) .. (#gl > 0 and (" · glifos: " .. table.concat(gl, ", ")) or ""),
          icon = "Interface\\Icons\\Ability_Marksmanship", item = b,
          actions = { { "Aplicar", function() CL:Apply(b.code) end, "primary" }, { "Marcar", function() mdb().markBuild = (mdb().markBuild ~= b.name) and b.name or nil; if PlayerTalentFrame and PlayerTalentFrame:IsShown() then pcall(MarkTalents) end; CL.show(page) end },
                      { "Compartir", function() UI.CopyBox("Build " .. b.name, CL:Export("build", b) .. "\n\nWowhead: https://www.wowhead.com/wotlk/talent-calc/" .. (SLUG[cls] or "") .. "/" .. b.code) end },
                      { "Borrar", function() for i, x in ipairs(mdb().builds) do if x == b then table.remove(mdb().builds, i) end end; CL.show(page) end, "danger" } } }
      end
    end
    return rows, {
      { "Guardar la mía", function() Ask("Nombre de la build", "Especialización " .. Group(), function(n) CL:SaveBuild(n); CL.show(page) end) end },
      { "Importar de Wowhead", function() UI.CopyBox("Pega el enlace del calculador de Wowhead (o el código 0503...-...)", "", function(t)
          local code = CL:ParseCode(t)
          if not code then CL:Import(t); CL.show(page) return end
          Ask("Nombre de la build", "Importada", function(n) table.insert(mdb().builds, { name = n, class = cls, code = code, glyphs = {}, t = time() }); CL.show(page) end)
        end, "Importar") end },
    }
  elseif view == "barras" then
    page.head:SetText("Barras de acción")
    page.sub:SetText("Guarda las 120 casillas (hechizos, objetos, macros, monturas y conjuntos de equipo) y vuelve a ponerlas.")
    local l = LinkOf()
    for _, s in ipairs(mdb().bars) do
      if s.class == cls then
        local n = 0; for _ in pairs(s.slots) do n = n + 1 end
        rows[#rows + 1] = { title = s.name .. (l.bars == s.name and (" |cff40dcc8(especialización " .. Group() .. ")|r") or ""), sub = n .. " casillas · " .. date("%d/%m %H:%M", s.t), icon = "Interface\\Icons\\INV_Misc_Book_09",
          actions = { { "Cargar", function() CL:LoadBars(s.name) end, "primary" }, { "Enlazar", function() l.bars = (l.bars ~= s.name) and s.name or nil; CL.show(page) end },
                      { "Guardar aquí", function() CL:SaveBars(s.name); CL.show(page) end }, { "Borrar", function() for i, x in ipairs(mdb().bars) do if x == s then table.remove(mdb().bars, i) end end; CL.show(page) end, "danger" } } }
      end
    end
    return rows, { { "Guardar mis barras", function() Ask("Nombre del conjunto de barras", "Especialización " .. Group(), function(n) CL:SaveBars(n); CL.show(page) end) end } }
  elseif view == "atajos" then
    page.head:SetText("Atajos de teclado")
    page.sub:SetText("Juegos de atajos completos para cambiar de golpe (por ejemplo, uno para sanar y otro para hacer daño).")
    local l = LinkOf()
    for _, s in ipairs(mdb().binds) do
      rows[#rows + 1] = { title = s.name .. (l.binds == s.name and (" |cff40dcc8(especialización " .. Group() .. ")|r") or ""), sub = #s.list .. " atajos · " .. date("%d/%m %H:%M", s.t), icon = "Interface\\Icons\\INV_Misc_Key_03",
        actions = { { "Cargar", function() CL:LoadBinds(s.name) end, "primary" }, { "Enlazar", function() l.binds = (l.binds ~= s.name) and s.name or nil; CL.show(page) end },
                    { "Guardar aquí", function() CL:SaveBinds(s.name); CL.show(page) end }, { "Borrar", function() for i, x in ipairs(mdb().binds) do if x == s then table.remove(mdb().binds, i) end end; CL.show(page) end, "danger" } } }
    end
    return rows, { { "Guardar mis atajos", function() Ask("Nombre del juego de atajos", "Principal", function(n) CL:SaveBinds(n); CL.show(page) end) end } }
  elseif view == "macros" then
    page.head:SetText("Macros")
    page.sub:SetText("Las tuyas guardadas y unas útiles de tu clase (con los nombres de hechizo de tu idioma). «Crear» la pone en /macro.")
    for _, m in ipairs(mdb().macros) do
      rows[#rows + 1] = { title = m.name, sub = m.body:gsub("\n", " · "), icon = "Interface\\Icons\\INV_Misc_Note_06",
        actions = { { "Crear", function() CL:CreateMacro(m, true) end, "primary" }, { "Editar", function() UI.CopyBox("Macro " .. m.name, m.body, function(t) m.body = t; CL.show(page) end, "Guardar") end },
                    { "Compartir", function() UI.CopyBox("Macro " .. m.name, CL:Export("macro", m)) end }, { "Borrar", function() for i, x in ipairs(mdb().macros) do if x == m then table.remove(mdb().macros, i) end end; CL.show(page) end, "danger" } } }
    end
    for _, m in ipairs(CL:Presets()) do
      rows[#rows + 1] = { title = m.name .. " |cff8c99a8(de serie)|r", sub = m.body:gsub("\n", " · "), icon = "Interface\\Icons\\INV_Misc_Note_05",
        actions = { { "Crear", function() CL:CreateMacro(m, true) end, "primary" }, { "Guardar", function() table.insert(mdb().macros, { name = m.name, body = m.body }); CL.show(page) end } } }
    end
    return rows, {
      { "Nueva", function() Ask("Nombre de la macro (16 letras)", "", function(n) UI.CopyBox("Texto de la macro", "#showtooltip\n", function(t) table.insert(mdb().macros, { name = n:sub(1, 16), body = t }); CL.show(page) end, "Guardar") end) end },
      { "Guardar las de /macro", function()
        local g, c = GetNumMacros()
        for i = 1, (MAX_ACCOUNT_MACROS or 36) + (MAX_CHARACTER_MACROS or 18) do
          local n, _, body = GetMacroInfo(i)
          if n then local dup; for _, x in ipairs(mdb().macros) do if x.name == n then dup = x end end; if dup then dup.body = body else table.insert(mdb().macros, { name = n, body = body }) end end
        end
        CL.show(page) end },
    }
  else
    page.head:SetText("Guías de " .. (UnitClass("player")))
    page.sub:SetText("Enlaces para copiar y abrir en el navegador.")
    for _, g in ipairs(CL:Guides()) do
      rows[#rows + 1] = { title = g[1], sub = g[2], icon = "Interface\\Icons\\INV_Misc_Book_07", actions = { { "Copiar", function() UI.CopyBox(g[1], g[2]) end, "primary" } } }
    end
    return rows, {}
  end
end

function CL.show(pg)
  pg = pg or page
  if not pg then return end
  for k, b in pairs(pg.tabs) do b:SetActive(k == view) end
  for _, t in ipairs(pg.opts) do t:Refresh() end
  pg.spec[1]:SetActive(Group() == 1); pg.spec[2]:SetActive(Group() == 2)
  local rows, acts = Rows()
  pg.list:SetData(rows)
  pg.list:SetEmpty("Nada guardado todavía.")
  for _, b in ipairs(pg.actions) do b:Hide() end
  local prev
  for k, a in ipairs(acts) do
    local b = pg.actions[k] or UI.Button(pg.card, "", 80, 24, "ghost"); pg.actions[k] = b
    b.text:SetText(a[1]); UI.Fit(b, 24, 70); b:SetScript("OnClick", a[2]); b:SetStyle(k == 1 and "primary" or "ghost")
    b:ClearAllPoints()
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("TOPRIGHT", -14, -12) end
    b:Show(); prev = b
  end
  local l = mdb().link[Class() .. Group()] or {}
  pg.linkText:SetText(("Especialización %d: barras «%s», atajos «%s»."):format(Group(), l.bars or "ninguna", l.binds or "ninguno"))
end
P:On("ACTIVE_TALENT_GROUP_CHANGED", function() if page and page:IsVisible() then CL.show(page) end end)
P:On("CHARACTER_POINTS_CHANGED", function() if page and page:IsVisible() then CL.show(page) end end)
function CL.status() local p = Points(CL:Current()); return ("%d/%d/%d · especialización %d"):format(p[1] or 0, p[2] or 0, p[3] or 0, Group()) end
