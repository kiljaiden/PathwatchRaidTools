--[[ Pathwatch Raid Tools - Wargames/Marcas.lua (antes en Wargames Raid Tools)
     Marcas de banda:
       * Los 8 iconos para tu objetivo van ahora dentro del Menú de banda (una ventana menos).
       * Marcador automático: marca a quien recibe una mecánica de la lista y le quita la marca cuando se le va
         (sale del marcador de Wargames Suite).
       * Marcar con el ratón manteniendo Alt, Ctrl o Mayús (empieza por la calavera).
     Código propio. Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local WRT = ns.WRT
local P = ns.P
local UI = WRT.UI
local C = UI.C

local MK = { used = {} }
WRT.Marcas = MK
local NAMES = { "Estrella", "Círculo", "Diamante", "Triángulo", "Luna", "Cuadrado", "Cruz", "Calavera" }
local DEFAULT_IDS = { 70337, 69279, 69240, 70911, 71340, 71264, 70126, 69762, 72293, 66197, 66237, 66013, 63024, 63018, 63830, 28622, 29213 }
local function db() return WRT.db.marcas end

local function CanMark()
  if GetNumRaidMembers() > 0 then return IsRaidLeader() or IsRaidOfficer() end
  return true
end
local function UnitByName(name)
  if UnitName("player") == name then return "player" end
  for i = 1, GetNumRaidMembers() do if UnitName("raid" .. i) == name then return "raid" .. i end end
  for i = 1, GetNumPartyMembers() do if UnitName("party" .. i) == name then return "party" .. i end end
end
function MK:ClearAll()
  for i = 1, GetNumRaidMembers() do SetRaidTarget("raid" .. i, 0) end
  for i = 1, GetNumPartyMembers() do SetRaidTarget("party" .. i, 0) end
  SetRaidTarget("player", 0)
  if UnitExists("target") then SetRaidTarget("target", 0) end
  wipe(self.used)
end

-- marcador automático
local want, wantN = {}, -1
local function Wanted(spell)
  local l = db().list
  if #l ~= wantN then wipe(want); for _, nm in ipairs(l) do want[nm] = true end; wantN = #l end
  return want[spell]
end
WRT:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, ev, _, _, _, _, dst, _, _, spell)
  if (ev ~= "SPELL_AURA_APPLIED" and ev ~= "SPELL_AURA_REMOVED") or not dst or not WRT.db then return end
  local d = db()
  if not d.auto or WRT.off.marcas or not Wanted(spell) or not CanMark() or GetNumRaidMembers() + GetNumPartyMembers() == 0 then return end
  if ev == "SPELL_AURA_APPLIED" then
    local u = UnitByName(dst)
    if u and not GetRaidTargetIndex(u) then
      for _, i in ipairs(d.icons) do
        if not MK.used[i] then SetRaidTarget(u, i); MK.used[i] = dst; break end
      end
    end
  elseif d.clear then
    for icon, who in pairs(MK.used) do
      if who == dst then
        local u = UnitByName(dst)
        if u and GetRaidTargetIndex(u) == icon then SetRaidTarget(u, 0) end
        MK.used[icon] = nil
      end
    end
  end
end)
WRT:On("PLAYER_REGEN_ENABLED", function() wipe(MK.used) end)

-- con el ratón
local MODS = { ALT = IsAltKeyDown, CTRL = IsControlKeyDown, SHIFT = IsShiftKeyDown }
local mouseIdx = 0
WRT:On("UPDATE_MOUSEOVER_UNIT", function()
  local d = db()
  if not d or not d.mouse or WRT.off.marcas or not MODS[d.key]() or not UnitExists("mouseover") or not CanMark() then return end
  if GetRaidTargetIndex("mouseover") then return end
  mouseIdx = mouseIdx % 8 + 1
  SetRaidTarget("mouseover", 9 - mouseIdx)
end)

-------------------------------------------------------------------------------
-- (3.0.0) La barra de marcas ya no es una ventana aparte: sus 8 iconos van dentro del Menú de banda de
-- Pathwatch (Modules/MenuBanda.lua, opción «Iconos de marca»). Aquí quedan el marcador automático y el del ratón.
-------------------------------------------------------------------------------
function MK:Apply()
  local MB = P.RaidMenu
  if MB and P.db then MB:Bar():Layout(); MB:Update() end
end
WRT:On("RAID_ROSTER_UPDATE", function() if WRT.db then MK:Apply() end end)
WRT:On("PARTY_MEMBERS_CHANGED", function() if WRT.db then MK:Apply() end end)
WRT:On("PLAYER_LOGIN", function() MK:Apply() end)

WRT:OnLoad(function()
  WRT.db.marcas = WRT.db.marcas or {}
  local d = WRT.db.marcas
  local DEF = { auto = true, clear = true, mouse = true, key = "ALT", icons = { 1, 2, 3, 4, 5, 6, 7 } }
  for k, v in pairs(DEF) do if d[k] == nil then d[k] = v end end
  if not d.list then
    d.list = {}
    for _, id in ipairs(DEFAULT_IDS) do local nm = GetSpellInfo(id); if nm then d.list[#d.list + 1] = nm end end
  end
end)

-------------------------------------------------------------------------------
-- Página (pestaña Combate)
-------------------------------------------------------------------------------
local function Build(p)
  local d = db()
  local box = UI.Box(p, "Iconos de marca en el Menú de banda", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
  box:SetPoint("TOPLEFT"); box:SetPoint("RIGHT", -6, 0); box:SetHeight(130)
  local md = function() return P.db.menu end
  local r1 = UI.SwitchRow(box, "Iconos de marca en el Menú de banda", "Los 8 iconos para marcar a tu objetivo, en la misma barra del líder.", md().marks,
    function(v) md().marks = v; MK:Apply() end)
  r1:SetPoint("TOPLEFT", 14, -38); r1:SetWidth(310)
  local r2 = UI.SwitchRow(box, "Mostrar el Menú de banda", "La barra flotante del líder (también con /prt menu).", md().shown,
    function(v) if (md().shown and true or false) ~= v and P.RaidMenu then P.RaidMenu:Toggle() end end)
  r2:SetPoint("TOPLEFT", 344, -38); r2:SetWidth(300)
  UI.Button(box, "Quitar todas las marcas", 180, 24, "dark", function() MK:ClearAll() end):SetPoint("TOPLEFT", 14, -86)
  UI.Button(box, "Ajustes del Menú de banda", 200, 24, "dark", function() P.Hub:Open("menu") end):SetPoint("TOPLEFT", 204, -86)

  local au = UI.Box(p, "Marcador automático", "Interface\\Icons\\Ability_Hunter_MarkedForDeath")
  au:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -14); au:SetPoint("BOTTOMRIGHT", -6, 0)
  local a1 = UI.SwitchRow(au, "Marcar a quien reciba una mecánica de la lista", nil, d.auto, function(v) d.auto = v end); a1:SetPoint("TOPLEFT", 14, -38); a1:SetWidth(330)
  local a2 = UI.SwitchRow(au, "Quitar la marca cuando se le va", nil, d.clear, function(v) d.clear = v end); a2:SetPoint("TOPLEFT", 360, -38); a2:SetWidth(300)
  local a3 = UI.SwitchRow(au, "Marcar al pasar el ratón manteniendo", nil, d.mouse, function(v) d.mouse = v end); a3:SetPoint("TOPLEFT", 14, -68); a3:SetWidth(270)
  UI.Choice(au, 90, { { "ALT", "Alt" }, { "CTRL", "Ctrl" }, { "SHIFT", "Mayús" } }, function() return d.key end, function(v) d.key = v end):SetPoint("TOPLEFT", 290, -66)
  local hi = UI.Text(au, 12, C.text); hi:SetPoint("TOPLEFT", 14, -104); hi:SetText("Iconos que se usan (clic para quitar o poner):")
  p.ic = {}
  local function paint()
    for i, b in ipairs(p.ic) do
      local on = false
      for _, v in ipairs(d.icons) do if v == i then on = true end end
      b.t:SetDesaturated(not on); b:SetAlpha(on and 1 or 0.35)
    end
  end
  for i = 1, 8 do
    local b = CreateFrame("Button", nil, au); b:SetSize(28, 28); b:SetPoint("TOPLEFT", 14 + (i - 1) * 34, -122)
    b.t = b:CreateTexture(nil, "ARTWORK"); b.t:SetAllPoints(); b.t:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i)
    b:SetScript("OnClick", function()
      for k, v in ipairs(d.icons) do if v == i then table.remove(d.icons, k); paint() return end end
      table.insert(d.icons, i); paint()
    end)
    UI.Tip(b, NAMES[i])
    p.ic[i] = b
  end
  paint()
  local e = UI.Edit(au, 300, 24, "Nombre del perjuicio o número de hechizo"); e:SetPoint("TOPLEFT", 14, -162)
  local sf, child = UI.Scroll(au)
  sf:SetPoint("TOPLEFT", 14, -194); sf:SetPoint("BOTTOMRIGHT", -20, 10)
  p.rows = {}
  function p:Fill()
    for _, r in ipairs(self.rows) do r:Hide() end
    for i, nm in ipairs(d.list) do
      local r = self.rows[i]
      if not r then
        r = UI.Row(child, 24)
        r.t = UI.Text(r, 12, C.text); r.t:SetPoint("LEFT", 8, 0)
        r.x = UI.Button(r, "Quitar", 70, 20, "dark"); r.x:SetPoint("RIGHT", -4, 0)
        self.rows[i] = r
      end
      r.t:SetText(nm)
      r.x:SetScript("OnClick", function() table.remove(d.list, i); wantN = -1; p:Fill() end)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 26); r:SetPoint("RIGHT", child, "RIGHT", -4, 0); r:Show()
    end
    sf:SetContentHeight(#d.list * 26)
  end
  UI.Button(au, "Añadir", 90, 24, "gold", function()
    local t = e:GetText():gsub("^%s+", ""):gsub("%s+$", "")
    if tonumber(t) then t = GetSpellInfo(tonumber(t)) or "" end
    if t ~= "" then table.insert(d.list, t); wantN = -1; e:SetText(""); p:Fill() end
  end):SetPoint("LEFT", e, "RIGHT", 6, 0)
  p:Fill()
end

ns.CombateItems = ns.CombateItems or {}
table.insert(ns.CombateItems, { key = "marcas", name = "Marcas", icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", build = Build })
