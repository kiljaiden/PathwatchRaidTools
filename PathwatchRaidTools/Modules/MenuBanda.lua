--[[ Pathwatch Raid Tools - Modules/MenuBanda.lua
     Menú de banda (idea de Kader's Raid Utilities, mejorada): barra flotante con las tareas del líder a un clic:
     disolver, tanque y asistente principal, pase de lista, convertir en banda, marco de banda, quitar marcas,
     cuenta atrás de pull y abrir el Panel. Horizontal o vertical; se mueve arrastrando con el botón derecho.
     (3.0.0) Lleva también los 8 iconos de marca de la barra de Wargames Raid Tools (opción «Iconos de marca»). ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

local MB = P:Module({
  key = "menu", name = "Menú de banda", group = "banda", order = 20,
  icon = "Interface\\Icons\\Ability_Warrior_BattleShout",
  desc = "Barra flotante con las tareas del líder: disolver, tanques, pase de lista, marcas, pull...",
  defaults = { shown = false, vertical = false, size = 30, point = { "TOP", "TOP", 0, -40 }, onlyGroup = true, marks = false },
})
P.RaidMenu = MB
local function mdb() return P.db.menu end

local function Disband()
  UI.Confirm("¿Disolver el grupo? Se expulsa a todos.", function()
    if P:InRaid() then
      for i = 1, GetNumRaidMembers() do local n = GetRaidRosterInfo(i); if n and n ~= P.player then UninviteUnit(n) end end
    else
      for i = 1, GetNumPartyMembers() do UninviteUnit(UnitName("party" .. i)) end
    end
    LeaveParty()
  end)
end

-- Tanque y asistente principal: SetPartyAssignment está protegida en 3.3.5a (si la llama un addon, el juego
-- pide desactivarlo). Por eso esos dos botones son botones seguros del propio juego (tipo "maintank"/"mainassist").
local SECURE = { Tanque = "maintank", Asistente = "mainassist" }

MB.BUTTONS = {
  { "Disolver", "Interface\\Icons\\Ability_Rogue_FeignDeath", "Disolver el grupo", Disband },
  { "Tanque", "Interface\\Icons\\Ability_Warrior_DefensiveStance", "Tanque principal: tu objetivo (otra vez para quitar). Necesitas ser líder o ayudante." },
  { "Asistente", "Interface\\Icons\\Ability_Warrior_OffensiveStance", "Asistente principal: tu objetivo (otra vez para quitar). Necesitas ser líder o ayudante." },
  { "Listos", "Interface\\RAIDFRAME\\ReadyCheck-Ready", "¿Todos listos?", function() DoReadyCheck() end, true },
  { "Banda", "Interface\\Icons\\INV_Misc_GroupLooking", "Convertir en banda", function() if not P:InRaid() then ConvertToRaid() end end },
  { "Marco", "Interface\\Icons\\Spell_Holy_PrayerOfFortitude", "Abrir el marco de banda", function() ToggleFriendsFrame(5) end },
  { "Marcas", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", "Quitar todas las marcas", function()
    for _, u in ipairs(P:Units()) do if GetRaidTargetIndex(u) then SetRaidTarget(u, 0) end end
    if GetRaidTargetIndex("target") then SetRaidTarget("target", 0) end
  end, true },
  { "Pull", "Interface\\Icons\\Ability_Hunter_Pet_Bear", "Cuenta atrás de pull (10 s). Clic derecho: 5 s", function(btn) P:Pull(btn == "RightButton" and 5 or 10) end },
  { "Panel", P.MEDIA .. "Logo", "Abrir el Panel de control", function() P.Hub:Toggle() end, true },
}
-- (3.0.0) la barra de marcas de Wargames Raid Tools vive aquí: 8 iconos para tu objetivo (opción «Iconos de marca»)
local MARKNAMES = { "Estrella", "Círculo", "Diamante", "Triángulo", "Luna", "Cuadrado", "Cruz", "Calavera" }
for i = 1, 8 do
  MB.BUTTONS[#MB.BUTTONS + 1] = { MARKNAMES[i], "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i, "Marca tu objetivo (otra vez para quitarla).", function()
    if UnitExists("target") then SetRaidTarget("target", GetRaidTargetIndex("target") == i and 0 or i) end
  end, true, mark = true }
end

local bar
function MB:Bar()
  if bar then return bar end
  bar = CreateFrame("Frame", "PathwatchRT_MenuBanda", UIParent)
  bar:SetFrameStrata("MEDIUM"); bar:SetClampedToScreen(true); bar:SetMovable(true); bar:EnableMouse(true)
  bar.bg = UI.Tex(bar, "BACKGROUND", C.bg, 0.85); bar.bg:SetAllPoints()
  bar.edge = UI.Border(bar, C.line)
  bar.acc = UI.Tex(bar, "BORDER", C.accent, 1)
  bar:RegisterForDrag("RightButton")
  bar:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
  bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    mdb().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
  end)
  bar.btns = {}
  for i, def in ipairs(MB.BUTTONS) do
    local secure = SECURE[def[1]]
    local b = CreateFrame("Button", secure and ("PathwatchRT_Menu_" .. secure) or nil, bar, secure and "SecureActionButtonTemplate" or nil)
    if secure then
      b:RegisterForClicks("LeftButtonUp")
      b:SetAttribute("type", secure); b:SetAttribute("unit", "target"); b:SetAttribute("action", "toggle")
    else
      b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    b:RegisterForDrag("RightButton")
    b:SetScript("OnDragStart", function() if not InCombatLockdown() then bar:StartMoving() end end)
    b:SetScript("OnDragStop", function() bar:GetScript("OnDragStop")(bar) end)
    b.bg = UI.Tex(b, "BACKGROUND", C.card, 1); b.bg:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetTexture(def[2]); if not def[5] then b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    b.hl = UI.Tex(b, "HIGHLIGHT", C.accent, 0.25); b.hl:SetAllPoints()
    if not secure then b:SetScript("OnClick", function(_, btn) def[4](btn) end) end
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:AddLine(def[1], C.accent[1], C.accent[2], C.accent[3])
      GameTooltip:AddLine(def[3], 1, 1, 1, true); GameTooltip:AddLine("Arrastra con el botón derecho para moverla.", 0.55, 0.6, 0.66, true); GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bar.btns[i] = b
  end
  function bar:Layout()
    if InCombatLockdown() then MB.pending = true return end
    local d = mdb()
    local s, gap = d.size, 3
    local n = 0
    for i, b in ipairs(self.btns) do
      b:ClearAllPoints()
      if MB.BUTTONS[i].mark and not d.marks then b:Hide()
      else
        n = n + 1
        b:SetSize(s, s); b:Show()
        if d.vertical then b:SetPoint("TOP", 0, -4 - (n - 1) * (s + gap)) else b:SetPoint("LEFT", 4 + (n - 1) * (s + gap), 0) end
      end
    end
    local long = 8 + n * s + (n - 1) * gap
    self.acc:ClearAllPoints()
    if d.vertical then self:SetSize(s + 8, long); self.acc:SetPoint("TOPLEFT"); self.acc:SetPoint("TOPRIGHT"); self.acc:SetHeight(2)
    else self:SetSize(long, s + 8); self.acc:SetPoint("TOPLEFT"); self.acc:SetPoint("BOTTOMLEFT"); self.acc:SetWidth(2) end
    self:ClearAllPoints()
    local p = d.point
    self:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  end
  bar:Layout()
  bar:Hide()
  return bar
end

function MB:Update()
  local d = mdb()
  local b = self:Bar()
  -- la barra lleva botones seguros: no se puede mostrar, ocultar ni mover en combate
  if InCombatLockdown() then self.pending = true return end
  UI.Shown(b, P:Active("menu") and d.shown and (not d.onlyGroup or P:InGroup()))
end
function MB:Toggle()
  if InCombatLockdown() then P:Print("el menú de banda no se puede mostrar u ocultar en combate.") return end
  mdb().shown = not mdb().shown
  if mdb().shown and not P:Active("menu") then P:SetEnabled("menu", true) end
  self:Update()
end
function MB.enable() MB:Update() end
function MB.disable() if bar and not InCombatLockdown() then bar:Hide() end end
P:On("PARTY_MEMBERS_CHANGED", function() MB:Update() end)
P:On("RAID_ROSTER_UPDATE", function() MB:Update() end)
P:On("PLAYER_REGEN_ENABLED", function() if MB.pending then MB.pending = nil; MB:Bar():Layout(); MB:Update() end end)
P:Slash({ "menu" }, "muestra u oculta el menú de banda", function() MB:Toggle() end)

function MB.build(page)
  local d = mdb()
  local c = UI.Card(page, "Barra", "Interface\\Icons\\Ability_Warrior_BattleShout")
  c:SetPoint("TOPLEFT"); c:SetPoint("RIGHT", page, "CENTER", -7, 0); c:SetHeight(340)
  local y = -46
  for _, o in ipairs({
    { "Mostrar la barra", nil, "shown" },
    { "Solo en grupo o banda", nil, "onlyGroup" },
    { "Vertical", nil, "vertical" },
    { "Iconos de marca", "Los 8 iconos para marcar a tu objetivo (la barra de marcas de antes).", "marks" },
  }) do
    local t = UI.Toggle(c, o[1], o[2], function() return d[o[3]] end, function(v) d[o[3]] = v; MB:Bar():Layout(); MB:Update() end)
    t:SetPoint("TOPLEFT", 16, y); t:SetPoint("RIGHT", -16, 0); y = y - t:GetHeight() - 10
    page.t = page.t or {}; page.t[#page.t + 1] = t
  end
  local l = UI.Label(c, "Tamaño de los botones"); l:SetPoint("TOPLEFT", 16, y - 6)
  local s = UI.Slider(c, 200, 20, 48, 2, d.size, function(v) d.size = v; MB:Bar():Layout() end); s:SetPoint("TOPLEFT", 16, y - 24)
  local r = UI.Button(c, "Volver a su sitio", 150, 26, "ghost", function() d.point = { "TOP", "TOP", 0, -40 }; MB:Bar():Layout() end)
  r:SetPoint("BOTTOMLEFT", 16, 16)
  local h = UI.Card(page, "Botones", "Interface\\Icons\\INV_Misc_Note_01")
  h:SetPoint("TOPLEFT", c, "TOPRIGHT", 14, 0); h:SetPoint("BOTTOMRIGHT")
  local yy = -46
  for _, def in ipairs(MB.BUTTONS) do
    if def.mark then break end
    local ic = h:CreateTexture(nil, "ARTWORK"); ic:SetSize(22, 22); ic:SetPoint("TOPLEFT", 16, yy); ic:SetTexture(def[2])
    if not def[5] then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    local t = UI.Text(h, 11, C.text); t:SetPoint("LEFT", ic, "RIGHT", 10, 0); t:SetPoint("RIGHT", h, "RIGHT", -16, 0)
    t:SetText(def[1] .. "  |cff8c99a8" .. def[3] .. "|r")
    yy = yy - 30
  end
end
function MB.show(page) for _, t in ipairs(page.t or {}) do t:Refresh() end end
function MB.status() return mdb().shown and "Visible" or "Oculto" end
