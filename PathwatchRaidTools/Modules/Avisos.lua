--[[ Pathwatch Raid Tools - Modules/Avisos.lua
     · Tiempos de rol (idea de Invisus): cuenta atrás hasta el combate tras el diálogo de los jefes;
       ahora en español y en inglés, editable y con aviso a la banda.
     · Alertas de mecánicas (idea de Invisus, generalizada): suena y avisa en pantalla unos segundos antes
       de las mecánicas que elijas, leyendo los temporizadores de DBM (vale para cualquier jefe).
     · Ayudas de jefe (ideas de Invisus): Baliza de Escarcha de Sindragosa con posiciones y agarrados por las Val'kyr. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

-------------------------------------------------------------------------------
-- Texto grande en pantalla y barras de cuenta atrás (compartido)
-------------------------------------------------------------------------------
local alert
function P:Alert(text, color, sound)
  if not alert then
    alert = CreateFrame("Frame", nil, UIParent)
    alert:SetSize(800, 60); alert:SetPoint("CENTER", 0, 180); alert:SetFrameStrata("HIGH")
    alert.t = UI.Text(alert, 30, C.text, "THICKOUTLINE"); alert.t:SetPoint("CENTER"); alert.t:SetJustifyH("CENTER")
    alert:Hide()
    alert:SetScript("OnUpdate", function(self, el)
      self.left = self.left - el
      if self.left < 0.6 then self:SetAlpha(math.max(0, self.left / 0.6)) end
      if self.left <= 0 then self:Hide() end
    end)
  end
  color = color or C.accent
  alert.t:SetText(text); alert.t:SetTextColor(color[1], color[2], color[3])
  alert.left = 3; alert:SetAlpha(1); alert:Show()
  if sound then PlaySoundFile(sound) end
end
P.SOUND_ALERT = "Sound\\Interface\\RaidWarning.wav"
P.SOUND_TICK = "Sound\\Interface\\AlarmClockWarning3.wav"

local bars = {}
local barHolder
--- Barra de cuenta atrás en pantalla. Devuelve la barra (con :Cancel()).
function P:Countdown(label, seconds, icon, onTick)
  if not barHolder then
    barHolder = CreateFrame("Frame", "PathwatchRT_Barras", UIParent)
    barHolder:SetSize(260, 20); barHolder:SetPoint("TOP", 0, -220)
  end
  local b = CreateFrame("StatusBar", nil, barHolder)
  b:SetSize(260, 20); b:SetStatusBarTexture(P.MEDIA .. "Bar"); b:SetStatusBarColor(C.accent[1], C.accent[2], C.accent[3])
  b.bg = UI.Tex(b, "BACKGROUND", C.bg, 0.8); b.bg:SetAllPoints()
  b.edge = UI.Border(b, C.line)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(20, 20); b.icon:SetPoint("RIGHT", b, "LEFT", -2, 0); b.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_PocketWatch_01"); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.l = UI.Text(b, 11, C.text, "OUTLINE"); b.l:SetPoint("LEFT", 6, 0); b.l:SetText(label)
  b.r = UI.Text(b, 11, C.text, "OUTLINE"); b.r:SetPoint("RIGHT", -6, 0)
  b:SetMinMaxValues(0, seconds)
  b.endAt, b.total = GetTime() + seconds, seconds
  local last
  b:SetScript("OnUpdate", function(self)
    local rem = self.endAt - GetTime()
    if rem <= 0 then self:Cancel() return end
    self:SetValue(rem); self.r:SetText(("%.1f"):format(rem))
    local s = math.ceil(rem)
    if s ~= last then last = s; if onTick then onTick(s) end end
  end)
  function b:Cancel()
    self:Hide(); self:SetScript("OnUpdate", nil)
    for i, x in ipairs(bars) do if x == self then table.remove(bars, i) end end
    for i, x in ipairs(bars) do x:ClearAllPoints(); x:SetPoint("TOP", barHolder, "TOP", 11, -(i - 1) * 24) end
  end
  bars[#bars + 1] = b
  b:SetPoint("TOP", barHolder, "TOP", 11, -(#bars - 1) * 24)
  return b
end

-------------------------------------------------------------------------------
-- Tiempos de rol
-------------------------------------------------------------------------------
local RP = P:Module({
  key = "rol", name = "Tiempos de rol", group = "avisos", order = 20,
  icon = "Interface\\Icons\\INV_Misc_PocketWatch_02",
  desc = "Cuenta atrás hasta el combate tras el diálogo de los jefes (nave, Libramorte, Consejo, Rey Exánime...).",
  defaults = { custom = {}, off = {}, announce = false, sound = true },
})
local function rdb() return P.db.rol end
local function AllRP()
  local t = {}
  for _, r in ipairs(D.RP) do t[#t + 1] = r end
  for _, r in ipairs(rdb().custom) do t[#t + 1] = r end
  return t
end
local rpLast = 0
P:On("CHAT_MSG_MONSTER_YELL", function(msg)
  if not P:Active("rol") or GetTime() - rpLast < 15 then return end
  for _, r in ipairs(AllRP()) do
    if not rdb().off[r.name] then
      for _, y in ipairs(r.yells) do
        if y ~= "" and msg:find(y, 1, true) then
          rpLast = GetTime()
          P:Countdown(r.name, r.t, "Interface\\Icons\\INV_Misc_PocketWatch_02", function(s)
            if rdb().sound and s <= 3 and s > 0 then PlaySoundFile(P.SOUND_TICK) end
            if s == 5 then P:Alert(r.name .. " en 5", C.warn) end
          end)
          if rdb().announce and P:IsPromoted() then P:Say(("%s: combate en %d s"):format(r.name, r.t), "GROUP") end
          return
        end
      end
    end
  end
end)

function RP.build(page)
  local top = UI.Card(page, "Opciones", "Interface\\Icons\\INV_Misc_Gear_01")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(96)
  local t1 = UI.Toggle(top, "Sonido en los últimos segundos", nil, function() return rdb().sound end, function(v) rdb().sound = v end)
  t1:SetPoint("TOPLEFT", 16, -46); t1:SetWidth(320)
  local t2 = UI.Toggle(top, "Anunciar en banda (si soy líder o ayudante)", nil, function() return rdb().announce end, function(v) rdb().announce = v end)
  t2:SetPoint("TOPLEFT", 370, -46); t2:SetWidth(360)
  local list = UI.Card(page, "Diálogos", "Interface\\Icons\\INV_Misc_PocketWatch_02")
  list:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -14); list:SetPoint("BOTTOMRIGHT")
  local add = UI.Button(list, "Añadir diálogo", 140, 24, "primary", function()
    UI.Prompt("Nombre; segundos; trozo del grito (en español o inglés):", "", function(t)
      local n, s, y = t:match("^(.-);%s*([%d%.]+)%s*;%s*(.+)$")
      if n then table.insert(rdb().custom, { name = n, t = tonumber(s), yells = { y }, custom = true }); RP.show(page)
      else P:Print("formato: Nombre; segundos; trozo del grito") end
    end)
  end)
  add:SetPoint("TOPRIGHT", -16, -10)
  local test = UI.Button(list, "Probar", 80, 24, "ghost", function() P:Countdown("Prueba", 8, nil, function(s) if s <= 3 and s > 0 then PlaySoundFile(P.SOUND_TICK) end end) end)
  test:SetPoint("RIGHT", add, "LEFT", -6, 0)
  page.list = UI.List(list, 34, function(r)
    r.sw = UI.Switch(r, true, function(on) rdb().off[r.data.name] = (not on) or nil end); r.sw:SetPoint("LEFT", 8, 0)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", r.sw, "RIGHT", 10, 0); r.n:SetWidth(200)
    r.s = UI.Text(r, 12, C.accent, nil, nil, UI.NUM); r.s:SetPoint("LEFT", r.n, "RIGHT", 6, 0); r.s:SetWidth(60)
    r.y = UI.Text(r, 10, C.dim); r.y:SetPoint("LEFT", r.s, "RIGHT", 6, 0); r.y:SetPoint("RIGHT", -40, 0)
    r.x = UI.Button(r, "x", 22, 20, "flat", function(b)
      local d = b:GetParent().data
      for i, c in ipairs(rdb().custom) do if c == d then table.remove(rdb().custom, i) end end
      RP.show(page)
    end)
    r.x:SetPoint("RIGHT", -8, 0)
  end, function(r, d)
    r.sw:SetChecked(not rdb().off[d.name]); r.n:SetText(d.name); r.s:SetText(d.t .. " s"); r.y:SetText("«" .. table.concat(d.yells, "» / «") .. "»")
    UI.Shown(r.x, d.custom)
  end)
  page.list:SetPoint("TOPLEFT", 16, -44); page.list:SetPoint("BOTTOMRIGHT", -20, 14)
end
function RP.show(page) page.list:SetData(AllRP()) end

-------------------------------------------------------------------------------
-- Alertas de mecánicas (lee los temporizadores de DBM)
-------------------------------------------------------------------------------
local MA = P:Module({
  key = "mecanicas", name = "Alertas de mecánicas", group = "avisos", order = 30,
  icon = "Interface\\Icons\\Spell_Shadow_AntiMagicShell",
  desc = "Suena y avisa en pantalla unos segundos antes de las mecánicas que elijas (usa los temporizadores de DBM).",
  defaults = { watch = { { spell = 72762, before = 5 }, { spell = 68980, before = 5 }, { spell = 69762, before = 5 }, { spell = 67108, before = 5 }, { spell = 69057, before = 3 }, { spell = 71340, before = 4 } }, words = {} },
})
local function madb() return P.db.mecanicas end
local scheduled = {}
P:Listen("DBM_TIMER", function(id, msg, timer)
  if not P:Active("mecanicas") or type(msg) ~= "string" or timer <= 0 then return end
  local function arm(label, before, icon)
    local key = label .. ":" .. math.floor(GetTime())
    if scheduled[key] then return end
    scheduled[key] = true
    if timer - before <= 0 then return end
    P:After(timer - before, function()
      P:Alert(label .. " en " .. before, C.warn, P.SOUND_ALERT)
      for s = before - 1, 1, -1 do P:After(before - s, function() PlaySoundFile(P.SOUND_TICK) end) end
    end)
  end
  for _, w in ipairs(madb().watch) do
    local name, _, icon = GetSpellInfo(w.spell)
    if name and msg:find(name, 1, true) then arm(name, w.before, icon) return end
  end
  for _, w in ipairs(madb().words) do
    if w.text ~= "" and msg:lower():find(w.text:lower(), 1, true) then arm(w.text, w.before) return end
  end
end)

function MA.build(page)
  local c = UI.Card(page, "Mecánicas vigiladas", "Interface\\Icons\\Spell_Shadow_AntiMagicShell")
  c:SetPoint("TOPLEFT"); c:SetPoint("BOTTOMRIGHT")
  local h = UI.Text(c, 10, C.dim); h:SetPoint("TOPLEFT", 16, -40); h:SetPoint("RIGHT", -200, 0)
  h:SetText(DBM and "DBM está cargado: se leen sus temporizadores." or "|cffff6666DBM no está cargado: sin él no hay temporizadores que leer.|r")
  local bs = UI.ButtonRow(c, {
    { "Añadir hechizo", "primary", function() UI.Prompt("ID del hechizo (o enlace) y segundos antes, separados por coma:", "", function(t)
      local id, s = t:match("(%d+)%D+(%d+)")
      id = tonumber(id or t:match("spell:(%d+)") or t)
      if id and GetSpellInfo(id) then table.insert(madb().watch, { spell = id, before = tonumber(s) or 5 }); MA.show(page) else P:Print("no conozco ese hechizo.") end
    end) end },
    { "Añadir palabra", "ghost", function() UI.Prompt("Palabra del temporizador de DBM y segundos antes (Ejemplo: Plaga, 4):", "", function(t)
      local w, s = t:match("^(.-),%s*(%d+)$")
      if w then table.insert(madb().words, { text = w, before = tonumber(s) }); MA.show(page) end
    end) end },
  }, 24)
  bs[1]:SetPoint("TOPRIGHT", -180, -10)
  bs[1]:ClearAllPoints(); bs[1]:SetPoint("TOPRIGHT", c, "TOPRIGHT", -16 - bs[2]:GetWidth() - 6, -10)
  page.list = UI.List(c, 32, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 8, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.n:SetWidth(260)
    r.sl = UI.Slider(r, 140, 1, 10, 1, 5, function(v) if r.data then r.data.before = v end end, function(v) return v .. " s antes" end)
    r.sl:SetPoint("LEFT", r.n, "RIGHT", 10, 0)
    r.x = UI.Button(r, "x", 22, 20, "flat", function(b)
      local d = b:GetParent().data
      for _, l in ipairs({ madb().watch, madb().words }) do for i, x in ipairs(l) do if x == d then table.remove(l, i) end end end
      MA.show(page)
    end)
    r.x:SetPoint("RIGHT", -8, 0)
  end, function(r, d)
    local name, _, icon
    if d.spell then name, _, icon = GetSpellInfo(d.spell) else name, icon = "«" .. d.text .. "»", "Interface\\Icons\\INV_Misc_Note_01" end
    r.icon:SetTexture(icon); r.n:SetText(name or d.spell)
    r.sl.quiet = true; r.sl:SetValue(d.before); r.sl.quiet = nil
  end)
  page.list:SetPoint("TOPLEFT", 16, -64); page.list:SetPoint("BOTTOMRIGHT", -20, 14)
end
function MA.show(page)
  local t = {}
  for _, w in ipairs(madb().watch) do t[#t + 1] = w end
  for _, w in ipairs(madb().words) do t[#t + 1] = w end
  page.list:SetData(t)
end

-------------------------------------------------------------------------------
-- Ayudas de jefe: Baliza de Escarcha y Val'kyr
-------------------------------------------------------------------------------
local AJ = P:Module({
  key = "ayudas", name = "Ayudas de jefe", group = "avisos", order = 40,
  icon = "Interface\\Icons\\Spell_Frost_ChillingBlast",
  desc = "Sindragosa: posiciones de las Balizas de Escarcha. Rey Exánime: a quién agarran las Val'kyr.",
  defaults = { beacon = true, beaconAnnounce = true, beaconMarks = true, valkyr = true, valkyrAnnounce = true },
})
local function ajdb() return P.db.ayudas end
local beacons, beaconTimer = {}, nil
local POS10 = { "IZQUIERDA", "DERECHA" }
local POS25 = { "IZQUIERDA 1", "CENTRO 1", "DERECHA 1", "IZQUIERDA 2", "CENTRO 2", "DERECHA 2" }

local function FlushBeacons()
  beaconTimer = nil
  if #beacons == 0 then return end
  table.sort(beacons, function(a, b) return a < b end)
  local pos = #beacons <= 2 and POS10 or POS25
  local parts = {}
  for i, n in ipairs(beacons) do
    local p = pos[i] or ("#" .. i)
    parts[#parts + 1] = p .. ": " .. n
    if n == P.player then P:Alert("BALIZA: ve a " .. p, C.accent, P.SOUND_ALERT) end
    if ajdb().beaconMarks and P:IsPromoted() then local u = P:UnitByName(n); if u then SetRaidTarget(u, i <= 8 and i or 0) end end
  end
  if ajdb().beaconAnnounce and P:IsPromoted() then P:Say("Balizas: " .. table.concat(parts, " · "), "RAID_WARNING") end
  P:Log("Interface\\Icons\\Spell_Frost_ChillingBlast", "Balizas: " .. table.concat(parts, ", "))
  wipe(beacons)
end

local grabbed, grabTimer = {}, nil
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, _, _, _, dstName, dstFlags, spellId)
  if not P:Active("ayudas") then return end
  if sub == "SPELL_AURA_APPLIED" and spellId == D.FROST_BEACON and ajdb().beacon and dstName then
    beacons[#beacons + 1] = dstName
    if not beaconTimer then beaconTimer = P:After(0.4, FlushBeacons) end
  end
end)
-- Val'kyr: el jugador agarrado entra en un vehículo durante el combate con el Rey Exánime
P:On("UNIT_ENTERED_VEHICLE", function(unit)
  if not P:Active("ayudas") or not ajdb().valkyr or not P.Bosses.inBoss then return end
  if not unit or not (unit:find("^raid%d+$") or unit == "player") then return end
  if P.NpcID(UnitGUID("boss1")) ~= 36597 then return end   -- solo con el Rey Exánime
  local name = UnitName(unit)
  if not name then return end
  grabbed[#grabbed + 1] = name
  if not grabTimer then grabTimer = P:After(0.6, function()
    grabTimer = nil
    local msg = "Agarrados por Val'kyr: " .. table.concat(grabbed, ", ")
    P:Alert(msg, C.bad)
    if ajdb().valkyrAnnounce and P:IsPromoted() then P:Say(msg, "RAID") end
    wipe(grabbed)
  end) end
end)

function AJ.build(page)
  local a = UI.Card(page, "Sindragosa · Baliza de Escarcha", "Interface\\Icons\\Spell_Frost_ChillingBlast")
  a:SetPoint("TOPLEFT"); a:SetPoint("RIGHT", page, "CENTER", -7, 0); a:SetHeight(260)
  local y = -46
  for _, o in ipairs({
    { "Activado", "Asigna una posición a cada baliza (por orden alfabético) y te avisa de la tuya.", "beacon" },
    { "Anunciar posiciones", "Aviso de banda con todas (si eres líder o ayudante).", "beaconAnnounce" },
    { "Poner marcas", "Una marca a cada baliza (si eres líder o ayudante).", "beaconMarks" },
  }) do
    local t = UI.Toggle(a, o[1], o[2], function() return ajdb()[o[3]] end, function(v) ajdb()[o[3]] = v end)
    t:SetPoint("TOPLEFT", 16, y); t:SetPoint("RIGHT", -16, 0); y = y - t:GetHeight() - 10
  end
  local tx = UI.Text(a, 10, C.dim); tx:SetPoint("BOTTOMLEFT", 16, 14); tx:SetPoint("RIGHT", -16, 0)
  tx:SetText("10 jugadores: izquierda y derecha. 25 jugadores: dos filas de izquierda, centro y derecha.")
  local b = UI.Card(page, "Rey Exánime · Val'kyr", "Interface\\Icons\\Achievement_Boss_LichKing")
  b:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0); b:SetPoint("RIGHT"); b:SetHeight(260)
  y = -46
  for _, o in ipairs({
    { "Activado", "Aviso en pantalla con los jugadores agarrados.", "valkyr" },
    { "Anunciar en banda", "Si eres líder o ayudante.", "valkyrAnnounce" },
  }) do
    local t = UI.Toggle(b, o[1], o[2], function() return ajdb()[o[3]] end, function(v) ajdb()[o[3]] = v end)
    t:SetPoint("TOPLEFT", 16, y); t:SetPoint("RIGHT", -16, 0); y = y - t:GetHeight() - 10
  end
end
