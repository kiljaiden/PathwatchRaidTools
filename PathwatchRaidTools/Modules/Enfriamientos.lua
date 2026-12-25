--[[ Pathwatch Raid Tools - Modules/Enfriamientos.lua
     Enfriamientos de banda y Turnos. Une tres ideas en una:
       · rastreador de CD de Kader's Raid Utilities (clon de RaidCooldowns),
       · barras de CD de Invisus Raid Tools,
       · órdenes de hechizos de Invisus («Spell Orders»).
     Mejoras: los que llevan Pathwatch comparten sus CD y talentos (se ve aunque no lo hayan usado),
     muertos y desconectados en gris, clic para pedir el hechizo, y los turnos avanzan solos y avisan al siguiente. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

-------------------------------------------------------------------------------
-- Estado compartido de CD
-------------------------------------------------------------------------------
local CD = { ready = {}, known = {} }   -- ready[name][spell] = GetTime() en que vuelve; known[name][spell] = true
P.CD = CD

local function canon(id) return D.CD_ALIAS[id] or id end

function CD:Remaining(name, spell)
  local t = self.ready[name] and self.ready[name][spell]
  return t and math.max(0, t - GetTime()) or 0
end

function CD:Mark(name, spell, remaining)
  local info = D.CD[spell]
  if not info then return end
  self.ready[name] = self.ready[name] or {}
  self.known[name] = self.known[name] or {}
  self.ready[name][spell] = GetTime() + (remaining or info[2])
  self.known[name][spell] = true
  P:Fire("CD_USED", name, spell)
end

--- ¿Puede tener este hechizo? (por clase, facción y, si es de talento, si lo hemos visto)
function CD:Has(unit, name, class, spell)
  local info = D.CD[spell]
  if not info or info[1] ~= class then return false end
  if self.known[name] and self.known[name][spell] then return true end
  if info[3] then return false end
  if spell == 32182 or spell == 2825 then
    local fac = UnitFactionGroup(unit)
    return (spell == 32182) == (fac == "Alliance")
  end
  return true
end

-- registro de combate
local GROUPMASK = 0x7
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, srcName, srcFlags, _, _, _, spellId)
  if sub ~= "SPELL_CAST_SUCCESS" and sub ~= "SPELL_RESURRECT" and sub ~= "SPELL_AURA_APPLIED" then return end
  if not srcName or bit.band(srcFlags or 0, GROUPMASK) == 0 then return end
  local id = canon(spellId)
  if not D.CD[id] then return end
  if sub == "SPELL_AURA_APPLIED" and id ~= 47883 then return end
  if CD:Remaining(srcName, id) > D.CD[id][2] - 3 then return end
  CD:Mark(srcName, id)
end)

-- compartir con los que llevan Pathwatch: "id:resto,id:resto"
local function MyList()
  local t = {}
  local _, myClass = UnitClass("player")
  for id, info in pairs(D.CD) do
    local known
    if info[1] == myClass then
      if IsSpellKnown then known = IsSpellKnown(id) end
      if not known then local n = GetSpellInfo(id); known = n and GetSpellInfo(n) ~= nil end
    end
    if known then t[#t + 1] = id .. ":" .. math.floor(CD:Remaining(P.player, id)) end
  end
  return table.concat(t, ",")
end
function CD:Share() if P:InGroup() then P:Send("CK", MyList()) end end
P.comm.CK = function(data, sender)
  if sender == P.player then return end
  for id, rest in data:gmatch("(%d+):(%d+)") do
    id, rest = tonumber(id), tonumber(rest)
    CD.known[sender] = CD.known[sender] or {}
    CD.known[sender][id] = true
    if rest > 0 then CD.ready[sender] = CD.ready[sender] or {}; CD.ready[sender][id] = GetTime() + rest end
  end
end
P:Listen("CD_USED", function(name) if name == P.player then P:After(0.5, function() CD:Share() end) end end)
local lastShare = 0
P:On("RAID_ROSTER_UPDATE", function() if GetTime() - lastShare > 20 then lastShare = GetTime(); P:After(3, function() CD:Share() end) end end)
P:On("PARTY_MEMBERS_CHANGED", function() if GetTime() - lastShare > 20 then lastShare = GetTime(); P:After(3, function() CD:Share() end) end end)
P:OnLogin(function() P:After(8, function() CD:Share() end) end)

-------------------------------------------------------------------------------
-- (3.0.0) Fundido con el «CD de banda» de Wargames Raid Tools: también se entiende con Centinela y con quien
-- aún lleve WRT. Mensajes del prefijo CENTINELA: «RK» (qué CD conoce) y «RC» (CD usado, resto y duración real
-- con talentos y glifos). Se reciben y se mandan los míos, así los dos addons ven los mismos tiempos.
-------------------------------------------------------------------------------
local CEN = "CENTINELA"
local CEN_KEYS = {
  BLOODLUST = 2825, HEROISM = 32182, DIVINE_HYMN = 64843, HYMN_OF_HOPE = 64901, TRANQUILITY = 48447, AURA_MASTERY = 31821,
  DIVINE_SACRIFICE = 64205, MANA_TIDE = 16190, AMZ = 51052, SHATTERING = 64382, ARMY = 42650, PAIN_SUPPRESSION = 33206,
  GUARDIAN_SPIRIT = 47788, POWER_INFUSION = 10060, HAND_SACRIFICE = 6940, HAND_PROTECTION = 10278, LAY_ON_HANDS = 48788,
  INNERVATE = 29166, MISDIRECTION = 34477, TRICKS = 57934, REBIRTH = 48477, SOULSTONE = 47883, REINCARNATION = 20608,
  SHIELD_WALL = 871, LAST_STAND = 12975, ICEBOUND = 48792, VAMPIRIC_BLOOD = 55233, SURVIVAL_INSTINCTS = 61336, BARKSKIN = 22812,
  DIVINE_PROTECTION = 498, DIVINE_SHIELD = 642, CHALLENGING_SHOUT = 1161, CHALLENGING_ROAR = 5209, DIVINE_INTERVENTION = 19752,
  HAND_SALVATION = 1038,
}
local CEN_OF = {}
for k, id in pairs(CEN_KEYS) do CEN_OF[id] = k end
local function CenId(key)
  local id = CEN_KEYS[key or ""]
  return id and canon(id)
end
P:On("CHAT_MSG_ADDON", function(prefix, msg, _, sender)
  if prefix ~= CEN or not msg then return end
  sender = sender and sender:match("^[^%-]+")
  if not sender or sender == P.player then return end
  local cmd, a1, a2 = strsplit("\t", msg)
  if cmd == "RK" then
    CD.known[sender] = CD.known[sender] or {}
    for k in (a1 or ""):gmatch("[^,]+") do local id = CenId(k); if id then CD.known[sender][id] = true end end
  elseif cmd == "RC" then
    local id, rem = CenId(a1), tonumber(a2)
    if id and rem and D.CD[id] then
      CD.ready[sender] = CD.ready[sender] or {}; CD.known[sender] = CD.known[sender] or {}
      CD.ready[sender][id] = GetTime() + rem; CD.known[sender][id] = true
      P:Fire("CD_USED", sender, id)
    end
  end
end)
-- mi tiempo real (con talentos y glifos) a Centinela
P:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, spell)
  if unit ~= "player" or not P:InGroup() then return end
  for id, key in pairs(CEN_OF) do
    if GetSpellInfo(id) == spell then
      P:After(0.3, function()
        local st, du = GetSpellCooldown(spell)
        local chan = P:Channel()
        if st and du and du > 1.5 and chan then
          local rem = st + du - GetTime()
          CD.ready[P.player] = CD.ready[P.player] or {}; CD.ready[P.player][canon(id)] = GetTime() + rem
          SendAddonMessage(CEN, table.concat({ "RC", key, math.floor(rem + 0.5), math.floor(du + 0.5) }, "\t"), chan)
        end
      end)
      return
    end
  end
end)

-------------------------------------------------------------------------------
-- Módulo: Enfriamientos de banda (ventanita)
-------------------------------------------------------------------------------
local M = P:Module({
  key = "cd", name = "Enfriamientos de banda", group = "combate", order = 10,
  icon = "Interface\\Icons\\Spell_Nature_Reincarnation",
  desc = "Resurrecciones, heroísmo, defensivos y externos de toda la banda en una ventanita.",
  defaults = { spells = {}, onlyReady = false, hideSolo = true, groups = { rez = true, burst = true, def = true, ext = true, mana = true, util = false },
               mode = "players", soulstones = true, bresCount = true, showDead = true },
})
local function mdb() return P.db.cd end
function M:SpellOn(id) local v = mdb().spells[id]; if v ~= nil then return v end; return mdb().groups[D.CD[id][4]] end

local panel
-- piedras de alma puestas (idea de Nova): quién la lleva y cuánto le queda
local SSNAME
local function Soulstones()
  SSNAME = SSNAME or GetSpellInfo(47883)
  local out = {}
  P:ForGroup(function(unit, name, class)
    for i = 1, 40 do
      local n, _, icon, _, _, _, exp, caster = UnitBuff(unit, i)
      if not n then break end
      if n == SSNAME then out[#out + 1] = { name = name, class = class, icon = icon, left = exp and exp > 0 and (exp - GetTime()) or nil, from = caster and UnitName(caster) } end
    end
  end)
  return out
end
M.Soulstones = Soulstones
-- resurrecciones en combate listas (Renacer + Reencarnación no cuenta: es propia)
local BREZ = { [48477] = true, [20484] = true }
function M:BrezReady()
  local n = 0
  P:ForGroup(function(unit, name, class, _, online)
    if online and not UnitIsDeadOrGhost(unit) then
      for id in pairs(BREZ) do local base = canon(id); if D.CD[base] and CD:Has(unit, name, class, base) and CD:Remaining(name, base) == 0 then n = n + 1 end end
    end
  end)
  return n
end

local function Lines()
  local lines = {}
  local roster = {}
  local showDead = mdb().showDead
  P:ForGroup(function(unit, name, class, _, online)
    if showDead or (online and not UnitIsDeadOrGhost(unit)) then roster[#roster + 1] = { unit = unit, name = name, class = class, online = online } end
  end)
  if mdb().soulstones then
    local ss = Soulstones()
    if #ss > 0 then
      lines[#lines + 1] = { "Piedras de alma puestas", header = true }
      for _, x in ipairs(ss) do
        local cr, cg, cb = UI.ClassRGB(x.class)
        lines[#lines + 1] = { x.name, x.left and UI.Clock(x.left) or "", cr, cg, cb, icon = x.icon, tip = { "Piedra de alma", x.name, x.from and ("De " .. x.from) or nil } }
      end
    end
  end
  if mdb().mode == "count" then
    for _, g in ipairs(D.CD_GROUPS) do
      local block = {}
      for id, info in pairs(D.CD) do
        if info[4] == g[1] and M:SpellOn(id) then
          local total, ready, soon, who = 0, 0, nil, {}
          for _, r in ipairs(roster) do
            if CD:Has(r.unit, r.name, r.class, id) then
              total = total + 1
              local rem = CD:Remaining(r.name, id)
              local ok = rem == 0 and r.online and not UnitIsDeadOrGhost(r.unit)
              if ok then ready = ready + 1 elseif rem > 0 then soon = math.min(soon or rem, rem) end
              who[#who + 1] = r.name .. ": " .. (ok and "listo" or (rem > 0 and UI.Clock(rem)) or (not r.online and "desconectado") or "muerto")
            end
          end
          if total > 0 and not (mdb().onlyReady and ready == 0) then
            local name, _, icon = GetSpellInfo(id)
            local col = ready > 0 and { 0.36, 0.86, 0.46 } or { 1, 0.4, 0.4 }
            table.insert(who, 1, name); table.insert(who, 2, "Clic: anunciar quién lo tiene listo.")
            block[#block + 1] = { name, ("%d/%d"):format(ready, total) .. (ready == 0 and soon and (" · " .. UI.Clock(soon)) or ""), col[1], col[2], col[3], icon = icon, tip = who,
              click = function()
                local r = {}
                for _, x in ipairs(roster) do if CD:Has(x.unit, x.name, x.class, id) and CD:Remaining(x.name, id) == 0 and x.online and not UnitIsDeadOrGhost(x.unit) then r[#r + 1] = x.name end end
                P:Say(("%s listo: %s"):format(GetSpellLink(id) or name, #r > 0 and table.concat(r, ", ") or "nadie"), "GROUP")
              end }
          end
        end
      end
      if #block > 0 then
        table.sort(block, function(a, b) return a[1] < b[1] end)
        lines[#lines + 1] = { g[2], header = true }
        for _, l in ipairs(block) do lines[#lines + 1] = l end
      end
    end
    return lines
  end
  for _, g in ipairs(D.CD_GROUPS) do
    local block = {}
    for id, info in pairs(D.CD) do
      if info[4] == g[1] and M:SpellOn(id) then
        for _, r in ipairs(roster) do
          if CD:Has(r.unit, r.name, r.class, id) then
            local rem = CD:Remaining(r.name, id)
            if not (mdb().onlyReady and rem > 0) then
              local dead = UnitIsDeadOrGhost(r.unit)
              local cr, cg, cb = UI.ClassRGB(r.class)
              local name, _, icon = GetSpellInfo(id)
              local right
              if not r.online then right = "|cff666666desconectado|r"
              elseif dead then right = "|cffff6666muerto|r"
              elseif rem > 0 then right = UI.Clock(rem)
              else right = "|cff5cdb75listo|r" end
              block[#block + 1] = { r.name, right, cr, cg, cb, icon = icon, value = rem > 0 and (1 - rem / info[2]) or nil, rem = rem,
                tip = { name, r.name, rem > 0 and ("Vuelve en " .. UI.Clock(rem)) or "Listo", "Clic: avisar en banda. Clic derecho: susurrar para pedirlo." },
                click = function(btn)
                  if btn == "RightButton" then SendChatMessage(("Pathwatch > ¿Puedes usar %s?"):format(GetSpellLink(id) or name), "WHISPER", nil, r.name)
                  else P:Say(("%s de %s: %s"):format(GetSpellLink(id) or name, r.name, rem > 0 and ("vuelve en " .. UI.Clock(rem)) or "listo"), "GROUP") end
                end }
            end
          end
        end
      end
    end
    if #block > 0 then
      table.sort(block, function(a, b) if (a.rem > 0) ~= (b.rem > 0) then return a.rem == 0 end return a[1] < b[1] end)
      lines[#lines + 1] = { g[2], header = true }
      for _, l in ipairs(block) do lines[#lines + 1] = l end
    end
  end
  return lines
end

function M:Panel()
  if panel then return panel end
  panel = UI.Floating("cd", { title = "Enfriamientos", icon = "Interface\\Icons\\Spell_Nature_Reincarnation", width = 220, maxRows = 24,
    point = { "LEFT", "LEFT", 30, 120 }, empty = "Nadie con enfriamientos a la vista.",
    menu = function(_, items)
      items[#items + 1] = { text = "Solo los listos", checked = mdb().onlyReady, func = function() mdb().onlyReady = not mdb().onlyReady end }
      items[#items + 1] = { text = "Recuento por hechizo", checked = mdb().mode == "count", func = function() mdb().mode = mdb().mode == "count" and "players" or "count" end }
      items[#items + 1] = { text = "Piedras de alma puestas", checked = mdb().soulstones, func = function() mdb().soulstones = not mdb().soulstones end }
      items[#items + 1] = { text = "Muertos y desconectados", checked = mdb().showDead, func = function() mdb().showDead = not mdb().showDead end }
      items[#items + 1] = { text = "Ajustes...", func = function() P.Hub:Open("cd") end }
    end })
  function panel:Refresh()
    self:SetLines(Lines())
    if self.head and self.head.right then self.head.right:SetText(mdb().bresCount and ("|T%s:0|t %d"):format(select(3, GetSpellInfo(48477)) or "", M:BrezReady()) or "") end
  end
  return panel
end

function M.enable()
  local p = M:Panel()
  if p.d.shown then p:Open() end
  M.ticker = M.ticker or P:Every(0.5, function()
    if not P:Active("cd") then return end
    local pp = M:Panel()
    if mdb().hideSolo and not P:InGroup() then if pp:IsShown() then pp:Hide() end return end
    if pp.d.shown and not pp:IsShown() then pp:Show() end
    if pp:IsShown() then pp:Refresh() end
  end)
end
function M.disable() if panel then panel:Hide() end end
P:Slash({ "cd" }, "muestra u oculta la ventanita de enfriamientos", function() M:Panel():Toggle() end)

function M.build(page)
  local top = UI.Card(page, "Ventanita", "Interface\\Icons\\Spell_Nature_Reincarnation")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(176)
  local b = UI.Button(top, "Mostrar u ocultar", 160, 28, "primary", function() M:Panel():Toggle() end); b:SetPoint("TOPLEFT", 16, -46)
  local t1 = UI.Toggle(top, "Solo los listos", nil, function() return mdb().onlyReady end, function(v) mdb().onlyReady = v end)
  t1:SetPoint("TOPLEFT", 200, -46); t1:SetWidth(240)
  local t2 = UI.Toggle(top, "Ocultar si voy solo", nil, function() return mdb().hideSolo end, function(v) mdb().hideSolo = v end)
  t2:SetPoint("TOPLEFT", 470, -46); t2:SetWidth(240)
  local t3 = UI.Toggle(top, "Piedras de alma puestas", nil, function() return mdb().soulstones end, function(v) mdb().soulstones = v end)
  t3:SetPoint("TOPLEFT", 200, -76); t3:SetWidth(240)
  local t4 = UI.Toggle(top, "Muertos y desconectados", nil, function() return mdb().showDead end, function(v) mdb().showDead = v end)
  t4:SetPoint("TOPLEFT", 470, -76); t4:SetWidth(240)
  local t5 = UI.Toggle(top, "Renaceres listos en el título", nil, function() return mdb().bresCount end, function(v) mdb().bresCount = v end)
  t5:SetPoint("TOPLEFT", 200, -106); t5:SetWidth(260)
  local lm = UI.Label(top, "Vista"); lm:SetPoint("TOPLEFT", 16, -86)
  local cm = UI.Choice(top, 160, { { "players", "Un jugador por línea" }, { "count", "Recuento por hechizo" } }, function() return mdb().mode end, function(v) mdb().mode = v end)
  cm:SetPoint("TOPLEFT", 16, -100)
  page.top = { t1, t2, t3, t4, t5, cm }
  local tx = UI.Text(top, 10, C.dim); tx:SetPoint("BOTTOMLEFT", 16, 12); tx:SetPoint("RIGHT", -16, 0)
  tx:SetText("Los hechizos de talento aparecen cuando se usan o cuando el jugador lleva Pathwatch (lo comparte solo).")

  local list = UI.Card(page, "Hechizos", "Interface\\Icons\\INV_Misc_Book_11")
  list:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -14); list:SetPoint("BOTTOMRIGHT")
  local sf, child = UI.Scroll(list)
  sf:SetPoint("TOPLEFT", 16, -44); sf:SetPoint("BOTTOMRIGHT", -20, 14)
  page.rows = {}
  local y = 0
  for _, g in ipairs(D.CD_GROUPS) do
    local h = UI.Toggle(child, g[2], "Todo el grupo", function() return mdb().groups[g[1]] end, function(v) mdb().groups[g[1]] = v; M.show(page) end)
    h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("RIGHT", -10, 0); h.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    page.rows[#page.rows + 1] = h
    y = y + 44
    local ids = {}
    for id, info in pairs(D.CD) do if info[4] == g[1] then ids[#ids + 1] = id end end
    table.sort(ids, function(a, b) return (GetSpellInfo(a) or "") < (GetSpellInfo(b) or "") end)
    for _, id in ipairs(ids) do
      local name, _, icon = GetSpellInfo(id)
      local info = D.CD[id]
      local r = UI.Toggle(child, ("|T%s:16:16:0:0|t  %s  |cff8c99a8%s · %s%s|r"):format(icon or "", name or id, LOCALIZED_CLASS_NAMES_MALE[info[1]] or info[1], UI.Clock(info[2]), info[3] and " · talento" or ""),
        nil, function() return M:SpellOn(id) end, function(v) mdb().spells[id] = v end)
      r:SetPoint("TOPLEFT", 20, -y); r:SetPoint("RIGHT", -10, 0)
      page.rows[#page.rows + 1] = r
      y = y + 30
    end
    y = y + 8
  end
  sf:SetContentHeight(y)
end
function M.show(page) for _, r in ipairs(page.rows or {}) do r:Refresh() end; for _, r in ipairs(page.top or {}) do r:Refresh() end end
function M.status()
  local n = 0
  for name, t in pairs(CD.ready) do for _, v in pairs(t) do if v > GetTime() then n = n + 1 end end end
  return n .. " en enfriamiento"
end

-------------------------------------------------------------------------------
-- Módulo: Turnos (órdenes de hechizos)
-------------------------------------------------------------------------------
local T = P:Module({
  key = "turnos", name = "Turnos de hechizos", group = "combate", order = 20,
  icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
  desc = "Orden de quién usa cada hechizo (renaceres, manos, himnos...) y rotación de interrupciones. Avanza solo y avisa al siguiente.",
  defaults = { orders = {}, sel = 1 },
})
local function tdb() return P.db.turnos end
local tpanels = {}

-- (3.0.0) Turno especial «Interrupciones»: cualquier corte de cualquier clase (la rotación de interrupciones de
-- Wargames Raid Tools, fundida aquí). Su hechizo es KICK; cada corte usado avanza el turno.
local KICK = -1
local KICKS = { [1766] = 10, [6552] = 10, [72] = 12, [47528] = 10, [57994] = 6, [2139] = 24, [15487] = 45, [47476] = 120,
                [34490] = 20, [31935] = 30, [16979] = 15, [49802] = 10, [19647] = 24 }
local kickByName, kickReady = nil, {}
local function KickNames()
  if not kickByName then kickByName = {}; for id, cd in pairs(KICKS) do local n = GetSpellInfo(id); if n then kickByName[n] = cd end end end
  return kickByName
end
local function SpellName(spell) if spell == KICK then return "Interrupciones" end return GetSpellInfo(spell) or "?" end
local function SpellIcon(spell) if spell == KICK then return "Interface\\Icons\\Ability_Kick" end return select(3, GetSpellInfo(spell)) end
local function SpellLink(spell) if spell == KICK then return "interrumpir" end return GetSpellLink(spell) or GetSpellInfo(spell) end
local function Remaining(name, spell)
  if spell == KICK then local t = kickReady[name]; return t and math.max(0, t.at - GetTime()) or 0 end
  return CD:Remaining(name, spell)
end
local function MaxCD(name, spell)
  if spell == KICK then local t = kickReady[name]; return t and t.cd or 10 end
  return D.CD[spell] and D.CD[spell][2] or 60
end
local function OrderTitle(o) return SpellName(o.spell) .. (o.label and o.label ~= "" and (" · " .. o.label) or "") end

--- Siguiente de la lista listo y vivo a partir del índice actual.
local function NextIndex(o, from)
  local n = #o.names
  if n == 0 then return nil end
  for k = 0, n - 1 do
    local i = ((from - 1 + k) % n) + 1
    local name = o.names[i]
    local u = P:UnitByName(name)
    if Remaining(name, o.spell) <= 0 and (not u or not UnitIsDeadOrGhost(u)) then return i end
  end
  return from
end

function T:Panel(i)
  local o = tdb().orders[i]
  if not o then return end
  local key = "turno" .. i
  local p = tpanels[key]
  if not p then
    p = UI.Floating(key, { title = OrderTitle(o), icon = SpellIcon(o.spell), width = 190, maxRows = 12, point = { "LEFT", "LEFT", 280, 120 - i * 30 },
      onHide = function() local x = tdb().orders[i]; if x then x.shown = false end end,
      menu = function(_, items)
        items[#items + 1] = { text = "Avisar al siguiente", func = function() T:CallNext(i) end }
        items[#items + 1] = { text = "Volver al primero", func = function() o.idx = 1 end }
        items[#items + 1] = { text = "Mandar a la banda", func = function() T:Broadcast(i) end }
      end })
    tpanels[key] = p
  end
  function p:Refresh()
    local oo = tdb().orders[i]
    if not oo then self:Hide() return end
    self:SetTitle(OrderTitle(oo))
    local lines = {}
    local nx = NextIndex(oo, oo.idx or 1)
    for k, name in ipairs(oo.names) do
      local rem = Remaining(name, oo.spell)
      local u = P:UnitByName(name)
      local cr, cg, cb = UI.ClassRGB(u and select(2, UnitClass(u)))
      local right = (u and UnitIsDeadOrGhost(u)) and "|cffff6666muerto|r" or (rem > 0 and UI.Clock(rem) or (k == nx and "|cff40dcc8SIGUIENTE|r" or "listo"))
      lines[#lines + 1] = { k .. ". " .. name, right, cr, cg, cb, value = rem > 0 and (1 - rem / MaxCD(name, oo.spell)) or (k == nx and 1 or nil),
        click = function(btn) if btn == "RightButton" then oo.idx = k end end, tip = { name, "Clic derecho: que sea el siguiente." } }
    end
    self:SetLines(lines)
  end
  return p
end

function T:CallNext(i)
  local o = tdb().orders[i]
  if not o or #o.names == 0 then return end
  local nx = NextIndex(o, o.idx or 1)
  local name = o.names[nx]
  local link = SpellLink(o.spell)
  if o.announce then P:Say(("Siguiente %s: %s"):format(link, name), "GROUP") end
  if o.whisper and name ~= P.player then SendChatMessage(("Pathwatch > Te toca %s."):format(link), "WHISPER", nil, name) end
  if name == P.player then
    RaidNotice_AddMessage(RaidWarningFrame, o.spell == KICK and "¡Te toca interrumpir!" or ("Te toca " .. SpellName(o.spell)), ChatTypeInfo.RAID_WARNING)
    if o.spell == KICK then PlaySound("RaidWarning") end
  end
end

local function TurnUsed(name, spell)
  if not P:Active("turnos") then return end
  for i, o in ipairs(tdb().orders) do
    if o.spell == spell then
      for k, n in ipairs(o.names) do
        if n == name then
          o.idx = (k % #o.names) + 1
          if o.auto then T:CallNext(i) end
        end
      end
    end
  end
end
P:Listen("CD_USED", TurnUsed)
-- cortes de la banda (registro de combate)
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, src, sF, _, _, _, _, spell)
  if sub ~= "SPELL_CAST_SUCCESS" or not src or bit.band(sF or 0, GROUPMASK) == 0 or bit.band(sF or 0, 0x400) == 0 then return end
  local cd = KickNames()[spell or ""]
  if not cd then return end
  src = src:match("^[^%-]+")
  kickReady[src] = { at = GetTime() + cd, cd = cd }
  TurnUsed(src, KICK)
end)

-- compartir: el líder manda el orden a la banda
function T:Broadcast(i)
  local o = tdb().orders[i]
  if not o then return end
  P:Send("TO", P.Pack(o.spell, o.label or "", table.concat(o.names, ",")))
  P:Print("turno mandado a la banda.")
end
P.comm.TO = function(data, sender)
  if sender == P.player or not P:Active("turnos") then return end
  local spell, label, names = P.Unpack(data)
  spell = tonumber(spell)
  if not spell or (spell ~= KICK and not D.CD[spell]) then return end
  local list = {}
  for n in (names or ""):gmatch("[^,]+") do list[#list + 1] = n end
  for _, o in ipairs(tdb().orders) do
    if o.spell == spell and (o.label or "") == (label or "") then o.names = list; o.idx = 1; P.Hub:Refresh("turnos") return end
  end
  table.insert(tdb().orders, { spell = spell, label = label, names = list, idx = 1, announce = false, whisper = true, auto = true, shown = true })
  P:Print(("%s te mandó un turno de %s."):format(sender, SpellName(spell)))
  P.Hub:Refresh("turnos")
end

function T.enable()
  T.ticker = T.ticker or P:Every(0.5, function()
    if not P:Active("turnos") then for _, p in pairs(tpanels) do p:Hide() end return end
    for i, o in ipairs(tdb().orders) do
      local p = T:Panel(i)
      if o.shown and #o.names > 0 and P:InGroup() then if not p:IsShown() then p:Show() end p:Refresh() else p:Hide() end
    end
    for k, p in pairs(tpanels) do local idx = tonumber(k:match("%d+")); if not tdb().orders[idx] then p:Hide() end end
  end)
end
function T.disable() for _, p in pairs(tpanels) do p:Hide() end end

function T.build(page)
  local left = UI.Card(page, "Turnos", "Interface\\Icons\\Spell_Holy_SealOfSacrifice")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(280)
  local nb = UI.Button(left, "Nuevo turno", 120, 24, "primary", function()
    local items = { { text = "Elige el hechizo", title = true },
      { text = "|cff40dcc8Interrupciones (cualquier corte)|r", func = function()
        table.insert(tdb().orders, { spell = KICK, label = "", names = {}, idx = 1, announce = false, whisper = false, auto = true, shown = true })
        tdb().sel = #tdb().orders; T.show(page)
      end } }
    local ids = {}
    for id in pairs(D.CD) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return (GetSpellInfo(a) or "") < (GetSpellInfo(b) or "") end)
    for _, id in ipairs(ids) do
      items[#items + 1] = { text = GetSpellInfo(id) or tostring(id), func = function()
        table.insert(tdb().orders, { spell = id, label = "", names = {}, idx = 1, announce = false, whisper = true, auto = true, shown = true })
        tdb().sel = #tdb().orders; T.show(page)
      end }
    end
    UI.Menu():Open(nil, items)
  end)
  nb:SetPoint("TOPLEFT", 14, -42)
  page.list = UI.List(left, 36, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 8, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("LEFT", r.icon, "RIGHT", 8, 6); r.t:SetPoint("RIGHT", -8, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("LEFT", r.icon, "RIGHT", 8, -8)
    r:SetScript("OnClick", function(self) tdb().sel = self.index; T.show(page) end)
  end, function(r, o, i)
    r.icon:SetTexture(SpellIcon(o.spell))
    r.t:SetText(OrderTitle(o)); r.s:SetText(#o.names .. " jugadores")
    r:SetSelected(i == tdb().sel)
  end)
  page.list:SetPoint("TOPLEFT", 14, -76); page.list:SetPoint("BOTTOMRIGHT", -18, 14)
  page.list:SetEmpty("Sin turnos. Pulsa «Nuevo turno».")

  local ed = UI.Card(page, "Orden", "Interface\\Icons\\INV_Misc_Note_02")
  ed:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 0); ed:SetPoint("BOTTOMRIGHT")
  page.ed = ed
  ed.label = UI.Field(ed, "Etiqueta (por ejemplo «fase 2»)", 220); ed.label:SetPoint("TOPLEFT", 16, -62)
  ed.label.onCommit = function(e) local o = tdb().orders[tdb().sel]; if o then o.label = e:GetText() or ""; T.show(page) end end
  ed.names = UI.List(ed, 28, function(r)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 12, 0)
    r.up = UI.Button(r, "^", 22, 20, "flat", function(b) local o = tdb().orders[tdb().sel]; local i = b:GetParent().index; if i > 1 then o.names[i], o.names[i - 1] = o.names[i - 1], o.names[i]; T.show(page) end end)
    r.dn = UI.Button(r, "v", 22, 20, "flat", function(b) local o = tdb().orders[tdb().sel]; local i = b:GetParent().index; if i < #o.names then o.names[i], o.names[i + 1] = o.names[i + 1], o.names[i]; T.show(page) end end)
    r.x = UI.Button(r, "x", 22, 20, "flat", function(b) local o = tdb().orders[tdb().sel]; table.remove(o.names, b:GetParent().index); T.show(page) end)
    r.x:SetPoint("RIGHT", -4, 0); r.dn:SetPoint("RIGHT", r.x, "LEFT", -2, 0); r.up:SetPoint("RIGHT", r.dn, "LEFT", -2, 0)
  end, function(r, name, i) r.n:SetText(i .. ".  " .. P:ColorName(name)) end)
  ed.names:SetPoint("TOPLEFT", 16, -100); ed.names:SetPoint("BOTTOMRIGHT", ed, "BOTTOM", -10, 56)
  ed.names:SetEmpty("Añade jugadores con los botones.")
  local ab = UI.ButtonRow(ed, {
    { "Añadir de la banda", "ghost", function()
      local o = tdb().orders[tdb().sel]; if not o then return end
      local items = { { text = "Quien puede usarlo", title = true } }
      P:ForGroup(function(unit, name, class)
        if o.spell == KICK or D.CD[o.spell][1] == class then items[#items + 1] = { text = P:ColorName(name, class), func = function() table.insert(o.names, name); T.show(page) end } end
      end)
      UI.Menu():Open(nil, items)
    end },
    { "Escribir nombre", "ghost", function() local o = tdb().orders[tdb().sel]; if o then UI.Prompt("Nombre:", "", function(t) if t ~= "" then table.insert(o.names, t); T.show(page) end end) end end },
  }, 24)
  ab[1]:SetPoint("BOTTOMLEFT", 16, 16)
  local opts = CreateFrame("Frame", nil, ed); opts:SetPoint("TOPLEFT", ed, "TOP", 10, -54); opts:SetPoint("BOTTOMRIGHT", -16, 16)
  page.opts = {}
  local y = 0
  for _, o in ipairs({
    { "Mostrar en pantalla", nil, "shown" },
    { "Avanzar y avisar solo", "Cuando el de turno lo usa, avisa al siguiente.", "auto" },
    { "Susurrar al siguiente", nil, "whisper" },
    { "Anunciar en banda", nil, "announce" },
  }) do
    local t = UI.Toggle(opts, o[1], o[2], function() local x = tdb().orders[tdb().sel]; return x and x[o[3]] end, function(v) local x = tdb().orders[tdb().sel]; if x then x[o[3]] = v end end)
    t:SetPoint("TOPLEFT", 0, -y); t:SetPoint("RIGHT"); y = y + t:GetHeight() + 8
    page.opts[#page.opts + 1] = t
  end
  local ob = UI.ButtonRow(opts, {
    { "Avisar al siguiente", "primary", function() T:CallNext(tdb().sel) end },
    { "Mandar a la banda", "ghost", function() T:Broadcast(tdb().sel) end, { "Mandar a la banda", "Los que llevan Pathwatch reciben este turno." } },
  }, 26)
  ob[1]:SetPoint("TOPLEFT", 0, -y - 8)
  local del = UI.Button(opts, "Borrar turno", 120, 24, "danger", function()
    UI.Confirm("¿Borrar este turno?", function() table.remove(tdb().orders, tdb().sel); tdb().sel = 1; T.show(page) end)
  end)
  del:SetPoint("BOTTOMRIGHT")
end
function T.show(page)
  local list = tdb().orders
  if tdb().sel > #list then tdb().sel = math.max(1, #list) end
  page.list:SetData(list)
  local o = list[tdb().sel]
  UI.Shown(page.ed, o ~= nil)
  if not o then return end
  page.ed.title:SetText("Orden de " .. SpellName(o.spell))
  if not page.ed.label:HasFocus() then page.ed.label:SetText(o.label or "") end
  page.ed.names:SetData(o.names)
  for _, t in ipairs(page.opts) do t:Refresh() end
end
function T.status() return #tdb().orders .. " turnos" end

-- (3.0.0) La rotación de interrupciones de Wargames Raid Tools se trae como turno «Interrupciones» (una vez),
-- y se sigue entendiendo el mensaje «IR» de quien aún lleve WRT.
P:OnLogin(function()
  local W = ns.WRT
  local u = W and W.db and W.db.utils
  if u and not u.migradoTurnos then
    u.migradoTurnos = true
    local names = {}
    for n in (u.kickers or ""):gmatch("[^,%s]+") do names[#names + 1] = n end
    if #names > 0 then
      table.insert(tdb().orders, { spell = KICK, label = "", names = names, idx = 1, announce = false, whisper = false, auto = true, shown = u.kickOn and true or false })
    end
  end
  if W and W.comm then
    W.comm.IR = function(data, sender)
      sender = sender and sender:match("^[^%-]+")
      if not P:Active("turnos") or sender == P.player then return end
      local list = {}
      for n in (data or ""):gmatch("[^,%s]+") do list[#list + 1] = n end
      for _, o in ipairs(tdb().orders) do if o.spell == KICK then o.names = list; o.idx = 1; P.Hub:Refresh("turnos") return end end
      table.insert(tdb().orders, { spell = KICK, label = "", names = list, idx = 1, announce = false, whisper = false, auto = true, shown = true })
      P:Print(sender .. " ha compartido la rotación de interrupciones.")
    end
  end
end)
