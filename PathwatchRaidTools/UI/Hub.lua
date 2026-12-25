--[[ Pathwatch Raid Tools - UI/Hub.lua
     El Panel de control: barra lateral (logo, buscador, secciones con estado de cada módulo y ficha del jugador),
     barra superior (título de la página, interruptor del módulo, estado del grupo y accesos rápidos) y la página. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local M = P.MEDIA

local H = {}
P.Hub = H
local RAIL_W, TOP_H = 236, 68
local f

H.GROUPS = {
  { "panel", "Panel" }, { "amenaza", "Medidor de amenaza" }, { "planes", "Planes de jefe" }, { "notas", "Notas y mazmorras" },
  { "banda", "Banda" }, { "botin", "Botín" }, { "reclutar", "Reclutar" }, { "combate", "Combate" }, { "avisos", "Avisos" },
  { "personaje", "Personaje" }, { "rastreador", "Rastreador" }, { "ajustes", "Ajustes" },
}

-------------------------------------------------------------------------------
-- Barra lateral
-------------------------------------------------------------------------------
local function NavRow(parent)
  local r = CreateFrame("Button", nil, parent)
  r:SetHeight(30)
  r.sel = UI.Tex(r, "BACKGROUND", C.accent, 0.13); r.sel:SetAllPoints(); r.sel:Hide()
  r.bar = UI.Tex(r, "ARTWORK", C.accent); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(3); r.bar:Hide()
  r.hl = UI.Tex(r, "BORDER", { 1, 1, 1 }, 0.045); r.hl:SetAllPoints(); r.hl:Hide()
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 14, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.text = UI.Text(r, 12, C.text); r.text:SetPoint("LEFT", r.icon, "RIGHT", 10, 0); r.text:SetPoint("RIGHT", -28, 0)
  r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetTexture(M .. "Circle"); r.dot:SetSize(7, 7); r.dot:SetPoint("RIGHT", -14, 0)
  r.label = UI.Label(r, ""); r.label:SetPoint("BOTTOMLEFT", 14, 5)
  r:SetScript("OnEnter", function(self)
    if self.m then
      self.hl:Show()
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.m.name, C.accent[1], C.accent[2], C.accent[3])
      if self.m.desc then GameTooltip:AddLine(self.m.desc, 1, 1, 1, true) end
      local ced = P:CededTo(self.m.key)
      if ced then GameTooltip:AddLine("Lo lleva " .. ced .. " (se puede forzar).", 0.58, 0.48, 1, true)
      elseif not self.m.core and not P:Enabled(self.m.key) then GameTooltip:AddLine("Apagado.", 0.55, 0.6, 0.66) end
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
  r:SetScript("OnClick", function(self) if self.m then H:Open(self.m.key) end end)
  return r
end

function H:RefreshNav()
  if not f then return end
  local rail = f.rail
  local q = (rail.search:GetText() or ""):lower()
  local y, i = 0, 0
  local function row()
    i = i + 1
    local r = rail.rows[i] or NavRow(rail.list)
    rail.rows[i] = r
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", rail.list, "RIGHT", 0, 0)
    r.icon:Hide(); r.text:Hide(); r.dot:Hide(); r.label:Hide(); r.sel:Hide(); r.bar:Hide(); r.m = nil
    r:Show()
    return r
  end
  for _, g in ipairs(self.GROUPS) do
    local list = {}
    for _, m in ipairs(P.modules) do
      if m.group == g[1] and not m.hidden then
        if q == "" or m.name:lower():find(q, 1, true) or (m.desc and m.desc:lower():find(q, 1, true)) then list[#list + 1] = m end
      end
    end
    if #list > 0 then
      local r = row(); r:SetHeight(26); r.label:SetText(g[2]:upper()); r.label:Show()
      y = y + 26
      for _, m in ipairs(list) do
        r = row(); r:SetHeight(30); r.m = m
        r.icon:SetTexture(m.icon); r.icon:Show()
        r.text:SetText(m.name); r.text:Show()
        local on = self.cur == m.key
        r.text:SetTextColor(on and 1 or C.text[1] * 0.92, on and 1 or C.text[2] * 0.92, on and 1 or C.text[3] * 0.92)
        UI.Shown(r.sel, on); UI.Shown(r.bar, on)
        if not m.core then
          local c = P:CededTo(m.key) and C.violet or (P:Enabled(m.key) and C.good or C.faint)
          r.dot:SetVertexColor(c[1], c[2], c[3]); r.dot:Show()
        end
        y = y + 31
      end
      y = y + 4
    end
  end
  for k = i + 1, #rail.rows do rail.rows[k]:Hide() end
  rail.sf:SetContentHeight(y)
end

-------------------------------------------------------------------------------
-- Construcción
-------------------------------------------------------------------------------
local function QuickButton(parent, icon, tip, fn)
  local b = UI.Button(parent, "", 30, 30, "ghost", fn)
  b:SetIcon(icon, 18)
  b.tip = tip
  return b
end

local function Build()
  f = CreateFrame("Frame", "PathwatchRaidToolsHub", UIParent)
  H.frame = f
  f:SetFrameStrata("HIGH"); f:SetToplevel(true); f:SetClampedToScreen(true)
  f:SetMovable(true); f:SetResizable(true); f:SetMinResize(980, 620); f:SetMaxResize(1700, 1150)
  f:EnableMouse(true); f:Hide()
  tinsert(UISpecialFrames, "PathwatchRaidToolsHub")
  f.bg = UI.Tex(f, "BACKGROUND", C.bg, 1); f.bg:SetAllPoints()
  f.edge = UI.Border(f, C.lineHi)
  UI.Shadow(f, 16)

  -- barra lateral
  local rail = CreateFrame("Frame", nil, f)
  rail:SetPoint("TOPLEFT", 1, -1); rail:SetPoint("BOTTOMLEFT", 1, 1); rail:SetWidth(RAIL_W)
  rail.bg = UI.Tex(rail, "BACKGROUND", C.rail, 1); rail.bg:SetAllPoints()
  rail.vline = UI.Tex(rail, "BORDER", C.line, 1); rail.vline:SetPoint("TOPRIGHT"); rail.vline:SetPoint("BOTTOMRIGHT"); rail.vline:SetWidth(1)
  rail:EnableMouse(true); rail:RegisterForDrag("LeftButton")
  rail:SetScript("OnDragStart", function() f:StartMoving() end)
  rail:SetScript("OnDragStop", function() f:StopMovingOrSizing(); H:SavePos() end)
  rail.logo = rail:CreateTexture(nil, "ARTWORK"); rail.logo:SetTexture(M .. "Logo"); rail.logo:SetSize(44, 44); rail.logo:SetPoint("TOPLEFT", 14, -14)
  rail.name = UI.Text(rail, 17, C.text); rail.name:SetPoint("TOPLEFT", rail.logo, "TOPRIGHT", 10, -5); rail.name:SetText("Pathwatch")
  rail.sub = UI.Text(rail, 10, C.accent); rail.sub:SetPoint("TOPLEFT", rail.name, "BOTTOMLEFT", 1, -3); rail.sub:SetText("RAID TOOLS")
  rail.search = UI.Edit(rail, RAIL_W - 28, 26, "Buscar herramienta...")
  rail.search:SetPoint("TOPLEFT", 14, -72)
  rail.search.onChange = function() H:RefreshNav() end
  rail.search.onEnter = function(e)
    local q = (e:GetText() or ""):lower()
    for _, m in ipairs(P.modules) do
      if q ~= "" and not m.hidden and m.name:lower():find(q, 1, true) then H:Open(m.key) return end
    end
  end
  rail.sf, rail.list = UI.Scroll(rail)
  rail.sf:SetPoint("TOPLEFT", 0, -110); rail.sf:SetPoint("BOTTOMRIGHT", -8, 70)
  rail.rows = {}
  -- ficha del jugador
  local me = CreateFrame("Frame", nil, rail)
  me:SetPoint("BOTTOMLEFT", 10, 10); me:SetPoint("BOTTOMRIGHT", -10, 10); me:SetHeight(50)
  me.bg = UI.Tex(me, "BACKGROUND", C.card, 1); me.bg:SetAllPoints(); me.edge = UI.Border(me, C.line)
  me.icon = me:CreateTexture(nil, "ARTWORK"); me.icon:SetSize(30, 30); me.icon:SetPoint("LEFT", 10, 0)
  me.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
  me.name = UI.Text(me, 12, C.text); me.name:SetPoint("TOPLEFT", me.icon, "TOPRIGHT", 10, -1)
  me.role = UI.Text(me, 10, C.dim); me.role:SetPoint("TOPLEFT", me.name, "BOTTOMLEFT", 0, -3)
  me.ver = UI.Text(me, 9, C.faint); me.ver:SetPoint("BOTTOMRIGHT", -8, 6); me.ver:SetText("v" .. P.version)
  rail.me = me
  f.rail = rail

  -- barra superior
  local top = CreateFrame("Frame", nil, f)
  top:SetPoint("TOPLEFT", RAIL_W + 1, -1); top:SetPoint("TOPRIGHT", -1, -1); top:SetHeight(TOP_H)
  top.art = top:CreateTexture(nil, "BACKGROUND"); top.art:SetTexture(M .. "Hero"); top.art:SetAllPoints(); top.art:SetAlpha(0.55)
  top.line = UI.Tex(top, "BORDER", C.line, 1); top.line:SetPoint("BOTTOMLEFT"); top.line:SetPoint("BOTTOMRIGHT"); top.line:SetHeight(1)
  top:EnableMouse(true); top:RegisterForDrag("LeftButton")
  top:SetScript("OnDragStart", function() f:StartMoving() end)
  top:SetScript("OnDragStop", function() f:StopMovingOrSizing(); H:SavePos() end)
  top.icon = top:CreateTexture(nil, "ARTWORK"); top.icon:SetSize(30, 30); top.icon:SetPoint("LEFT", 22, 0); top.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  top.title = UI.Text(top, 18, C.text); top.title:SetPoint("TOPLEFT", top.icon, "TOPRIGHT", 12, 1)
  top.desc = UI.Text(top, 10, C.dim); top.desc:SetPoint("TOPLEFT", top.title, "BOTTOMLEFT", 0, -4); top.desc:SetWidth(420)
  top.close = UI.Button(top, "X", 30, 30, "ghost", function() f:Hide() end); top.close:SetPoint("RIGHT", -16, 0)
  top.menu = QuickButton(top, "Interface\\Icons\\Ability_Warrior_BattleShout", { "Menú de banda", "Barra flotante con disolver, pase de lista, tanques y más." },
    function() if P.RaidMenu then P.RaidMenu:Toggle() end end)
  top.menu:SetPoint("RIGHT", top.close, "LEFT", -6, 0)
  top.pull = QuickButton(top, "Interface\\Icons\\Ability_Hunter_Pet_Bear", { "Cuenta atrás de pull (10 s)", "Usa la de DBM si está; si no, la anuncia en banda." },
    function() P:Pull(10) end)
  top.pull:SetPoint("RIGHT", top.menu, "LEFT", -6, 0)
  top.ready = QuickButton(top, "Interface\\RAIDFRAME\\ReadyCheck-Ready", { "¿Todos listos?", "Lanza el pase de lista." }, function() DoReadyCheck() end)
  top.ready.icon:SetTexCoord(0, 1, 0, 1)
  top.ready:SetPoint("RIGHT", top.pull, "LEFT", -6, 0)
  top.group = UI.Chip(top, "", C.dim); top.group:SetPoint("RIGHT", top.ready, "LEFT", -14, 0)
  -- interruptor del módulo y aviso de cesión
  top.modSwitch = UI.Switch(top, true, function(on) if H.cur then P:SetEnabled(H.cur, on); H:RefreshTop(); H:RefreshNav() end end)
  top.modSwitch:SetPoint("RIGHT", top.group, "LEFT", -18, 0)
  top.modLabel = UI.Text(top, 10, C.dim); top.modLabel:SetPoint("RIGHT", top.modSwitch, "LEFT", -6, 0)
  top.force = UI.Button(top, "Usar aquí igualmente", 150, 22, "ghost", function()
    if H.cur then P:SetForced(H.cur, true); H:RefreshTop(); H:RefreshNav(); H:Open(H.cur) end
  end)
  top.force:SetPoint("RIGHT", top.group, "LEFT", -18, 0)
  f.top = top

  -- cuerpo
  local body = CreateFrame("Frame", nil, f)
  body:SetPoint("TOPLEFT", RAIL_W + 21, -(TOP_H + 18)); body:SetPoint("BOTTOMRIGHT", -20, 18)
  f.body = body
  -- aviso de módulo cedido o apagado (tapa la página)
  local cover = CreateFrame("Frame", nil, body)
  cover:SetAllPoints(); cover:SetFrameLevel(body:GetFrameLevel() + 30); cover:EnableMouse(true); cover:Hide()
  cover.bg = UI.Tex(cover, "BACKGROUND", C.bg, 0.92); cover.bg:SetAllPoints()
  cover.card = UI.Card(cover); cover.card:SetSize(460, 150); cover.card:SetPoint("CENTER", 0, 40)
  cover.title = UI.Text(cover.card, 15, C.text); cover.title:SetPoint("TOP", 0, -24)
  cover.text = UI.Text(cover.card, 11, C.dim); cover.text:SetPoint("TOP", cover.title, "BOTTOM", 0, -10); cover.text:SetWidth(400); cover.text:SetJustifyH("CENTER")
  cover.btn = UI.Button(cover.card, "", 180, 28, "primary"); cover.btn:SetPoint("BOTTOM", 0, 20)
  f.cover = cover

  -- tamaño
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(14, 14); grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip.t = UI.Tex(grip, "OVERLAY", C.lineHi, 1); grip.t:SetPoint("BOTTOMRIGHT"); grip.t:SetSize(10, 2)
  grip.t2 = UI.Tex(grip, "OVERLAY", C.lineHi, 1); grip.t2:SetPoint("BOTTOMRIGHT"); grip.t2:SetSize(2, 10)
  grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); H:SavePos() end)

  f:SetScript("OnSizeChanged", function() local p = H.pages[H.cur or ""]; if p and p.OnResize then P.Safe(p.OnResize, p) end end)
  f:SetScript("OnShow", function() PlaySound("igCharacterInfoOpen"); H:RefreshTop(); H:RefreshNav() end)
  f:SetScript("OnHide", function() PlaySound("igCharacterInfoClose") end)
  f.ticker = 0
  f:SetScript("OnUpdate", function(self, el)
    self.ticker = self.ticker + el
    if self.ticker < 1 then return end
    self.ticker = 0
    H:RefreshTop(true)
    local p = H.pages[H.cur or ""]
    if p and p.OnTick then P.Safe(p.OnTick, p) end
  end)

  H.pages = {}
  H:RestorePos()
  P:Listen("MODULES", function() if f:IsShown() then H:RefreshNav(); H:RefreshTop() end end)
end

-------------------------------------------------------------------------------
-- Estado de la barra superior y de la ficha
-------------------------------------------------------------------------------
function H:RefreshTop(light)
  if not f then return end
  local top = f.top
  local n = P:GroupSize()
  local txt, col
  if P:InRaid() then txt, col = ("Banda · %d"):format(n), C.accent
  elseif P:InGroup() then txt, col = ("Grupo · %d"):format(n), C.good
  else txt, col = "Solo", C.dim end
  if P:InGroup() then txt = txt .. (P:IsLeader() and "  ·  Líder" or (P:IsPromoted() and "  ·  Ayudante" or "")) end
  top.group:Set(txt, col)
  local me = f.rail.me
  local _, class = UnitClass("player")
  me.name:SetText(P:ClassHex(class) .. (P.player or "") .. "|r")
  local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
  if coords then me.icon:SetTexCoord(unpack(coords)) end
  local zone = GetRealZoneText() or ""
  me.role:SetText(zone)
  if light then return end
  local m = P.byKey[self.cur or ""]
  if not m then return end
  top.icon:SetTexture(m.icon); top.title:SetText(m.name); top.desc:SetText(m.desc or "")
  local ced = P:CededTo(m.key)
  UI.Shown(top.modSwitch, not m.core and not ced); UI.Shown(top.modLabel, not m.core and not ced)
  UI.Shown(top.force, ced and true or false)
  if not m.core then
    top.modSwitch:SetChecked(P:Enabled(m.key))
    top.modLabel:SetText(P:Enabled(m.key) and "Activo" or "Apagado")
  end
  local cover = f.cover
  if ced then
    cover.title:SetText("Lo lleva " .. ced)
    cover.text:SetText("Para no repetir funciones en la comunidad, esta herramienta la hace " .. ced .. ". Puedes usarla aquí igualmente.")
    cover.btn.text:SetText("Usar aquí igualmente")
    cover.btn:SetScript("OnClick", function() P:SetForced(m.key, true); H:Open(m.key) end)
    cover:Show()
  elseif not m.core and not P:Enabled(m.key) then
    cover.title:SetText(m.name .. " está apagado")
    cover.text:SetText("Enciéndelo para que funcione y puedas configurarlo.")
    cover.btn.text:SetText("Encender")
    cover.btn:SetScript("OnClick", function() P:SetEnabled(m.key, true); H:Open(m.key) end)
    cover:Show()
  else
    cover:Hide()
  end
end

-------------------------------------------------------------------------------
-- Posición
-------------------------------------------------------------------------------
function H:SavePos()
  local d = P.db.hub
  d.w, d.h = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)
  local p, _, rp, x, y = f:GetPoint(1)
  d.p, d.rp, d.x, d.y = p, rp, x, y
end
function H:RestorePos()
  local d = P.db.hub
  f:SetSize(d.w or 1180, d.h or 740)
  f:SetScale(d.scale or 1)
  f.bg:SetAlpha(d.alpha or 0.97)
  f:ClearAllPoints()
  if d.p then f:SetPoint(d.p, UIParent, d.rp, d.x, d.y) else f:SetPoint("CENTER", 0, 10) end
end
function H:ResetPos()
  local d = P.db.hub
  d.w, d.h, d.p, d.scale = 1180, 740, nil, 1
  if f then self:RestorePos() end
end

-------------------------------------------------------------------------------
-- Páginas
-------------------------------------------------------------------------------
--- Abre una herramienta; los argumentos de más llegan a su show (p. ej. la ficha de una mazmorra).
function H:Open(key, ...)
  if not f then Build() end
  local m = P.byKey[key or ""] or P.byKey[P.db.hub.last or ""] or P.byKey.inicio
  if not m then return end
  local old = self.pages[self.cur or ""]
  if old and old.OnLeave and self.cur ~= m.key then P.Safe(old.OnLeave, old) end
  self.cur = m.key
  P.db.hub.last = m.key
  local page = self.pages[m.key]
  if not page then
    page = CreateFrame("Frame", nil, f.body)
    page:SetAllPoints(f.body)
    page.m = m
    self.pages[m.key] = page
    if m.build then P.Safe(m.build, page, m) end
  end
  for k, p in pairs(self.pages) do if k ~= m.key then p:Hide() end end
  f:Show()
  page:Show()
  if m.show then P.Safe(m.show, page, ...) end
  self:RefreshTop()
  self:RefreshNav()
end

function H:Toggle()
  if f and f:IsShown() then f:Hide() else self:Open() end
end
function H:IsShown() return f and f:IsShown() end
--- Vuelve a pintar la página actual si es la de ese módulo.
function H:Refresh(key)
  if not f or not f:IsShown() or (key and key ~= self.cur) then return end
  local m, page = P.byKey[self.cur], self.pages[self.cur]
  if m and page and m.show then P.Safe(m.show, page) end
end

-------------------------------------------------------------------------------
-- Cuenta atrás de pull (DBM si está; si no, propia por el chat)
-------------------------------------------------------------------------------
function P:Pull(sec)
  sec = tonumber(sec) or 10
  if SlashCmdList and SlashCmdList.DEADLYBOSSMODS and DBM then
    SlashCmdList.DEADLYBOSSMODS("pull " .. sec)
    return
  end
  if not self:InGroup() then self:Print("necesitas grupo para la cuenta atrás.") return end
  local chan = self:IsPromoted() and self:InRaid() and "RAID_WARNING" or "GROUP"
  self:Say(("Pull en %d"):format(sec), chan)
  for i = 1, math.min(5, sec - 1) do
    self:After(sec - i, function() self:Say(tostring(i), chan) end)
  end
  self:After(sec, function() self:Say("¡A por él!", chan) end)
end
P:Slash({ "pull" }, "[segundos]  cuenta atrás de pull", function(r) P:Pull(r) end)
