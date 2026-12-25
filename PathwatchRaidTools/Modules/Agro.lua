--[[ Pathwatch Raid Tools - Modules/Agro.lua
     Medidor de amenaza (agro): la pieza central del addon desde la 3.0.0. Código propio para 3.3.5a.
       · Ventana con una barra por cada jugador y mascota del grupo con su amenaza sobre el enemigo vigilado
         (tu objetivo; si es amistoso, el objetivo de tu objetivo; o tu foco, o el jefe 1).
       · Barra «Quitar el agro»: lo que hace falta para arrancárselo al tanque (110 % cuerpo a cuerpo, 130 % a distancia).
       · Tanque marcado con un escudo, tu barra resaltada y siempre visible, colores por clase o por peligro.
       · Avisos: amenaza alta (con margen para no repetir), «¡tienes el agro!» si no eres tanque, «has perdido el agro»
         si lo eres, destello en pantalla, sonido, y anuncio opcional cuando alguien se lo quita al tanque en un jefe.
       · Sección propia en el Panel con pestañas: Ventana, Barras, Colores, Avisos y Perfiles (guardar, cargar,
         exportar e importar en texto !PRT2!agro!). Vista previa con datos de prueba.
     Órdenes: /agro (mostrar u ocultar), /agro prueba, /agro opciones, /prt agro.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local U = P.Util

local TEXTURES = {
  { "Interface\\AddOns\\PathwatchRaidTools\\Media\\Bar", "Pathwatch" },
  { "Interface\\Buttons\\WHITE8X8", "Plana" },
  { "Interface\\TargetingFrame\\UI-StatusBar", "Blizzard" },
  { "Interface\\RaidFrame\\Raid-Bar-Hp-Fill", "Banda" },
  { "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", "Habilidades" },
}
local SOUNDS = {
  { "RaidWarning", "Aviso de banda" }, { "igQuestFailed", "Fallo" }, { "AuctionWindowOpen", "Campanilla" },
  { "LEVELUPSOUND", "Subida de nivel" }, { "ReadyCheck", "Pase de lista" }, { "NONE", "Sin sonido" },
}

local DEFAULTS = {
  shown = true, locked = false, test = false,
  point = { "RIGHT", "RIGHT", -260, -40 }, width = 230, scale = 1, alpha = 0.9,
  watch = "smart",            -- smart (objetivo o su objetivo) | target | focus | boss1
  visible = "group",          -- always | group | combat | instance
  hideNoMob = true,           -- sin enemigo vigilado, ocultar
  interval = 0.25,
  -- barras
  barH = 16, gap = 1, maxBars = 10, grow = "DOWN", texture = TEXTURES[1][1], font = "", fontSize = 11, outline = true,
  showValue = true, showPct = true, pctMode = "tank",   -- tank (% de la amenaza del tanque) | pull (% para quitarle el agro)
  showPets = true, alwaysSelf = true, pullBar = true, tankIcon = true, rank = true, header = true, shortValues = true,
  -- colores
  colorMode = "class",        -- class | danger
  bg = { 0.043, 0.051, 0.067, 0.85 }, edge = { 0.25, 0.86, 0.78, 0.6 }, barBg = { 0.1, 0.11, 0.14, 0.7 },
  pullColor = { 0.9, 0.15, 0.15 }, selfColor = { 1, 1, 1 }, tankColor = { 0.35, 0.55, 1 },
  -- avisos
  warn = true, warnAt = 85, warnSound = "RaidWarning", flash = true, warnText = true,
  aggroGain = true, aggroLose = true, role = "auto",   -- auto | tank | dps
  announce = "NONE", onlyBoss = true, onlyInstance = false,
  profiles = {},
}

local A = P:Module({
  key = "agro", name = "Medidor de amenaza", group = "amenaza", order = 1, card = true,
  icon = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
  desc = "La amenaza de toda la banda sobre tu enemigo: quién está cerca de quitarle el agro al tanque, avisos y colores a tu gusto.",
  defaults = DEFAULTS,
})
P.Agro = A
local function db() return P.db.agro end

-------------------------------------------------------------------------------
-- Datos
-------------------------------------------------------------------------------
local rows = {}          -- { name, class, value, raw, scaled, tank, pet, me }
local mob, mobName = nil, nil
local tankName, tankValue = nil, 0

local function Hostile(u) return UnitExists(u) and UnitCanAttack("player", u) and not UnitIsDead(u) end

local function WatchedUnit()
  local w = db().watch
  if w == "focus" then return Hostile("focus") and "focus" or nil end
  if w == "boss1" then return Hostile("boss1") and "boss1" or nil end
  if Hostile("target") then return "target" end
  if w == "smart" and UnitExists("target") and Hostile("targettarget") then return "targettarget" end
end

local function Add(u, pet, ownerClass)
  if not UnitExists(u) then return end
  local tanking, _, scaled, raw, value = UnitDetailedThreatSituation(u, mob)
  if not value then return end
  local name = UnitName(u)
  local _, class = UnitClass(u)
  local r = { name = name, class = pet and ownerClass or class, value = math.max(0, value / 100), raw = raw or 0, scaled = scaled or 0,
              tank = tanking and true or false, pet = pet, me = UnitIsUnit(u, "player") }
  rows[#rows + 1] = r
  if r.tank then tankName, tankValue = name, r.value end
end

local function Collect()
  wipe(rows)
  tankName, tankValue = nil, 0
  mob = WatchedUnit()
  mobName = mob and UnitName(mob)
  if not mob then return end
  local pets = db().showPets
  local n = GetNumRaidMembers()
  if n > 0 then
    for i = 1, n do
      local u = "raid" .. i
      Add(u)
      if pets then Add("raidpet" .. i, true, select(2, UnitClass(u))) end
    end
  else
    Add("player")
    if pets then Add("pet", true, select(2, UnitClass("player"))) end
    for i = 1, GetNumPartyMembers() do
      Add("party" .. i)
      if pets then Add("partypet" .. i, true, select(2, UnitClass("party" .. i))) end
    end
  end
  -- quien tiene al enemigo encima pero no sale en la tabla (p. ej. fuera de alcance)
  table.sort(rows, function(a, b) return a.value > b.value end)
end

-- datos de prueba para la vista previa
local TEST = {
  { "Tanque", "WARRIOR", 1, true }, { "Pícaro", "ROGUE", 0.97 }, { "Mago", "MAGE", 0.91 }, { "Brujo", "WARLOCK", 0.84 },
  { "Cazador", "HUNTER", 0.71 }, { "Caballero", "DEATHKNIGHT", 0.66 }, { "Chamán", "SHAMAN", 0.52 }, { "Sacerdote", "PRIEST", 0.31 },
  { "Druida", "DRUID", 0.22 }, { "Paladín", "PALADIN", 0.12 },
}
local function CollectTest()
  wipe(rows)
  local t = GetTime()
  tankName, tankValue = "Tanque", 120000
  mob, mobName = "test", "Muñeco de pruebas"
  for i, e in ipairs(TEST) do
    local k = e[4] and 1 or math.max(0.02, math.min(1.25, e[3] + math.sin(t * 0.7 + i) * 0.12))
    local name = (i == 3) and P.player or e[1]
    rows[#rows + 1] = { name = name, class = (i == 3) and select(2, UnitClass("player")) or e[2], value = tankValue * k, raw = k * 100,
                        scaled = k * 100 / 1.1, tank = e[4] or false, me = i == 3 }
  end
  table.sort(rows, function(a, b) return a.value > b.value end)
end

local function Short(n)
  if not db().shortValues then return ("%d"):format(n) end
  if n >= 1e6 then return (("%.2f M"):format(n / 1e6):gsub("%.", ",")) end
  if n >= 1e4 then return (("%.1f k"):format(n / 1e3):gsub("%.", ",")) end
  if n >= 1e3 then return (("%.2f k"):format(n / 1e3):gsub("%.", ",")) end
  return ("%d"):format(n)
end

--- ¿Cuerpo a cuerpo con el enemigo? (para el umbral de 110 % o 130 %)
local function Melee() return mob ~= "test" and mob and CheckInteractDistance(mob, 3) and true or false end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
local f
local HEADER = 20

local function Color(r)
  local d = db()
  if d.colorMode == "danger" then
    local k = math.min(1, (r.scaled or 0) / 100)
    return 0.2 + 0.8 * k, 0.85 - 0.7 * k, 0.25 - 0.1 * k
  end
  return UI.ClassRGB(r.class)
end

local function NewBar(i)
  local b = CreateFrame("StatusBar", nil, f.body)
  b:SetMinMaxValues(0, 1)
  b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
  b.icon = b:CreateTexture(nil, "OVERLAY"); b.icon:SetTexture("Interface\\GroupFrame\\UI-Group-MainTankIcon")
  b.name = b:CreateFontString(nil, "OVERLAY"); b.name:SetJustifyH("LEFT")
  b.val = b:CreateFontString(nil, "OVERLAY"); b.val:SetJustifyH("RIGHT")
  b.sel = b:CreateTexture(nil, "OVERLAY"); b.sel:SetTexture(UI.WHITE); b.sel:SetPoint("TOPLEFT"); b.sel:SetPoint("BOTTOMLEFT"); b.sel:SetWidth(2)
  f.bars[i] = b
  return b
end

local function StyleBar(b)
  local d = db()
  b:SetStatusBarTexture(d.texture)
  b:SetHeight(d.barH)
  b.bg:SetTexture(d.texture); b.bg:SetVertexColor(d.barBg[1], d.barBg[2], d.barBg[3], d.barBg[4] or 0.7)
  local fl = d.outline and "OUTLINE" or ""
  local face = UI.Face(d.font)   -- "" = la fuente del Panel; el tamaño es el del medidor
  UI.SetFont(b.name, d.fontSize, fl, face, true); UI.SetFont(b.val, d.fontSize, fl, face, true)
  b.icon:SetSize(d.barH - 2, d.barH - 2); b.icon:ClearAllPoints(); b.icon:SetPoint("LEFT", 2, 0)
  b.val:ClearAllPoints(); b.val:SetPoint("RIGHT", -4, 0)
  b.name:ClearAllPoints(); b.name:SetPoint("RIGHT", b.val, "LEFT", -6, 0)
end

local function Build()
  f = CreateFrame("Frame", "PathwatchAgro", UIParent)
  f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true); f:SetMovable(true); f:SetResizable(true)
  f:SetMinResize(140, 60); f:SetMaxResize(600, 700)
  f:EnableMouse(true)
  f.bg = UI.Tex(f, "BACKGROUND", { 0, 0, 0 }, 1); f.bg:SetAllPoints()
  f.edge = UI.Border(f, C.accent)
  -- cabecera
  local h = CreateFrame("Button", nil, f)
  h:SetPoint("TOPLEFT", 1, -1); h:SetPoint("TOPRIGHT", -1, -1); h:SetHeight(HEADER)
  h:RegisterForClicks("LeftButtonUp", "RightButtonUp"); h:RegisterForDrag("LeftButton")
  h.bg = UI.Tex(h, "BACKGROUND", C.rail, 1); h.bg:SetAllPoints()
  h.icon = h:CreateTexture(nil, "ARTWORK"); h.icon:SetSize(14, 14); h.icon:SetPoint("LEFT", 4, 0)
  h.icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance"); h.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  h.title = UI.Text(h, 11, C.text); h.title:SetPoint("LEFT", h.icon, "RIGHT", 5, 0); h.title:SetPoint("RIGHT", -40, 0); h.title:SetJustifyH("LEFT")
  h.info = UI.Text(h, 10, C.accent); h.info:SetPoint("RIGHT", -6, 0)
  h:SetScript("OnDragStart", function() if not db().locked then f:StartMoving() end end)
  h:SetScript("OnDragStop", function() f:StopMovingOrSizing(); A:SavePos() end)
  h:SetScript("OnClick", function(self, btn) if btn == "RightButton" then A:Menu(self) end end)
  UI.Tip(h, "Medidor de amenaza", "Arrastra para moverlo. Clic derecho: menú (bloquear, prueba, opciones).")
  f.header = h
  f.body = CreateFrame("Frame", nil, f)
  f.body:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 1, -2); f.body:SetPoint("BOTTOMRIGHT", -2, 2)
  f.empty = UI.Text(f.body, 10, C.dim); f.empty:SetPoint("TOP", 0, -8); f.empty:SetWidth(200); f.empty:SetJustifyH("CENTER")
  f.bars = {}
  -- tamaño
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(12, 12); grip:SetPoint("BOTTOMRIGHT", -1, 1)
  grip.t = UI.Tex(grip, "OVERLAY", C.accent, 0.8); grip.t:SetPoint("BOTTOMRIGHT"); grip.t:SetSize(8, 2)
  grip.t2 = UI.Tex(grip, "OVERLAY", C.accent, 0.8); grip.t2:SetPoint("BOTTOMRIGHT"); grip.t2:SetSize(2, 8)
  grip:SetScript("OnMouseDown", function() if not db().locked then f:StartSizing("BOTTOMRIGHT") end end)
  grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    local d = db()
    d.width = math.floor(f:GetWidth() + 0.5)
    d.maxBars = math.max(1, math.floor((f:GetHeight() - (d.header and HEADER or 0) - 6) / (d.barH + d.gap)))
    A:SavePos(); A:Apply(); P.Hub:Refresh("agro")
  end)
  f.grip = grip
  -- destello de aviso
  local fl = CreateFrame("Frame", nil, UIParent)
  fl:SetAllPoints(UIParent); fl:SetFrameStrata("FULLSCREEN_DIALOG"); fl:Hide()
  fl.t = fl:CreateTexture(nil, "BACKGROUND"); fl.t:SetAllPoints(); fl.t:SetTexture("Interface\\FullScreenTextures\\LowHealth"); fl.t:SetBlendMode("ADD")
  fl:SetScript("OnUpdate", function(self, el)
    self.left = self.left - el
    if self.left <= 0 then self:Hide() return end
    self.t:SetAlpha(math.abs(math.sin(self.left * 6)) * 0.9)
  end)
  f.flash = fl
  f.acc = 0
  f:SetScript("OnUpdate", function(self, el)
    self.acc = self.acc + el
    if self.acc < db().interval then return end
    self.acc = 0
    A:Update()
  end)
end

function A:SavePos()
  local a, _, b, x, y = f:GetPoint()
  db().point = { a, b, math.floor(x + 0.5), math.floor(y + 0.5) }
end

function A:ResetPos()
  local d = db()
  d.point = U.Copy(DEFAULTS.point); d.width = DEFAULTS.width; d.maxBars = DEFAULTS.maxBars; d.scale = 1
  self:Apply()
end

--- ¿Debe verse la ventana ahora?
function A:WantShown()
  local d = db()
  if not P:Active("agro") or not d.shown then return false end
  if d.test then return true end
  local v = d.visible
  if v == "group" and not P:InGroup() then return false end
  if v == "combat" and not (UnitAffectingCombat("player") or (P:InGroup() and InCombatLockdown())) then return false end
  if v == "instance" then local inInst, k = IsInInstance(); if not inInst or (k ~= "party" and k ~= "raid") then return false end end
  if d.hideNoMob and not WatchedUnit() then return false end
  return true
end

function A:Apply()
  if not f then Build() end
  local d = db()
  f:SetScale(d.scale)
  f:SetAlpha(1)
  f.bg:SetVertexColor(d.bg[1], d.bg[2], d.bg[3], d.bg[4] or 0.85)
  f.edge:SetColor({ d.edge[1], d.edge[2], d.edge[3] }, d.edge[4] or 0.6)
  f:ClearAllPoints(); f:SetPoint(d.point[1], UIParent, d.point[2], d.point[3], d.point[4])
  UI.Shown(f.header, d.header)
  f.body:ClearAllPoints()
  if d.header then f.body:SetPoint("TOPLEFT", f.header, "BOTTOMLEFT", 1, -2) else f.body:SetPoint("TOPLEFT", 2, -2) end
  f.body:SetPoint("BOTTOMRIGHT", -2, 2)
  f:SetWidth(d.width)
  f:SetHeight((d.header and HEADER + 3 or 4) + d.maxBars * (d.barH + d.gap) + 2)
  UI.Shown(f.grip, not d.locked)
  for _, b in ipairs(f.bars) do StyleBar(b) end
  self:Update()
end

function A:Update()
  if not f then return end
  local d = db()
  if not self:WantShown() then f:Hide() return end
  f:Show()
  if d.test then CollectTest() else Collect() end
  self:Warnings()
  -- cabecera
  local melee = Melee()
  local pull = tankValue * (melee and 1.1 or 1.3)
  if d.header then
    f.header.title:SetText(mobName and (mobName .. (d.test and " |cff8c99a8(prueba)|r" or "")) or "Medidor de amenaza")
    local me
    for _, r in ipairs(rows) do if r.me then me = r end end
    f.header.info:SetText(me and ((d.pctMode == "pull" and me.scaled or me.raw) and ("%d%%"):format(d.pctMode == "pull" and me.scaled or me.raw)) or "")
  end
  -- lista a enseñar
  local list = {}
  local slots = d.maxBars
  if d.pullBar and tankValue > 0 then slots = slots - 1 end
  local meShown = false
  for _, r in ipairs(rows) do
    if #list < slots then list[#list + 1] = r; if r.me then meShown = true end end
  end
  if d.alwaysSelf and not meShown and #list > 0 then
    for _, r in ipairs(rows) do if r.me then list[#list] = r end end
  end
  if d.pullBar and tankValue > 0 then
    -- la barra de «quitar el agro» va en su sitio según su valor
    local pos = #list + 1
    for i, r in ipairs(list) do if pull >= r.value then pos = i break end end
    table.insert(list, pos, { pullbar = true, value = pull, name = melee and "Quitar el agro (110 %)" or "Quitar el agro (130 %)" })
  end
  local top = 1
  for _, r in ipairs(list) do top = math.max(top, r.value) end
  local y = 0
  for i, r in ipairs(list) do
    local b = f.bars[i] or NewBar(i)
    if not b.styled then StyleBar(b); b.styled = true end
    b:ClearAllPoints()
    if d.grow == "UP" then b:SetPoint("BOTTOMLEFT", 0, y); b:SetPoint("BOTTOMRIGHT", 0, y)
    else b:SetPoint("TOPLEFT", 0, -y); b:SetPoint("TOPRIGHT", 0, -y) end
    y = y + d.barH + d.gap
    b:SetValue(top > 0 and r.value / top or 0)
    b.sel:Hide(); b.icon:Hide()
    local nameX = 4
    if r.pullbar then
      b:SetStatusBarColor(d.pullColor[1], d.pullColor[2], d.pullColor[3], 0.85)
      b.name:SetText(r.name); b.name:SetTextColor(1, 0.85, 0.85)
      b.val:SetText(d.showValue and Short(r.value) or "")
    else
      local cr, cg, cb = Color(r)
      if r.tank and d.colorMode ~= "danger" then cr, cg, cb = cr * 0.8 + d.tankColor[1] * 0.2, cg * 0.8 + d.tankColor[2] * 0.2, cb * 0.8 + d.tankColor[3] * 0.2 end
      b:SetStatusBarColor(cr, cg, cb, r.pet and 0.6 or 0.9)
      if r.tank and d.tankIcon then b.icon:Show(); nameX = d.barH + 2 end
      if r.me then b.sel:Show(); b.sel:SetVertexColor(d.selfColor[1], d.selfColor[2], d.selfColor[3]) end
      local nm = (d.rank and (i .. ". ") or "") .. (r.pet and ("|cffbbbbbb" .. r.name .. "|r") or r.name)
      b.name:SetText(nm); b.name:SetTextColor(1, 1, 1)
      local pct = d.pctMode == "pull" and r.scaled or r.raw
      local parts = {}
      if d.showValue then parts[#parts + 1] = Short(r.value) end
      if d.showPct then parts[#parts + 1] = ("%d%%"):format(pct or 0) end
      b.val:SetText(table.concat(parts, "  "))
    end
    b.name:SetPoint("LEFT", nameX, 0)
    b:Show()
  end
  for i = #list + 1, #f.bars do f.bars[i]:Hide() end
  if #list == 0 then
    f.empty:SetText(mob and "Nadie tiene amenaza todavía." or "Sin enemigo vigilado.\nPon de objetivo a un enemigo.")
    f.empty:Show()
  else f.empty:Hide() end
end

-------------------------------------------------------------------------------
-- Avisos
-------------------------------------------------------------------------------
local warned, hadAggro, lastTank, lastMob = false, false, nil, nil

function A:IsTankRole()
  local d = db()
  if d.role == "tank" then return true end
  if d.role == "dps" then return false end
  local ok, r = pcall(P.Role, P, P.player, "player")
  return ok and r == "T"
end

local function Alert(text, r, g, b)
  local d = db()
  if d.warnText then
    if RaidNotice_AddMessage and RaidWarningFrame then RaidNotice_AddMessage(RaidWarningFrame, text, { r = r, g = g, b = b })
    else UIErrorsFrame:AddMessage(text, r, g, b) end
  end
  if d.warnSound ~= "NONE" then PlaySound(d.warnSound) end
  if d.flash and f then f.flash.left = 1.2; f.flash:Show() end
end
A.Alert = Alert

local function IsBossMob()
  if mob == "test" then return true end
  if not mob then return false end
  if UnitClassification(mob) == "worldboss" then return true end
  for i = 1, 4 do if UnitExists("boss" .. i) and UnitIsUnit(mob, "boss" .. i) then return true end end
  return false
end

function A:Warnings()
  local d = db()
  if d.onlyInstance and mob ~= "test" then local inInst = IsInInstance(); if not inInst then return end end
  local me
  for _, r in ipairs(rows) do if r.me then me = r end end
  if mobName ~= lastMob then warned, hadAggro, lastTank, lastMob = false, me and me.tank or false, tankName, mobName end
  if not me then return end
  local tankRole = self:IsTankRole()
  -- amenaza alta (solo si no tienes ya el agro)
  if d.warn and not me.tank and not tankRole then
    if not warned and me.scaled >= d.warnAt then
      warned = true
      Alert(("¡Amenaza alta: %d%%! Para un poco."):format(me.scaled), 1, 0.55, 0.1)
    elseif warned and me.scaled < d.warnAt - 15 then
      warned = false
    end
  end
  -- ganas o pierdes el agro
  if me.tank and not hadAggro and not tankRole and d.aggroGain and mob ~= "test" then
    Alert("¡TIENES EL AGRO de " .. (mobName or "?") .. "!", 1, 0.15, 0.15)
  elseif hadAggro and not me.tank and tankRole and d.aggroLose and mob ~= "test" then
    Alert("¡Has perdido el agro! Lo tiene " .. (tankName or "?") .. ".", 1, 0.3, 0.3)
  end
  hadAggro = me.tank
  -- alguien le quita el agro al tanque (anuncio para el líder)
  if d.announce ~= "NONE" and tankName and lastTank and tankName ~= lastTank and mob ~= "test" and (not d.onlyBoss or IsBossMob()) then
    local u = P:UnitByName(tankName)
    local isTank = u and pcall(P.Role, P, tankName, u) and select(2, pcall(P.Role, P, tankName, u)) == "T"
    if not isTank then P:Say(("[Amenaza] %s le ha quitado el agro de %s a %s."):format(tankName, mobName or "?", lastTank), d.announce) end
  end
  lastTank = tankName
end

-------------------------------------------------------------------------------
-- Menú, órdenes y activación
-------------------------------------------------------------------------------
function A:Toggle()
  local d = db()
  d.shown = not d.shown
  if d.shown and not P:Enabled("agro") then P:SetEnabled("agro", true) end
  self:Apply()
  P:Print(d.shown and "medidor de amenaza visible." or "medidor de amenaza oculto (/agro para volver a verlo).")
end
function A:SetTest(on)
  db().test = on and true or false
  if on then db().shown = true end
  self:Apply(); P.Hub:Refresh("agro")
end

function A:Menu(anchor)
  local d = db()
  UI.Menu():Open(anchor, {
    { text = d.locked and "Desbloquear" or "Bloquear", func = function() d.locked = not d.locked; A:Apply() end },
    { text = d.test and "Quitar la prueba" or "Vista previa (prueba)", func = function() A:SetTest(not d.test) end },
    { text = "Vigilar: objetivo inteligente", checked = d.watch == "smart", func = function() d.watch = "smart"; A:Update() end },
    { text = "Vigilar: foco", checked = d.watch == "focus", func = function() d.watch = "focus"; A:Update() end },
    { text = "Vigilar: jefe 1", checked = d.watch == "boss1", func = function() d.watch = "boss1"; A:Update() end },
    { text = "Opciones...", func = function() P.Hub:Open("agro") end },
    { text = "Ocultar", func = function() d.shown = false; A:Apply() end },
  })
end

function A.enable() A:Apply() end
-- la ventana del medidor entra en «Mover todo» y «Recolocar ventanitas» de Ajustes
P:OnLoad(function() P.panels.agro = { d = db(), ResetPos = function() A:ResetPos() end } end)
function A.disable() if f then f:Hide(); f.flash:Hide() end end
function A.status()
  local d = db()
  if d.test then return "vista previa" end
  return d.shown and (mobName and ("vigilando " .. mobName) or "listo") or "oculto"
end

P:On("PLAYER_TARGET_CHANGED", function() if f and f:IsShown() then A:Update() end end)
P:On("PLAYER_REGEN_DISABLED", function() if P:Active("agro") then A:Update() end end)
P:On("PLAYER_REGEN_ENABLED", function() if P:Active("agro") then P:After(1, function() A:Update() end) end end)
P:On("UNIT_THREAT_LIST_UPDATE", function() if f and f:IsShown() then f.acc = db().interval end end)
P:On("RAID_ROSTER_UPDATE", function() if P:Active("agro") then A:Update() end end)
P:On("PARTY_MEMBERS_CHANGED", function() if P:Active("agro") then A:Update() end end)
P:On("ZONE_CHANGED_NEW_AREA", function() if P:Active("agro") then A:Update() end end)
-- sin ventana visible, un repaso lento por si aparece un enemigo
P:Every(1, function() if P.db and P:Active("agro") and f and not f:IsShown() and db().shown then A:Update() end end)

local function Slash(r)
  r = (r or ""):lower()
  if r == "prueba" or r == "test" then A:SetTest(not db().test)
  elseif r == "opciones" or r == "config" then P.Hub:Open("agro")
  elseif r == "bloquear" then db().locked = not db().locked; A:Apply()
  elseif r == "reiniciar" then A:ResetPos()
  else A:Toggle() end
end
P:Slash({ "agro", "amenaza" }, "[prueba|opciones|bloquear|reiniciar]  medidor de amenaza", Slash)
SLASH_PATHWATCHAGRO1 = "/agro"
SLASH_PATHWATCHAGRO2 = "/amenaza"
SlashCmdList.PATHWATCHAGRO = Slash
BINDING_NAME_PATHWATCHRT_AGRO = "Mostrar u ocultar el medidor de amenaza"
function PathwatchRT_AgroToggle() A:Toggle() end

-------------------------------------------------------------------------------
-- Sección de opciones (página del Panel)
-------------------------------------------------------------------------------
local function Swatch(parent, label, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(150, 22)
  b.box = UI.Tex(b, "ARTWORK", { 1, 1, 1 }, 1); b.box:SetSize(18, 18); b.box:SetPoint("LEFT", 0, 0)
  b.edge = UI.Border(b, C.lineHi); b.edge:Hide()
  local e2 = CreateFrame("Frame", nil, b); e2:SetAllPoints(b.box); UI.Border(e2, C.lineHi)
  b.t = UI.Text(b, 11, C.text); b.t:SetPoint("LEFT", b.box, "RIGHT", 8, 0); b.t:SetText(label)
  function b:Refresh() local c = get(); self.box:SetVertexColor(c[1], c[2], c[3], 1) end
  b:SetScript("OnClick", function(self)
    local c = get()
    local prev = { c[1], c[2], c[3], c[4] }
    local function apply(restore)
      local r, g, bl, a
      if restore then r, g, bl, a = restore[1], restore[2], restore[3], restore[4]
      else r, g, bl = ColorPickerFrame:GetColorRGB(); a = c[4] and (1 - OpacitySliderFrame:GetValue()) or nil end
      set({ r, g, bl, a }); self:Refresh(); A:Apply()
    end
    ColorPickerFrame.hasOpacity = c[4] ~= nil
    ColorPickerFrame.opacity = c[4] and (1 - c[4]) or 0
    ColorPickerFrame.previousValues = prev
    ColorPickerFrame.func = function() apply() end
    ColorPickerFrame.opacityFunc = function() apply() end
    ColorPickerFrame.cancelFunc = function() apply(prev) end
    ColorPickerFrame:SetColorRGB(c[1], c[2], c[3])
    ColorPickerFrame:Hide(); ColorPickerFrame:Show()
  end)
  b:Refresh()
  return b
end

local TABS = { { "ventana", "Ventana" }, { "barras", "Barras" }, { "colores", "Colores" }, { "avisos", "Avisos" }, { "perfiles", "Perfiles" } }

function A.build(page)
  local d = db
  page.ctl = {}
  local function reg(c) page.ctl[#page.ctl + 1] = c; return c end
  local function toggle(parent, x, y, key, title, desc, w)
    local t = UI.Toggle(parent, title, desc, function() return d()[key] end, function(v) d()[key] = v; A:Apply() end)
    t:SetPoint("TOPLEFT", x, y); t:SetWidth(w or 300)
    return reg(t)
  end
  local function slider(parent, x, y, label, key, mn, mx, step, fmt)
    local l = UI.Label(parent, label); l:SetPoint("TOPLEFT", x, y)
    local s = UI.Slider(parent, 200, mn, mx, step, d()[key], function(v) d()[key] = v; A:Apply() end, fmt)
    s:SetPoint("TOPLEFT", x, y - 18)
    s.Refresh = function(self) self.quiet = true; self:SetValue(d()[key]); self.quiet = nil end
    return reg(s)
  end
  local function choice(parent, x, y, label, key, list, w)
    local l = UI.Label(parent, label); l:SetPoint("TOPLEFT", x, y)
    local c = UI.Choice(parent, w or 200, list, function() return d()[key] end, function(v) d()[key] = v; A:Apply() end)
    c:SetPoint("TOPLEFT", x, y - 14)
    return reg(c)
  end

  -- cabecera: estado y botones grandes
  local head = UI.Card(page)
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(64)
  head.icon = head:CreateTexture(nil, "ARTWORK"); head.icon:SetSize(40, 40); head.icon:SetPoint("LEFT", 14, 0)
  head.icon:SetTexture("Interface\\Icons\\Ability_Warrior_DefensiveStance"); head.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  head.t = UI.Text(head, 15, C.text); head.t:SetPoint("TOPLEFT", head.icon, "TOPRIGHT", 12, -2); head.t:SetText("Medidor de amenaza")
  head.s = UI.Text(head, 10, C.dim); head.s:SetPoint("TOPLEFT", head.t, "BOTTOMLEFT", 0, -4)
  page.head = head
  local btns = UI.ButtonRow(head, {
    { "Mostrar / ocultar", "primary", function() A:Toggle(); A.show(page) end, { "Ventana del medidor", "También con /agro o con su atajo de teclado." } },
    { "Vista previa", "ghost", function() A:SetTest(not d().test) end, { "Vista previa", "Datos de prueba que se mueven para ver cómo queda." } },
    { "Bloquear", "ghost", function() d().locked = not d().locked; A:Apply(); A.show(page) end },
    { "Restablecer posición", "ghost", function() A:ResetPos() end },
  }, 26, 6)
  btns[1]:SetPoint("RIGHT", head, "RIGHT", -14 - (btns[2]:GetWidth() + btns[3]:GetWidth() + btns[4]:GetWidth() + 18), 0)
  page.testBtn, page.lockBtn = btns[2], btns[3]

  -- pestañas
  local bar = CreateFrame("Frame", nil, page)
  bar:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -10); bar:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -10); bar:SetHeight(28)
  page.tabs, page.panes = {}, {}
  local x = 0
  for _, t in ipairs(TABS) do
    local b = UI.Button(bar, t[2], 100, 28, "ghost", function() page:Tab(t[1]) end)
    UI.Fit(b, 30, 90); b:SetPoint("LEFT", x, 0); x = x + b:GetWidth() + 6
    page.tabs[t[1]] = b
    local pane = UI.Card(page)
    pane:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -8); pane:SetPoint("BOTTOMRIGHT")
    pane:Hide()
    page.panes[t[1]] = pane
  end
  function page:Tab(k)
    self.cur = k
    for key, p in pairs(self.panes) do UI.Shown(p, key == k) end
    for key, b in pairs(self.tabs) do b:SetStyle(key == k and "primary" or "ghost") end
  end

  -- Ventana
  local pv = page.panes.ventana
  toggle(pv, 16, -16, "shown", "Mostrar el medidor", "La ventana de barras. Clic derecho en su cabecera abre el menú.")
  toggle(pv, 340, -16, "locked", "Bloquear", "No se mueve ni cambia de tamaño.")
  toggle(pv, 16, -62, "header", "Cabecera", "Nombre del enemigo y tu porcentaje arriba.")
  toggle(pv, 340, -62, "hideNoMob", "Ocultar sin enemigo", "Se esconde si no hay ningún enemigo que vigilar.")
  choice(pv, 16, -112, "Cuándo se ve", "visible", { { "always", "Siempre" }, { "group", "En grupo o banda" }, { "combat", "Solo en combate" }, { "instance", "En mazmorras y bandas" } })
  choice(pv, 340, -112, "Qué enemigo vigila", "watch", { { "smart", "Objetivo (o el objetivo de tu objetivo)" }, { "target", "Solo tu objetivo" }, { "focus", "Tu foco" }, { "boss1", "El jefe 1" } }, 260)
  slider(pv, 16, -166, "Escala", "scale", 0.5, 2, 0.05, function(v) return ("%d%%"):format(v * 100 + 0.5) end)
  slider(pv, 340, -166, "Ancho", "width", 140, 600, 5)
  slider(pv, 16, -216, "Barras como máximo", "maxBars", 3, 40, 1)
  slider(pv, 340, -216, "Refresco (segundos)", "interval", 0.1, 1, 0.05, function(v) return (("%.2f s"):format(v):gsub("%.", ",")) end)
  local hint = UI.Text(pv, 10, C.dim); hint:SetPoint("TOPLEFT", 16, -270); hint:SetPoint("RIGHT", -16, 0); hint:SetJustifyH("LEFT")
  hint:SetText("«Objetivo (o el objetivo de tu objetivo)»: si apuntas a un aliado, por ejemplo al tanque, vigila a su enemigo. Ideal para sanadores.")

  -- Barras
  local pb = page.panes.barras
  slider(pb, 16, -16, "Alto de barra", "barH", 10, 36, 1)
  slider(pb, 340, -16, "Separación", "gap", 0, 8, 1)
  choice(pb, 16, -66, "Textura", "texture", TEXTURES)
  choice(pb, 340, -66, "Crecen hacia", "grow", { { "DOWN", "Abajo" }, { "UP", "Arriba" } })
  choice(pb, 16, -116, "Fuente", "font", function() return UI.FontList(true) end)
  slider(pb, 340, -116, "Tamaño de letra", "fontSize", 8, 18, 1)
  choice(pb, 16, -166, "Porcentaje", "pctMode", { { "tank", "% de la amenaza del tanque" }, { "pull", "% para quitarle el agro" } }, 240)
  toggle(pb, 340, -166, "outline", "Letra con contorno")
  toggle(pb, 16, -214, "showValue", "Amenaza en números")
  toggle(pb, 340, -214, "showPct", "Porcentaje")
  toggle(pb, 16, -246, "shortValues", "Números cortos (12,5 k)")
  toggle(pb, 340, -246, "rank", "Puesto delante del nombre")
  toggle(pb, 16, -278, "pullBar", "Barra «Quitar el agro»", "Lo que hace falta para quitárselo al tanque: 110 % cuerpo a cuerpo, 130 % a distancia.")
  toggle(pb, 340, -278, "tankIcon", "Escudo en el tanque")
  toggle(pb, 16, -324, "showPets", "Mascotas", "Las mascotas tienen su propia amenaza.")
  toggle(pb, 340, -324, "alwaysSelf", "Tu barra siempre visible", "Aunque no estés entre los primeros.")

  -- Colores
  local pc = page.panes.colores
  choice(pc, 16, -16, "Color de las barras", "colorMode", { { "class", "Por clase" }, { "danger", "Por peligro (verde a rojo)" } }, 240)
  local sw = {
    { "Fondo de la ventana", "bg" }, { "Borde", "edge" }, { "Fondo de las barras", "barBg" },
    { "Barra «Quitar el agro»", "pullColor" }, { "Marca de tu barra", "selfColor" }, { "Tinte del tanque", "tankColor" },
  }
  for i, s in ipairs(sw) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local b = Swatch(pc, s[1], function() return d()[s[2]] end, function(v) d()[s[2]] = v end)
    b:SetPoint("TOPLEFT", 16 + col * 324, -76 - row * 34)
    reg(b)
  end
  UI.Button(pc, "Colores de serie", 150, 24, "ghost", function()
    for _, s in ipairs(sw) do d()[s[2]] = U.Copy(DEFAULTS[s[2]]) end
    d().colorMode = DEFAULTS.colorMode
    A:Apply(); A.show(page)
  end):SetPoint("TOPLEFT", 16, -190)

  -- Avisos
  local pa = page.panes.avisos
  toggle(pa, 16, -16, "warn", "Aviso de amenaza alta", "Cuando tu amenaza pasa del límite (y no eres el tanque).")
  slider(pa, 340, -16, "Avisar a partir de (% para quitar el agro)", "warnAt", 50, 100, 1, function(v) return v .. "%" end)
  toggle(pa, 16, -66, "aggroGain", "«¡Tienes el agro!»", "Si te lo llevas sin ser tanque.")
  toggle(pa, 340, -66, "aggroLose", "«Has perdido el agro»", "Si eres tanque y te lo quitan.")
  choice(pa, 16, -116, "Tu papel", "role", { { "auto", "Automático (talentos y papel)" }, { "tank", "Soy tanque" }, { "dps", "No soy tanque" } }, 240)
  choice(pa, 340, -116, "Sonido", "warnSound", SOUNDS)
  toggle(pa, 16, -166, "warnText", "Texto grande en pantalla")
  toggle(pa, 340, -166, "flash", "Destello rojo en los bordes")
  choice(pa, 16, -210, "Anunciar quién le quita el agro al tanque", "announce", UI.CHANNELS, 240)
  toggle(pa, 340, -206, "onlyBoss", "Solo con jefes")
  toggle(pa, 340, -238, "onlyInstance", "Avisos solo en mazmorras y bandas")
  UI.Button(pa, "Probar aviso", 130, 24, "ghost", function() Alert("¡Amenaza alta: 92%! Para un poco.", 1, 0.55, 0.1) end):SetPoint("TOPLEFT", 16, -270)

  -- Perfiles
  local pp = page.panes.perfiles
  local info = UI.Text(pp, 11, C.dim); info:SetPoint("TOPLEFT", 16, -16); info:SetPoint("RIGHT", -16, 0); info:SetJustifyH("LEFT")
  info:SetText("Guarda cómo tienes el medidor (tamaño, barras, colores y avisos) con un nombre y cámbialo cuando quieras; por ejemplo, uno para tanque y otro para daño. También se pasa a otros en texto.")
  local name = UI.Field(pp, "Nombre del perfil", 220, "Tanque, Sanador...")
  name:SetPoint("TOPLEFT", 16, -70)
  local function Snapshot()
    local t = {}
    for k in pairs(DEFAULTS) do if k ~= "profiles" and k ~= "test" and k ~= "point" then t[k] = U.Copy(d()[k]) end end
    return t
  end
  local function Load(t)
    for k, v in pairs(t) do if DEFAULTS[k] ~= nil and k ~= "profiles" then d()[k] = U.Copy(v) end end
    A:Apply(); A.show(page)
  end
  local list = UI.List(pp, 28, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("LEFT", 10, 0)
    r.load = UI.Button(r, "Cargar", 70, 22, "primary"); r.load:SetPoint("RIGHT", -84, 0)
    r.del = UI.Button(r, "Borrar", 70, 22, "danger"); r.del:SetPoint("RIGHT", -8, 0)
  end, function(r, e)
    r.t:SetText(e.name)
    r.load:SetScript("OnClick", function() Load(e.data); P:Print("perfil de amenaza «" .. e.name .. "» cargado.") end)
    r.del:SetScript("OnClick", function() UI.Confirm("¿Borrar el perfil «" .. e.name .. "»?", function() d().profiles[e.name] = nil; A.show(page) end) end)
  end)
  list:SetPoint("TOPLEFT", 16, -110); list:SetPoint("BOTTOMRIGHT", -16, 16)
  page.plist = list
  local row = UI.ButtonRow(pp, {
    { "Guardar", "primary", function()
      local n = (name:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
      if n == "" then P:Print("escribe un nombre para el perfil.") return end
      d().profiles[n] = Snapshot(); name:SetText(""); name:ClearFocus(); A.show(page)
      P:Print("perfil de amenaza «" .. n .. "» guardado.")
    end },
    { "Exportar", "ghost", function() UI.CopyBox("Copia este texto (perfil del medidor de amenaza)", U.Export("agro", Snapshot())) end },
    { "Importar", "ghost", function()
      UI.CopyBox("Pega aquí un perfil del medidor de amenaza", "", function(text)
        local t, err = U.Import(text, "agro")
        if not t then P:Print("no se pudo importar: " .. tostring(err)) return end
        Load(t); P:Print("perfil de amenaza importado.")
      end, "Importar")
    end },
    { "Todo de serie", "danger", function()
      UI.Confirm("¿Volver a dejar el medidor de amenaza como venía?", function()
        local keep = d().profiles
        for k, v in pairs(DEFAULTS) do d()[k] = U.Copy(v) end
        d().profiles = keep
        A:Apply(); A.show(page)
      end)
    end },
  }, 24, 6)
  row[1]:SetPoint("LEFT", name, "RIGHT", 10, 0)

  page:Tab("ventana")
end

function A.show(page)
  local d = db()
  for _, c in ipairs(page.ctl or {}) do if c.Refresh then c:Refresh() end end
  page.head.s:SetText((d.shown and "|cff5cdb75Visible|r" or "|cff8c99a8Oculto|r") .. "  ·  " .. (d.locked and "bloqueado" or "se puede mover") ..
    (d.test and "  ·  |cffffbd42vista previa|r" or "") .. "  ·  /agro")
  page.testBtn:SetText(d.test and "Quitar prueba" or "Vista previa")
  page.lockBtn:SetText(d.locked and "Desbloquear" or "Bloquear")
  local l = {}
  for n, data in pairs(d.profiles) do l[#l + 1] = { name = n, data = data } end
  table.sort(l, function(a, b) return a.name < b.name end)
  page.plist:SetData(l)
end

-- (3.0.0) Con la fuente de serie, el medidor pasa a «La del Panel» (una vez); al cambiar la letra del Panel, se repinta.
P:OnLoad(function()
  local d = P.db.agro
  if d and not d.letra3 then
    d.letra3 = true
    if d.font == "Fonts\\FRIZQT__.TTF" then d.font = "" end
  end
end)
P:Listen("FONTS_CHANGED", function() if A.Apply then A:Apply() end end)

-- Sitios de las ventanas flotantes: JaidenUI+ los lee y los reparte para que nada se pise.
-- Cada uno: { id, nombre, ctx = "siempre"|"banda"|"jcj"|"mundo", w, h, marco(), esc(), leer(), poner(pos) }; pos = { punto, relativo, x, y } o nil (de serie)
do
	local E = _G.WargamesEstilo or {}; _G.WargamesEstilo = E; E.sitios = E.sitios or {}
	E.sitios.PathwatchRaidTools = function()
		local l, db = {}, P.db
		if not db then return l end
		local function sitio(id, nombre, d, w, h, serie, pon, marco)
			l[#l + 1] = { id = id, nombre = nombre, ctx = "banda", w = w, h = h, marco = marco or function() end, esc = function() return d.scale or 1 end,
				leer = function() return d.point end, poner = function(p) d.point = p or { unpack(serie) }; pon() end }
		end
		sitio("agro", "Medidor de amenaza", db.agro, db.agro.width or 230, 200, DEFAULTS.point, function() A:Apply() end)
		local M = P.modules or {}
		local ev, mb = _G.PathwatchRT_Eventos, _G.PathwatchRT_MenuBanda
		if db.eventos and ev and ev:IsShown() then
			sitio("eventos", "Eventos en pantalla", db.eventos, db.eventos.width, db.eventos.lines * (db.eventos.size + 6), { "LEFT", "CENTER", 260, -40 }, function() ev:ClearAllPoints(); local p = db.eventos.point; ev:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end)
		end
		if db.menu and mb and db.menu.shown then
			sitio("menu", "Menú de banda", db.menu, mb:GetWidth(), mb:GetHeight(), { "TOP", "TOP", 0, -40 }, function() mb:Layout() end, function() return mb end)
		end
		for k, f in pairs(P.panels) do                              -- las ventanitas que tengas abiertas
			if type(f) == "table" and f.d and f.d.shown and f.Apply and f.ResetPos then
				l[#l + 1] = { id = "panel." .. k, nombre = f.opts and f.opts.title or k, ctx = "banda", w = f.d.width or 210, h = 120, marco = function() return f end, esc = function() return f.d.scale or 1 end,
					leer = function() return f.d.point end, poner = function(p) if p then f.d.point = p; f:Apply() else f:ResetPos() end end }
			end
		end
		return l
	end
end
