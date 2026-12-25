--[[ Pathwatch Raid Tools - Wargames/Versiones.lua
     Versiones de los addons de la comunidad en la banda (el registro automático se fundió con Útiles de banda):
       * Pregunta a la banda qué versión llevan de Wargames Raid Tools, Centinela, Wargames Suite, Eternal Reapers y
         Campañas de Guerra; quien no contesta es que no lleva Raid Tools. Avisa si hay una versión más nueva.
       * Registro de combate automático (/combatlog) al entrar en una banda; se apaga al salir.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = WRT.UI
local C = UI.C

local V = { answers = {} }
WRT.Versiones = V
-- (3.0.0) la primera columna es Pathwatch Raid Tools; quien aún lleve el Wargames Raid Tools viejo contesta con esa clave
local ADDONS = { { "PathwatchRaidTools", "Raid Tools" }, { "WargamesMedidor", "Medidor" }, { "Centinela", "Centinela" },
                 { "WargamesSuite", "Wargames Suite" }, { "EternalReapers", "Eternal Reapers" }, { "CampanasDeGuerra", "Campañas" } }

local function Mine()
  local t = {}
  for _, a in ipairs(ADDONS) do
    local v = IsAddOnLoaded(a[1]) and (GetAddOnMetadata(a[1], "Version") or "?") or "-"
    t[#t + 1] = a[1] .. "=" .. v
  end
  return table.concat(t, ";")
end
local function Num(v) local a, b, c = tostring(v or ""):match("(%d+)%.(%d+)%.?(%d*)"); return a and (tonumber(a) * 10000 + tonumber(b) * 100 + (tonumber(c) or 0)) or 0 end

WRT.comm.VQ = function(_, sender) WRT:Send("VR", Mine(), "WHISPER", sender) end
local warned
WRT.comm.VR = function(data, sender)
  sender = sender:match("^[^%-]+")
  local t = {}
  for k, v in data:gmatch("([^=;]+)=([^;]*)") do t[k] = v end
  if not t.PathwatchRaidTools and t.WargamesRaidTools and t.WargamesRaidTools ~= "-" then t.PathwatchRaidTools = "WRT " .. t.WargamesRaidTools end
  V.answers[sender] = t
  if not warned and t.PathwatchRaidTools and Num(t.PathwatchRaidTools) > Num(WRT.version) then
    warned = true
    WRT:Print(("hay una versión más nueva de Pathwatch Raid Tools (%s). Pídesela a %s."):format(t.PathwatchRaidTools, sender))
  end
  if V.page and V.page:IsVisible() then V.page:Fill() end
end
function V:Ask()
  wipe(self.answers)
  self.answers[UnitName("player")] = {}
  for k, v in Mine():gmatch("([^=;]+)=([^;]*)") do self.answers[UnitName("player")][k] = v end
  if not WRT:Send("VQ", "1") then WRT:Print("no estás en grupo.") end
  if self.page then self.page:Fill() end
end

-- (3.0.0) el registro de combate automático va en Útiles de banda (Modules/Utiles.lua): aquí ya no se repite.

WRT:OnLoad(function()
  WRT.db.versiones = WRT.db.versiones or { autolog = false }
end)

local function Build(p)
  V.page = p
  local d = WRT.db.versiones
  local top = UI.Box(p, "Versiones de la banda", "Interface\\Icons\\INV_Misc_Gear_02")
  top:SetPoint("TOPLEFT"); top:SetPoint("RIGHT", -6, 0); top:SetHeight(110)
  UI.Button(top, "Preguntar a la banda", 170, 28, "gold", function() V:Ask() end):SetPoint("TOPLEFT", 14, -36)
  local s = UI.Text(top, 10, C.dim); s:SetPoint("TOPLEFT", 200, -44); s:SetWidth(460)
  s:SetText("Pregunta qué versión lleva cada uno de los addons de la comunidad. El registro de combate automático está en Banda > Útiles de banda.")
  p.st = UI.Text(top, 11, C.dim); p.st:SetPoint("TOPLEFT", 14, -80)
  local hd = CreateFrame("Frame", nil, p); hd:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8); hd:SetPoint("RIGHT", -14, 0); hd:SetHeight(20)
  local t0 = UI.Text(hd, 10, C.goldDim); t0:SetPoint("LEFT", 8, 0); t0:SetText("JUGADOR")
  for i, a in ipairs(ADDONS) do local t = UI.Text(hd, 10, C.goldDim); t:SetPoint("LEFT", 160 + (i - 1) * 104, 0); t:SetText(a[2]:upper()) end
  local sf, ch = UI.Scroll(p); sf:SetPoint("TOPLEFT", hd, "BOTTOMLEFT", 0, -4); sf:SetPoint("BOTTOMRIGHT", -10, 0)
  p.rows = {}
  function p:Fill()
    local list = {}
    for _, u in ipairs(WRT:GroupUnits()) do local n = UnitName(u); if n then list[#list + 1] = { n, select(2, UnitClass(u)) } end end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    local k = 0
    for _ in pairs(V.answers) do k = k + 1 end
    self.st:SetText(k > 0 and (k .. " de " .. #list .. " llevan Pathwatch Raid Tools.") or "Pulsa «Preguntar a la banda».")
    for _, r in ipairs(self.rows) do r:Hide() end
    for i, e in ipairs(list) do
      local r = self.rows[i]
      if not r then
        r = UI.Row(ch, 24)
        r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 8, 0)
        r.c = {}
        for j = 1, #ADDONS do r.c[j] = UI.Text(r, 11, C.text); r.c[j]:SetPoint("LEFT", 160 + (j - 1) * 104, 0) end
        self.rows[i] = r
      end
      r.n:SetText(e[1]); r.n:SetTextColor(UI.ClassRGB(e[2]))
      local a = V.answers[e[1]]
      for j, ad in ipairs(ADDONS) do
        local v = a and a[ad[1]]
        if not a then r.c[j]:SetText(j == 1 and "|cffff5555no lo lleva|r" or "")
        elseif v == "-" or not v then r.c[j]:SetText("|cff888888-|r")
        else r.c[j]:SetText(v) end
      end
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 26); r:SetPoint("RIGHT", ch, "RIGHT", -4, 0); r:Show()
    end
    sf:SetContentHeight(#list * 26)
  end
end

ns.BandaItems = ns.BandaItems or {}
table.insert(ns.BandaItems, { key = "versiones", name = "Versiones", icon = "Interface\\Icons\\INV_Misc_Gear_02", build = Build, show = function(p) p:Fill() end })
