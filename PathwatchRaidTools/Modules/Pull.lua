--[[ Pathwatch Raid Tools - Modules/Pull.lua
     Quién tiró y cronómetro. Une las ideas de PullTracker (Crok), del Pull Tracker de Invisus y del cronómetro de
     Kader's Raid Utilities, con código propio:
       · primer ataque de un jugador o mascota al jefe, el jefe que ataca primero o el pull por cercanía,
         y el grito del jefe como respaldo;
       · no cuentan bufos, Redirección, Secretos del oficio ni rituales (lista editable);
       · compara con la cuenta atrás de DBM, la tuya o la de otro (también la que llega por la banda);
       · canal para el aviso en directo y otro para los informes; historial de 50 con zona y dificultad;
       · mejora: tabla de «tirones antes de tiempo» por jugador y aviso en pantalla si tiras tú antes. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

local TYPE_PLAYER, TYPE_PET, TYPE_GUARDIAN = 0x400, 0x1000, 0x2000
local GROUPMASK = 0x7

-- Más PNJ que cuentan como jefe para el pull (variantes, Campeones de facción, bestias, Valithria...)
local EXTRA = {
  36789, 39166, 40146, 34796, 35144, 34799, 34797,
  34441, 34444, 34445, 34447, 34448, 34449, 34450, 34451, 34453, 34454, 34455, 34456, 34458, 34459, 34460, 34461,
  34463, 34465, 34466, 34467, 34468, 34469, 34470, 34471, 34472, 34473, 34474, 34475,
}
local IS_BOSS = {}
for npc in pairs(D.NPC) do IS_BOSS[npc] = true end
for _, npc in ipairs(EXTRA) do IS_BOSS[npc] = true end

-- Hechizos que no son un pull (se preparan antes): bufos, transferencias de amenaza, rituales...
local IGNORE = {
  53338, 57934, 57933, 34477, 35079, 48934, 48938, 25898, 48932, 20217, 48469, 48470, 42995, 43002, 48161, 48162, 48073,
  48074, 43015, 43017, 47440, 47436, 25899, 20911, 53601, 54646, 10060, 29166, 2825, 32182, 29893, 58887, 43987, 58659,
  698, 818, 73816, 73822, 73762, 73818, 73828,
}
local IGNORE_ID = {}
for _, id in ipairs(IGNORE) do IGNORE_ID[id] = true end

-- Gritos de inicio de combate (respaldo si el registro de combate no lo pilla). Trozos en español e inglés.
local ENGAGE = {
  { "La Plaga inundará este mundo", "The Scourge will wash over this world" },
  { "porque estáis entre los pocos", "because you are among the few gifted with true vision" },
  { "¡Gnomo insignificante!", "Trifling gnome!" },
  { "al borde de la aniquilación", "teeters on the brink of annihilation" },
  { "Este lugar será vuestra tumba", "This place will serve as your tomb" },
}

local Q = P:Module({
  key = "pull", name = "Quién tiró y cronómetro", group = "combate", order = 40,
  icon = "Interface\\Icons\\Ability_Hunter_Pet_Bear",
  desc = "Quién empezó el combate con el jefe, cuánto antes de la cuenta atrás, historial y cronómetro.",
  defaults = { liveChan = "GROUP", reportChan = "SELF", onlyLeader = false, onlyGroup = true, yell = true, timer = true,
               maxHistory = 50, history = {}, early = {}, ignoreExtra = "" },
})
local function qdb() return P.db.pull end
local watch = { done = false }
-- el historial de la 1.0.0 solo guardaba texto: se descarta
P:OnLoad(function()
  local h = qdb().history
  for i = #h, 1, -1 do if not h[i].puller then table.remove(h, i) end end
end)
local pullTimer = { endAt = nil, from = nil }

-------------------------------------------------------------------------------
-- Cuenta atrás de pull: la de DBM (aviso propio o de la banda) y la nuestra
-------------------------------------------------------------------------------
local function StartTimer(sec, from)
  sec = tonumber(sec)
  if not sec or sec <= 0 or sec > 120 then return end
  pullTimer.endAt, pullTimer.from = GetTime() + sec, from
end
P:Listen("PULL_TIMER", function(sec) StartTimer(sec, "DBM") end)
P:On("CHAT_MSG_ADDON", function(prefix, msg, _, sender)
  if prefix == "DBMv4-PT" or prefix == "D4" then
    local t = tonumber((msg or ""):match("^([%d%.]+)"))
    if t then StartTimer(t, sender) end
  elseif prefix == "DBMv4-Pizza" then
    local t, text = (msg or ""):match("^([%d%.]+)\t([^\t]*)")
    if t and text and (text:lower():find("pull", 1, true) or text:lower():find("iniciando", 1, true)) then StartTimer(t, sender) end
  end
end)
-- nuestra propia cuenta atrás (P:Pull sin DBM)
local basePull = P.Pull
function P:Pull(sec)
  StartTimer(tonumber(sec) or 10, P.player)
  return basePull(self, sec)
end

-------------------------------------------------------------------------------
-- Detección
-------------------------------------------------------------------------------
local function Ignored(spellId)
  if spellId and IGNORE_ID[spellId] then return true end
  local extra = qdb().ignoreExtra
  if spellId and extra ~= "" then
    for id in extra:gmatch("%d+") do if tonumber(id) == spellId then return true end end
  end
  return false
end

local function IsPlayerOrPet(flags)
  return bit.band(flags or 0, GROUPMASK) > 0 and bit.band(flags or 0, TYPE_PLAYER + TYPE_PET + TYPE_GUARDIAN) > 0
end

local function Record(puller, boss, reason, spellId, spellName)
  watch.done = true
  local d = qdb()
  local now = GetTime()
  local early
  if pullTimer.endAt and math.abs(now - pullTimer.endAt) < 30 then early = pullTimer.endAt - now end   -- >0: antes de tiempo
  local zone, _, size, heroic = P:InstanceInfo()
  local e = { t = time(), puller = puller or "?", boss = boss or "Jefe", reason = reason, spell = spellName, spellId = spellId,
              early = early, from = pullTimer.from, zone = zone, size = size, heroic = heroic }
  table.insert(d.history, 1, e)
  while #d.history > (d.maxHistory or 50) do table.remove(d.history) end
  if early and early > 0.5 then
    d.early[e.puller] = (d.early[e.puller] or 0) + 1
    if e.puller == P.player then P:Alert(("Has tirado %.1f s antes de tiempo"):format(early), C.bad, P.SOUND_ALERT) end
  end
  pullTimer.endAt = nil
  local msg = Q:Line(e)
  P:Log("Interface\\Icons\\Ability_Hunter_Pet_Bear", msg)
  if not d.onlyLeader or P:IsPromoted() then P:Say("Pull: " .. msg, d.liveChan) end
  if not P.Bosses.dbm and not P.Bosses.inBoss then P.Bosses.inBoss = true; P:Fire("BOSS_PULL", boss) end
  P.Hub:Refresh("pull")
end

function Q:Line(e, n)
  local s = ("%s%s » %s (%s%s)"):format(n and (n .. ". ") or "", e.puller, e.boss, e.reason or "", e.spell and (": " .. e.spell) or "")
  if e.early then
    if e.early > 0.5 then s = s .. (" · %.1f s ANTES de la cuenta atrás"):format(e.early)
    elseif e.early < -0.5 then s = s .. (" · %.1f s después"):format(-e.early)
    else s = s .. " · a tiempo" end
  end
  return s
end

P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName)
  if watch.done or not P:Active("pull") then return end
  if qdb().onlyGroup and not P:InGroup() then return end
  local swing = sub == "SWING_DAMAGE" or sub == "SWING_MISSED"
  if not (swing or sub:find("_DAMAGE$") or sub:find("_MISSED$") or sub == "SPELL_CAST_SUCCESS" or sub == "SPELL_CAST_START" or sub == "SPELL_AURA_APPLIED") then return end
  if swing then spellId, spellName = nil, nil end
  if Ignored(spellId) then return end
  local srcNpc, dstNpc = P.NpcID(srcGUID), P.NpcID(dstGUID)
  if dstNpc and IS_BOSS[dstNpc] and IsPlayerOrPet(srcFlags) then
    if sub == "SPELL_AURA_APPLIED" then return end   -- un aura puesta al jefe no basta (marcas, etc.)
    Record(srcName, dstName, "primer ataque", spellId, spellName)
  elseif srcNpc and IS_BOSS[srcNpc] and IsPlayerOrPet(dstFlags) then
    Record(dstName, srcName, swing and "por cercanía" or "el jefe atacó primero", spellId, spellName)
  end
end)
P:On("CHAT_MSG_MONSTER_YELL", function(msg, sender)
  if watch.done or not P:Active("pull") or not qdb().yell then return end
  for _, pair in ipairs(ENGAGE) do
    for _, frag in ipairs(pair) do
      if msg:find(frag, 1, true) then
        -- el grito llega a veces antes del primer golpe: se espera un poco por si el registro lo pilla
        P:After(1.5, function() if not watch.done and InCombatLockdown() then Record(sender, sender, "grito del jefe") end end)
        return
      end
    end
  end
end)
P:On("PLAYER_REGEN_ENABLED", function() P:After(3, function() if not InCombatLockdown() then watch.done = false end end) end)
P:On("ZONE_CHANGED_NEW_AREA", function() watch.done = false; pullTimer.endAt = nil end)

function Q:Report(n)
  local h = qdb().history
  if #h == 0 then P:Print("no hay pulls registrados.") return end
  n = math.min(n or 5, #h)
  for i = 1, n do P:Say(Q:Line(h[i], i), qdb().reportChan) end
end
P:Slash({ "pulls" }, "[número]  informa de los últimos pulls", function(r) Q:Report(tonumber(r) or 5) end)

-------------------------------------------------------------------------------
-- Cronómetro de combate
-------------------------------------------------------------------------------
local timerFrame
local function TimerFrame()
  if timerFrame then return timerFrame end
  local f = UI.Floating("cronometro", { title = "Combate", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", width = 150, maxRows = 2, point = { "TOP", "TOP", 0, -140 } })
  f.big = UI.Text(f, 22, C.text, "OUTLINE", nil, UI.NUM); f.big:SetPoint("TOP", 0, -26)
  f.last = UI.Text(f, 10, C.dim, "OUTLINE"); f.last:SetPoint("TOP", f.big, "BOTTOM", 0, -2)
  f:SetHeight(70)
  function f:Refresh()
    self:SetHeight(70); self.empty:Hide()
    local start = watch.combatStart
    if not start and pullTimer.endAt and pullTimer.endAt > GetTime() then
      self.big:SetText(("-%.1f"):format(pullTimer.endAt - GetTime())); self.big:SetTextColor(C.warn[1], C.warn[2], C.warn[3])
    else
      self.big:SetText(start and UI.Clock(GetTime() - start) or "0s")
      self.big:SetTextColor(start and C.accent[1] or C.dim[1], start and C.accent[2] or C.dim[2], start and C.accent[3] or C.dim[3])
    end
    self.last:SetText(watch.lastLen and ("último: " .. UI.Clock(watch.lastLen)) or "")
  end
  timerFrame = f
  return f
end
P:On("PLAYER_REGEN_DISABLED", function() watch.combatStart = GetTime() end)
P:On("PLAYER_REGEN_ENABLED", function()
  if watch.combatStart then watch.lastLen = GetTime() - watch.combatStart end
  watch.combatStart = nil
end)
P:Listen("BOSS_KILL", function(name)
  P:After(1, function() if watch.lastLen then P:Log("Interface\\Icons\\INV_Misc_PocketWatch_01", ("%s en %s"):format(name, UI.Clock(watch.lastLen))) end end)
end)

function Q.enable()
  local f = TimerFrame()
  if f.d.shown then f:Open() end
  Q.ticker = Q.ticker or P:Every(0.1, function() if timerFrame and timerFrame:IsShown() then timerFrame:Refresh() end end)
end
function Q.disable() if timerFrame then timerFrame:Hide() end end
P:Slash({ "cronometro" }, "muestra u oculta el cronómetro de combate", function() TimerFrame():Toggle() end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
function Q.build(page)
  local d = qdb()
  local a = UI.Card(page, "Opciones", "Interface\\Icons\\INV_Misc_Gear_01")
  a:SetPoint("TOPLEFT"); a:SetPoint("BOTTOMLEFT"); a:SetWidth(330)
  local y = -48
  local function lab(t) local l = UI.Label(a, t); l:SetPoint("TOPLEFT", 16, y); y = y - 16 end
  lab("Aviso en directo")
  local c1 = UI.Choice(a, 220, UI.CHANNELS, function() return d.liveChan end, function(v) d.liveChan = v end); c1:SetPoint("TOPLEFT", 16, y); y = y - 38
  lab("Informes del historial")
  local c2 = UI.Choice(a, 220, UI.CHANNELS, function() return d.reportChan end, function(v) d.reportChan = v end); c2:SetPoint("TOPLEFT", 16, y); y = y - 40
  for _, o in ipairs({
    { "Solo avisar si soy líder o ayudante", nil, "onlyLeader" },
    { "Solo en grupo o banda", nil, "onlyGroup" },
    { "Usar el grito del jefe de respaldo", nil, "yell" },
  }) do
    local t = UI.Toggle(a, o[1], o[2], function() return d[o[3]] end, function(v) d[o[3]] = v end)
    t:SetPoint("TOPLEFT", 16, y); t:SetPoint("RIGHT", -16, 0); y = y - t:GetHeight() - 6
  end
  local ig = UI.Field(a, "Hechizos que no cuentan (ID, separados por comas)", 298); ig:SetPoint("TOPLEFT", 16, y - 18); ig:SetText(d.ignoreExtra)
  ig.onCommit = function(e) d.ignoreExtra = e:GetText() or "" end
  y = y - 58
  local b = UI.Button(a, "Mostrar u ocultar el cronómetro", 240, 28, "primary", function() TimerFrame():Toggle() end); b:SetPoint("TOPLEFT", 16, y)
  local tx = UI.Text(a, 10, C.dim); tx:SetPoint("BOTTOMLEFT", 16, 12); tx:SetPoint("RIGHT", -16, 0)
  tx:SetText("Bufos, Redirección, Secretos del oficio y rituales nunca cuentan como pull. El cronómetro enseña también la cuenta atrás.")

  local h = UI.Card(page, "Historial", "Interface\\Icons\\Ability_Hunter_Pet_Bear")
  h:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0); h:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 170)
  local hb = UI.ButtonRow(h, {
    { "Informar de 5", "primary", function() Q:Report(5) end },
    { "Informar del último", "ghost", function() Q:Report(1) end },
    { "Vaciar", "danger", function() UI.Confirm("¿Borrar el historial de pulls?", function() wipe(d.history); Q.show(page) end) end },
  }, 24)
  hb[1]:SetPoint("TOPRIGHT", h, "TOPRIGHT", -16 - hb[2]:GetWidth() - hb[3]:GetWidth() - 12, -10)
  page.hist = UI.List(h, 36, function(r)
    r.t = UI.Text(r, 11, C.text); r.t:SetPoint("TOPLEFT", 10, -5); r.t:SetPoint("RIGHT", -10, 0)
    r.w = UI.Text(r, 10, C.dim); r.w:SetPoint("BOTTOMLEFT", 10, 5); r.w:SetPoint("RIGHT", -10, 0)
    r:SetScript("OnClick", function(self) P:Say(Q:Line(self.data), d.reportChan) end)
  end, function(r, e)
    r.t:SetText(P:ColorName(e.puller) .. " » " .. e.boss .. "  |cff8c99a8" .. (e.reason or "") .. (e.spell and (": " .. e.spell) or "") .. "|r" ..
      (e.early and e.early > 0.5 and ("  |cffff6666%.1f s antes|r"):format(e.early) or ""))
    r.w:SetText(date("%d/%m %H:%M", e.t) .. "  ·  " .. (e.zone or "") .. (e.size and (" " .. e.size) or "") .. (e.heroic and " H" or "") ..
      (e.from and ("  ·  cuenta atrás de " .. e.from) or ""))
  end)
  page.hist:SetPoint("TOPLEFT", 16, -44); page.hist:SetPoint("BOTTOMRIGHT", -20, 12)
  page.hist:SetEmpty("Aún no hay pulls. Clic en uno para informar de él.")

  local e = UI.Card(page, "Tirones antes de tiempo", "Interface\\Icons\\Spell_Holy_BorrowedTime")
  e:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -14); e:SetPoint("BOTTOMRIGHT")
  local eb = UI.Button(e, "Poner a cero", 110, 22, "ghost", function() wipe(d.early); Q.show(page) end); eb:SetPoint("TOPRIGHT", -16, -10)
  page.early = UI.Text(e, 11, C.text); page.early:SetPoint("TOPLEFT", 16, -44); page.early:SetPoint("RIGHT", -16, 0)
end

function Q.show(page)
  page.hist:SetData(qdb().history)
  local t = {}
  for n, c in pairs(qdb().early) do t[#t + 1] = { n, c } end
  table.sort(t, function(a, b) return a[2] > b[2] end)
  local s = {}
  for i = 1, math.min(8, #t) do s[#s + 1] = P:ColorName(t[i][1]) .. " |cffff6666" .. t[i][2] .. "|r" end
  page.early:SetText(#s > 0 and table.concat(s, "    ") or "|cff8c99a8Nadie ha tirado antes de la cuenta atrás.|r")
end
function Q.status() local h = qdb().history[1]; return h and (h.puller .. " » " .. h.boss) or "Sin pulls" end
