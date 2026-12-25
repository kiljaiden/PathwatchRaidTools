--[[ Pathwatch Raid Tools - Modules/Combate.lua
     · Anuncios de hechizos (idea de Invisus): tus hechizos importantes se anuncian solos; ahora con plantilla
       editable, canal por hechizo, susurro al objetivo y resurrecciones fuera de combate.
     · (Quién tiró y cronómetro está ahora en Pull.lua.)
     · Monitores (ideas de Kader's Raid Utilities): auras de paladín con Maestría en auras, maná de sanadores
       (detecta sanadores solo por lo que curan) con «bebiendo», y contador de Hender armadura.
       (3.0.0) Más los Vigías de Wargames Raid Tools: provocaciones, externos activos, Foco mágico y paradas. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data
local GROUPMASK = 0x7

-------------------------------------------------------------------------------
-- Anuncios de hechizos
-------------------------------------------------------------------------------
local A = P:Module({
  key = "anuncios", name = "Anuncios de hechizos", group = "combate", order = 30,
  icon = "Interface\\Icons\\Spell_Holy_Rapture",
  desc = "Anuncia solos tus hechizos importantes (renacer, manos, estimular, himnos, rituales...).",
  defaults = { spells = {}, onlyInstance = true, rez = true, rezChan = "GROUP" },
})
local function adb() return P.db.anuncios end
function A:Conf(id)
  local base = (id and D.ANNOUNCE[id]) or { "", "NONE" }
  local c = (id and adb().spells[id]) or {}
  return { on = c.on ~= false, text = c.text or base[1], chan = c.chan or base[2], whisper = (c.whisper == nil) and base[3] or c.whisper }
end

local function UnitMana(name)
  local u = P:UnitByName(name)
  if u and UnitPowerType(u) == 0 and UnitPowerMax(u, 0) > 0 then return math.floor(UnitPower(u, 0) / UnitPowerMax(u, 0) * 100 + 0.5) end
end

local function Announce(id, target)
  local conf = A:Conf(id)
  if not conf.on or conf.chan == "NONE" then return end
  if adb().onlyInstance and not IsInInstance() then return end
  local link = GetSpellLink(id) or GetSpellInfo(id)
  local msg = conf.text:gsub("{hechizo}", link):gsub("{objetivo}", target or ""):gsub("{mana}", tostring(UnitMana(target or "") or "?"))
  P:Say(msg, conf.chan)
  if conf.whisper and target and target ~= P.player and P:UnitByName(target) and conf.chan ~= "SELF" then
    SendChatMessage(("Pathwatch > %s en ti."):format(link), "WHISPER", nil, target)
  end
end

P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, srcName, _, _, dstName, _, spellId)
  if srcName ~= P.player or not P:Active("anuncios") then return end
  if sub ~= "SPELL_CAST_SUCCESS" and sub ~= "SPELL_RESURRECT" then return end
  local id = D.CD_ALIAS[spellId] or spellId
  if D.ANNOUNCE[id] then Announce(id, dstName) end
end)
P:On("UNIT_SPELLCAST_SENT", function(unit, spell, _, target)
  if unit ~= "player" or not P:Active("anuncios") or not adb().rez or InCombatLockdown() then return end
  for id in pairs(D.REZ) do
    if GetSpellInfo(id) == spell and target and target ~= "" then
      P:Say(("Resucitando a %s"):format(target), adb().rezChan)
      return
    end
  end
end)

function A.build(page)
  local top = UI.Card(page, "General", "Interface\\Icons\\INV_Misc_Gear_01")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(96)
  local t1 = UI.Toggle(top, "Solo dentro de mazmorras y bandas", nil, function() return adb().onlyInstance end, function(v) adb().onlyInstance = v end)
  t1:SetPoint("TOPLEFT", 16, -46); t1:SetWidth(320)
  local t2 = UI.Toggle(top, "Anunciar resurrecciones fuera de combate", nil, function() return adb().rez end, function(v) adb().rez = v end)
  t2:SetPoint("TOPLEFT", 370, -46); t2:SetWidth(340)
  local list = UI.Card(page, "Hechizos", "Interface\\Icons\\Spell_Holy_Rapture")
  list:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -14); list:SetPoint("BOTTOMRIGHT")
  local help = UI.Text(list, 10, C.dim); help:SetPoint("TOPLEFT", 16, -40); help:SetPoint("RIGHT", -16, 0)
  help:SetText("Solo verás anunciados los que tú lanzas. Plantilla: {hechizo}, {objetivo} y {mana} (maná del objetivo). Clic en el texto para cambiarlo.")
  local ids = {}
  for id in pairs(D.ANNOUNCE) do ids[#ids + 1] = id end
  table.sort(ids, function(a, b) return (GetSpellInfo(a) or "") < (GetSpellInfo(b) or "") end)
  page.list = UI.List(list, 34, function(r)
    r.sw = UI.Switch(r, true, function(on) local c = adb().spells[r.data] or {}; c.on = on; adb().spells[r.data] = c end); r.sw:SetPoint("LEFT", 8, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", r.sw, "RIGHT", 10, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.n:SetWidth(170)
    r.tx = UI.Button(r, "", 300, 24, "flat"); r.tx:SetPoint("LEFT", r.n, "RIGHT", 6, 0)
    r.tx.text:ClearAllPoints(); r.tx.text:SetPoint("LEFT", 6, 0); r.tx.text:SetPoint("RIGHT", -6, 0); r.tx.text:SetJustifyH("LEFT")
    r.tx:SetScript("OnClick", function() local c = A:Conf(r.data); UI.Prompt("Plantilla de " .. (GetSpellInfo(r.data) or ""), c.text, function(t)
      local cc = adb().spells[r.data] or {}; cc.text = t ~= "" and t or nil; adb().spells[r.data] = cc; A.show(page) end) end)
    r.ch = UI.Choice(r, 140, UI.CHANNELS, function() return A:Conf(r.data).chan end, function(v) local cc = adb().spells[r.data] or {}; cc.chan = v; adb().spells[r.data] = cc end)
    r.ch:SetPoint("RIGHT", -110, 0)
    r.wh = UI.Switch(r, false, function(on) local cc = adb().spells[r.data] or {}; cc.whisper = on; adb().spells[r.data] = cc end); r.wh:SetPoint("RIGHT", -60, 0)
    r.whl = UI.Text(r, 10, C.dim); r.whl:SetPoint("LEFT", r.wh, "RIGHT", 6, 0); r.whl:SetText("susurro")
  end, function(r, id)
    local c = A:Conf(id)
    local name, _, icon = GetSpellInfo(id)
    r.sw:SetChecked(c.on); r.icon:SetTexture(icon); r.n:SetText(name or id); r.tx.text:SetText("|cff8c99a8" .. c.text .. "|r")
    r.ch:Refresh(); r.wh:SetChecked(c.whisper)
  end)
  page.list:SetPoint("TOPLEFT", 16, -72); page.list:SetPoint("BOTTOMRIGHT", -20, 14)
  page.ids = ids
end
function A.show(page) page.list:SetData(page.ids) end

-------------------------------------------------------------------------------
-- Monitores: auras de paladín, maná de sanadores, Hender armadura
-------------------------------------------------------------------------------
local MO = P:Module({
  key = "monitores", name = "Monitores", group = "combate", order = 50,
  icon = "Interface\\Icons\\Spell_Holy_AuraMastery",
  desc = "Auras de paladín, maná de sanadores, Hender armadura, provocaciones, externos, Foco mágico y paradas del jefe en ventanitas.",
  defaults = { auras = false, mana = false, sunder = false, manaManual = "", manaAuto = true, sunderCount = {}, manaAvg = true, manaSelf = false, manaRez = true,
               taunts = false, externals = false, focus = false, parry = false,
               tauntAnnounce = "SELF", tauntAnnounceAll = false, tauntKeep = 20, focusMissing = true, parryAlert = true },
})
local function mdb() return P.db.monitores end
local healers = {}   -- nombre -> curaciones vistas
local mastery = {}   -- nombre -> GetTime() de su Maestría en auras
local panels = {}

-- auras
local function AuraLines()
  local lines = {}
  P:ForGroup(function(unit, name, class, _, online)
    if class ~= "PALADIN" then return end
    local aura, icon
    for _, id in ipairs(D.PALADIN_AURAS) do
      local an = GetSpellInfo(id)
      local n, _, ic, _, _, _, _, caster = UnitAura(unit, an)
      if n and caster and UnitIsUnit(caster, unit) then aura, icon = n, ic break end
    end
    local cr, cg, cb = UI.ClassRGB(class)
    local am = mastery[name] and (GetTime() - mastery[name] < 6)
    lines[#lines + 1] = { name, am and "|cff40dcc8MAESTRÍA|r" or (aura or "|cffff6666sin aura|r"), cr, cg, cb, icon = am and select(3, GetSpellInfo(D.AURA_MASTERY)) or icon or "Interface\\Icons\\INV_Misc_QuestionMark",
      value = am and 1 or nil, tip = { name, aura or "Sin aura propia" } }
  end)
  return lines
end

-- maná
local DRINK = {}
P:OnLoad(function() for _, id in ipairs(D.DRINK) do local n = GetSpellInfo(id); if n then DRINK[n] = true end end end)
local function IsHealer(unit, name, class)
  if not D.HEAL_CLASS[class] then return false end
  local manual = mdb().manaManual:lower()
  if manual ~= "" and manual:find(name:lower(), 1, true) then return true end
  if UnitGroupRolesAssigned then local _, heal = UnitGroupRolesAssigned(unit); if heal then return true end end
  -- papel sacado de los talentos (Papeles.lua)
  if P.Role and P.GetInfo and P.GetInfo(name) and P:Role(name, unit) == "H" then return true end
  return mdb().manaAuto and (healers[name] or 0) >= 6
end
local REZNAME = {}
P:OnLoad(function() for id in pairs(D.REZ or {}) do local n = GetSpellInfo(id); if n then REZNAME[n] = true end end end)
local function ManaLines()
  local lines = {}
  local sum, cnt = 0, 0
  P:ForGroup(function(unit, name, class, _, online)
    if not IsHealer(unit, name, class) and not (mdb().manaSelf and name == P.player) then return end
    local cr, cg, cb = UI.ClassRGB(class)
    local right, value
    if not online then right = "|cff666666desconectado|r"
    elseif UnitIsDeadOrGhost(unit) then right = "|cffff6666muerto|r"
    else
      local mx = UnitPowerMax(unit, 0)
      value = mx > 0 and UnitPower(unit, 0) / mx or 0
      right = ("%d%%"):format(value * 100 + 0.5)
      for i = 1, 40 do
        local n, _, _, _, _, dur, exp = UnitBuff(unit, i)
        if not n then break end
        if DRINK[n] then right = ("|cff40dcc8bebiendo %s|r %s"):format(exp and UI.Clock(exp - GetTime()) or "", right) end
      end
      if mdb().manaRez then
        local sp = UnitCastingInfo(unit)
        if sp and REZNAME[sp] then right = "|cff5cdb75resucitando|r " .. right end
      end
      sum, cnt = sum + value, cnt + 1
    end
    lines[#lines + 1] = { name, right, cr, cg, cb, value = value }
  end)
  table.sort(lines, function(a, b) return (a.value or 2) < (b.value or 2) end)
  if mdb().manaAvg and cnt > 0 then table.insert(lines, 1, { "Media", ("%d%%"):format(sum / cnt * 100 + 0.5), 0.25, 0.86, 0.78, value = sum / cnt }) end
  return lines
end

-- Hender armadura
local function SunderLines()
  local list = {}
  for n, c in pairs(mdb().sunderCount) do list[#list + 1] = { n, tostring(c), c = c } end
  table.sort(list, function(a, b) return a.c > b.c end)
  local total = 0
  for _, l in ipairs(list) do total = total + l.c end
  for _, l in ipairs(list) do l.value = total > 0 and l.c / total or 0; local u = P:UnitByName(l[1]); l[3], l[4], l[5] = UI.ClassRGB(u and select(2, UnitClass(u))) end
  return list
end
function MO:SunderReport()
  local list = SunderLines()
  if #list == 0 then P:Say("Hender armadura: nadie.", "GROUP") return end
  local t = {}
  for _, l in ipairs(list) do t[#t + 1] = l[1] .. " " .. l[2] end
  P:Say("Hender armadura: " .. table.concat(t, ", "), "GROUP")
end
function MO:SunderReset() wipe(mdb().sunderCount) end

P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, srcName, srcFlags, _, _, _, spellId)
  if not P:Active("monitores") or not srcName or bit.band(srcFlags or 0, GROUPMASK) == 0 then return end
  if sub == "SPELL_HEAL" or sub == "SPELL_PERIODIC_HEAL" then healers[srcName] = (healers[srcName] or 0) + 1
  elseif sub == "SPELL_CAST_SUCCESS" then
    if D.SUNDER[spellId] or D.DEVASTATE[spellId] then mdb().sunderCount[srcName] = (mdb().sunderCount[srcName] or 0) + 1 end
    if spellId == D.AURA_MASTERY then mastery[srcName] = GetTime() end
  end
end)

-------------------------------------------------------------------------------
-- (3.0.0) Vigías de combate de Wargames Raid Tools, fundidos aquí como cuatro monitores más:
-- provocaciones (y las fallidas), externos activos, Foco mágico y paradas del jefe.
-------------------------------------------------------------------------------
local VG = { taunts = {}, ext = {}, parries = {} }
local function SpellSet(ids) local t = {}; for _, id in ipairs(ids) do local n = GetSpellInfo(id); if n then t[n] = id end end; return t end
local TAUNTS, EXTS, FOCUS
local function VInit()
  if TAUNTS then return end
  TAUNTS = SpellSet({ 355, 6795, 62124, 56222, 49576, 694, 31789, 1161, 5209 })
  EXTS = SpellSet({ 33206, 47788, 6940, 10278, 1038, 10060, 29166, 57934, 34477, 64205, 54428, 53601 })
  FOCUS = GetSpellInfo(54646)
end
local function Short(n) return n and (n:match("^[^%-]+") or n) or "?" end
local function IsBossGUID(guid)
  if not guid then return false end
  for i = 1, 4 do if UnitGUID("boss" .. i) == guid then return true end end
  for _, u in ipairs({ "target", "focus", "targettarget" }) do
    if UnitGUID(u) == guid and UnitClassification(u) == "worldboss" then return true end
  end
  return false
end
local function Mine(f) return f and bit.band(f, 0x7) ~= 0 and bit.band(f, 0x400) ~= 0 end
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, src, sF, dG, dst, dF, a1, spell, _, a4)
  if not P:Active("monitores") then return end
  local d = mdb()
  if not (d.taunts or d.externals or d.parry) then return end
  VInit()
  if d.taunts and (sub == "SPELL_AURA_APPLIED" or sub == "SPELL_MISSED") and TAUNTS[spell] and Mine(sF) then
    if sub == "SPELL_AURA_APPLIED" and dG and bit.band(dF or 0, 0x400) ~= 0 then return end
    table.insert(VG.taunts, 1, { t = GetTime(), src = Short(src), dst = dst or "?", spell = spell, failed = sub == "SPELL_MISSED" })
    while #VG.taunts > 10 do table.remove(VG.taunts) end
    if sub == "SPELL_MISSED" or d.tauntAnnounceAll then
      P:Say(("[Provocar] %s > %s (%s)%s"):format(Short(src), dst or "?", spell, sub == "SPELL_MISSED" and " FALLÓ" or ""), d.tauntAnnounce)
    end
  end
  if d.externals and EXTS[spell] and Mine(dF) then
    if sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_REFRESH" then
      local _, _, _, _, _, du = UnitAura(Short(dst), spell)
      VG.ext[dst .. spell] = { dst = Short(dst), src = Short(src), spell = spell, icon = select(3, GetSpellInfo(EXTS[spell])), exp = GetTime() + (du or 10), dur = du or 10 }
    elseif sub == "SPELL_AURA_REMOVED" then VG.ext[dst .. spell] = nil end
  end
  if d.parry and (sub == "SWING_MISSED" or sub == "SPELL_MISSED") and Mine(sF) and IsBossGUID(dG) then
    local miss = sub == "SWING_MISSED" and a1 or a4
    if miss == "PARRY" then
      local n = Short(src)
      VG.parries[n] = (VG.parries[n] or 0) + 1
      if d.parryAlert and n == P.player then UIErrorsFrame:AddMessage("¡El jefe ha parado tu golpe! Ponte detrás.", 1, 0.4, 0.3) end
    end
  end
end)
P:On("PLAYER_REGEN_DISABLED", function() wipe(VG.parries) end)

local function TauntLines()
  local out, now, d = {}, GetTime(), mdb()
  for _, t in ipairs(VG.taunts) do
    if now - t.t < (d.tauntKeep or 20) then
      local u = P:UnitByName(t.src)
      local cr, cg, cb = UI.ClassRGB(u and select(2, UnitClass(u)))
      out[#out + 1] = { t.src .. " > " .. t.dst, (t.failed and "|cffff6666falló|r " or "") .. "|cff8c99a8" .. math.floor(now - t.t) .. " s|r", cr, cg, cb }
    end
  end
  return out
end
local function ExtLines()
  local list, now = {}, GetTime()
  for k, e in pairs(VG.ext) do if e.exp > now then list[#list + 1] = e else VG.ext[k] = nil end end
  table.sort(list, function(a, b) return a.exp < b.exp end)
  local out = {}
  for _, e in ipairs(list) do
    local u = P:UnitByName(e.dst)
    local cr, cg, cb = UI.ClassRGB(u and select(2, UnitClass(u)))
    out[#out + 1] = { e.dst .. " |cff8c99a8< " .. e.src .. "|r", UI.Clock(e.exp - now), cr, cg, cb, icon = e.icon, value = (e.exp - now) / e.dur }
  end
  return out
end
local function FocusLines()
  VInit()
  local out, mages = {}, {}
  if not FOCUS then return out end
  P:ForGroup(function(_, name, class) if class == "MAGE" then mages[name] = false end end)
  P:ForGroup(function(unit, name)
    for i = 1, 40 do
      local n, _, _, _, _, _, _, caster = UnitAura(unit, i, "HELPFUL")
      if not n then break end
      if n == FOCUS and caster then local cn = UnitName(caster); if cn and cn ~= name and mages[cn] ~= nil then mages[cn] = name end end
    end
  end)
  for m, tgt in pairs(mages) do
    if tgt or mdb().focusMissing then out[#out + 1] = { m, tgt and ("|cff5cdb75> " .. tgt .. "|r") or "|cffff6666sin objetivo|r", 0.41, 0.8, 0.94 } end
  end
  return out
end
local function ParryLines()
  local l = {}
  for n, c in pairs(VG.parries) do l[#l + 1] = { n, c } end
  table.sort(l, function(a, b) return a[2] > b[2] end)
  local out = {}
  for _, e in ipairs(l) do
    local u = P:UnitByName(e[1])
    local cr, cg, cb = UI.ClassRGB(u and select(2, UnitClass(u)))
    out[#out + 1] = { e[1], tostring(e[2]), cr, cg, cb }
  end
  return out
end

local DEF = {
  auras = { "Auras de paladín", "Interface\\Icons\\Spell_Holy_DevotionAura", AuraLines, { "RIGHT", "RIGHT", -260, 160 }, "No hay paladines." },
  mana = { "Maná de sanadores", "Interface\\Icons\\INV_Drink_18", ManaLines, { "RIGHT", "RIGHT", -260, 20 }, "Sin sanadores detectados." },
  sunder = { "Hender armadura", "Interface\\Icons\\Ability_Warrior_Sunder", SunderLines, { "RIGHT", "RIGHT", -260, -120 }, "Nadie ha hendido aún." },
  taunts = { "Provocaciones", "Interface\\Icons\\Spell_Nature_Reincarnation", TauntLines, { "LEFT", "LEFT", 240, 160 }, "Nadie ha provocado." },
  externals = { "Externos activos", "Interface\\Icons\\Spell_Holy_PainSupression", ExtLines, { "LEFT", "LEFT", 240, 40 }, "Ningún externo activo." },
  focus = { "Foco mágico", "Interface\\Icons\\Spell_Arcane_StudentOfMagic", FocusLines, { "LEFT", "LEFT", 240, -80 }, "No hay magos." },
  parry = { "Paradas del jefe", "Interface\\Icons\\Ability_Parry", ParryLines, { "LEFT", "LEFT", 240, -180 }, "El jefe no ha parado a nadie." },
}
function MO:Panel(key)
  if panels[key] then return panels[key] end
  local def = DEF[key]
  local p = UI.Floating("mon_" .. key, { title = def[1], icon = def[2], width = 200, maxRows = 12, point = def[4], empty = def[5],
    onHide = function() mdb()[key] = false; P.Hub:Refresh("monitores") end,
    menu = (key == "sunder" and function(_, items)
      items[#items + 1] = { text = "Anunciar", func = function() MO:SunderReport() end }
      items[#items + 1] = { text = "Poner a cero", func = function() MO:SunderReset() end }
    end) or (key == "mana" and function(_, items)
      items[#items + 1] = { text = "Media de la banda", checked = mdb().manaAvg, func = function() mdb().manaAvg = not mdb().manaAvg end }
      items[#items + 1] = { text = "Mostrarme siempre", checked = mdb().manaSelf, func = function() mdb().manaSelf = not mdb().manaSelf end }
      items[#items + 1] = { text = "Quién está resucitando", checked = mdb().manaRez, func = function() mdb().manaRez = not mdb().manaRez end }
    end) or nil })
  function p:Refresh() self:SetLines(def[3]()) end
  panels[key] = p
  return p
end
function MO.enable()
  MO.ticker = MO.ticker or P:Every(0.5, function()
    for key in pairs(DEF) do
      local on = P:Active("monitores") and mdb()[key]
      local p = MO:Panel(key)
      if on and P:InGroup() then if not p:IsShown() then p:Show() end p:Refresh() elseif p:IsShown() then p:Hide() end
    end
  end)
end
function MO.disable() for _, p in pairs(panels) do p:Hide() end end
P:Slash({ "hender" }, "[anunciar|cero]  contador de Hender armadura", function(r)
  r = (r or ""):lower()
  if r == "anunciar" then MO:SunderReport() elseif r == "cero" then MO:SunderReset() else mdb().sunder = not mdb().sunder end
end)
P:Slash({ "auras" }, "muestra u oculta las auras de paladín", function() mdb().auras = not mdb().auras end)
P:Slash({ "mana" }, "muestra u oculta el maná de sanadores", function() mdb().mana = not mdb().mana end)

function MO.build(page)
  local function card(key, title, icon, desc, anchor, extra)
    local c = UI.Card(page, title, icon)
    c:SetHeight(216)
    if anchor then c:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 14, 0) else c:SetPoint("TOPLEFT") end
    c:SetWidth(300)
    local t = UI.Toggle(c, "Mostrar", desc, function() return mdb()[key] end, function(v) mdb()[key] = v end)
    t:SetPoint("TOPLEFT", 16, -46); t:SetPoint("RIGHT", -16, 0)
    page.toggles[#page.toggles + 1] = t
    if extra then extra(c) end
    return c
  end
  page.toggles = {}
  local a = card("auras", "Auras de paladín", "Interface\\Icons\\Spell_Holy_DevotionAura", "Qué aura lleva cada paladín y cuándo usan Maestría en auras.")
  local b = card("mana", "Maná de sanadores", "Interface\\Icons\\INV_Drink_18", "Porcentaje de maná, muertos, desconectados y bebiendo.", a, function(c)
    local t = UI.Toggle(c, "Detectar sanadores por lo que curan", nil, function() return mdb().manaAuto end, function(v) mdb().manaAuto = v end)
    t:SetPoint("TOPLEFT", 16, -96); t:SetPoint("RIGHT", -16, 0)
    local t2 = UI.Toggle(c, "Media y quién resucita", nil, function() return mdb().manaAvg end, function(v) mdb().manaAvg = v; mdb().manaRez = v end)
    t2:SetPoint("TOPLEFT", 16, -122); t2:SetPoint("RIGHT", -16, 0); page.toggles[#page.toggles + 1] = t2
    local e = UI.Field(c, "Sanadores fijos (nombres)", 268); e:SetPoint("TOPLEFT", 16, -164); e:SetText(mdb().manaManual)
    e.onCommit = function(x) mdb().manaManual = x:GetText() or "" end
  end)
  card("sunder", "Hender armadura", "Interface\\Icons\\Ability_Warrior_Sunder", "Cuántas veces ha hendido cada uno (también Devastar).", b, function(c)
    local bs = UI.ButtonRow(c, { { "Anunciar", "primary", function() MO:SunderReport() end }, { "Poner a cero", "ghost", function() MO:SunderReset() end } }, 26)
    bs[1]:SetPoint("BOTTOMLEFT", 16, 16)
  end)
  -- segunda fila: los vigías que venían de Wargames Raid Tools
  local sf, child = UI.Scroll(page)
  sf:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -14); sf:SetPoint("BOTTOMRIGHT", -10, 0)
  local function card2(key, title, icon, desc, x, extra)
    local c = UI.Card(child, title, icon)
    c:SetPoint("TOPLEFT", x, 0); c:SetSize(216, 190)
    local t = UI.Toggle(c, "Mostrar", desc, function() return mdb()[key] end, function(v) mdb()[key] = v end)
    t:SetPoint("TOPLEFT", 14, -46); t:SetPoint("RIGHT", -14, 0)
    page.toggles[#page.toggles + 1] = t
    if extra then extra(c) end
  end
  card2("taunts", "Provocaciones", "Interface\\Icons\\Spell_Nature_Reincarnation", "Quién provoca a quién y si falló.", 0, function(c)
    local t = UI.Toggle(c, "Anunciarlas todas", nil, function() return mdb().tauntAnnounceAll end, function(v) mdb().tauntAnnounceAll = v end)
    t:SetPoint("TOPLEFT", 14, -96); t:SetPoint("RIGHT", -14, 0); page.toggles[#page.toggles + 1] = t
    local l = UI.Label(c, "Avisar de las fallidas"); l:SetPoint("TOPLEFT", 14, -128)
    local ch = UI.Choice(c, 186, UI.CHANNELS, function() return mdb().tauntAnnounce end, function(v) mdb().tauntAnnounce = v end)
    ch:SetPoint("TOPLEFT", 14, -142); page.toggles[#page.toggles + 1] = ch
  end)
  card2("externals", "Externos activos", "Interface\\Icons\\Spell_Holy_PainSupression", "Supresión del dolor, Manos, Innervar... sobre quién y cuánto queda.", 228)
  card2("focus", "Foco mágico", "Interface\\Icons\\Spell_Arcane_StudentOfMagic", "A quién se lo puso cada mago.", 456, function(c)
    local t = UI.Toggle(c, "También los que no lo han puesto", nil, function() return mdb().focusMissing end, function(v) mdb().focusMissing = v end)
    t:SetPoint("TOPLEFT", 14, -104); t:SetPoint("RIGHT", -14, 0); page.toggles[#page.toggles + 1] = t
  end)
  card2("parry", "Paradas del jefe", "Interface\\Icons\\Ability_Parry", "Quién hace que el jefe pare (y acelere su golpe).", 684, function(c)
    local t = UI.Toggle(c, "Aviso si el jefe te para a ti", nil, function() return mdb().parryAlert end, function(v) mdb().parryAlert = v end)
    t:SetPoint("TOPLEFT", 14, -104); t:SetPoint("RIGHT", -14, 0); page.toggles[#page.toggles + 1] = t
  end)
  sf:SetContentHeight(200)
end
function MO.show(page) for _, t in ipairs(page.toggles) do t:Refresh() end end
