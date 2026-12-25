--[[ Pathwatch Raid Tools - Modules/Inicio.lua
     Portada del Panel de control: saludo con accesos rápidos, cifras de la banda, todas las herramientas
     en losetas con su estado e interruptor, y la actividad reciente. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

local I = P:Module({
  key = "inicio", name = "Inicio", group = "panel", order = 1, core = true,
  icon = P.MEDIA .. "Logo",
  desc = "Resumen de la banda, todas las herramientas y lo último que ha pasado.",
})

local function Stat(parent, title, icon)
  local c = UI.Card(parent)
  c:SetHeight(84)
  c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(34, 34); c.icon:SetPoint("TOPLEFT", 14, -14); c.icon:SetTexture(icon); c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.label = UI.Label(c, title); c.label:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 12, -1)
  c.value = UI.Text(c, 15, C.text); c.value:SetPoint("TOPLEFT", c.label, "BOTTOMLEFT", 0, -5); c.value:SetPoint("RIGHT", -12, 0)
  c.sub = UI.Text(c, 10, C.dim); c.sub:SetPoint("BOTTOMLEFT", 14, 12); c.sub:SetPoint("RIGHT", -12, 0)
  c.btn = CreateFrame("Button", nil, c); c.btn:SetAllPoints()
  c.btn:SetScript("OnEnter", function() c.edge:SetColor(C.accentDim) end)
  c.btn:SetScript("OnLeave", function() c.edge:SetColor(C.line) end)
  return c
end

local function Tile(parent)
  local t = CreateFrame("Button", nil, parent)
  t:SetHeight(72)
  t.bg = UI.Tex(t, "BACKGROUND", C.card, 0.96); t.bg:SetAllPoints()
  t.edge = UI.Border(t, C.line)
  t.icon = t:CreateTexture(nil, "ARTWORK"); t.icon:SetSize(30, 30); t.icon:SetPoint("TOPLEFT", 12, -12); t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  t.name = UI.Text(t, 12, C.text); t.name:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 10, -1); t.name:SetPoint("RIGHT", -52, 0)
  t.st = UI.Text(t, 10, C.dim); t.st:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -4); t.st:SetPoint("RIGHT", -12, 0)
  t.sw = UI.Switch(t, true, function(on) if t.m then P:SetEnabled(t.m.key, on) end end); t.sw:SetPoint("TOPRIGHT", -10, -12)
  t.ced = UI.Chip(t, "", C.violet); t.ced:SetPoint("BOTTOMRIGHT", -8, 8)
  t:SetScript("OnEnter", function(self)
    self.bg:SetVertexColor(C.cardHi[1], C.cardHi[2], C.cardHi[3], 1); self.edge:SetColor(C.accentDim)
    if self.m and self.m.desc then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.m.name, C.accent[1], C.accent[2], C.accent[3]); GameTooltip:AddLine(self.m.desc, 1, 1, 1, true); GameTooltip:Show() end
  end)
  t:SetScript("OnLeave", function(self) self.bg:SetVertexColor(C.card[1], C.card[2], C.card[3], 0.96); self.edge:SetColor(C.line); GameTooltip:Hide() end)
  t:SetScript("OnClick", function(self) if self.m then P.Hub:Open(self.m.key) end end)
  return t
end

function I.build(page)
  local sf, child = UI.Scroll(page)
  sf:SetPoint("TOPLEFT"); sf:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -320, 0)
  page.sf, page.child = sf, child

  -- saludo
  local hero = UI.Card(child)
  hero:SetPoint("TOPLEFT"); hero:SetPoint("RIGHT", -6, 0); hero:SetHeight(110)
  hero.art = hero:CreateTexture(nil, "BORDER"); hero.art:SetTexture(P.MEDIA .. "Hero"); hero.art:SetPoint("TOPLEFT", 1, -1); hero.art:SetPoint("BOTTOMRIGHT", -1, 1); hero.art:SetAlpha(0.7)
  hero.hi = UI.Text(hero, 20, C.text); hero.hi:SetPoint("TOPLEFT", 20, -18)
  hero.sub = UI.Text(hero, 11, C.dim); hero.sub:SetPoint("TOPLEFT", hero.hi, "BOTTOMLEFT", 0, -5)
  local qb = UI.ButtonRow(hero, {
    { "Medidor de amenaza", "primary", function() if P.Agro then P.Agro:Toggle() end end },
    { "Pase de lista", "ghost", function() DoReadyCheck() end },
    { "Pull 10", "ghost", function() P:Pull(10) end },
    { "Menú de banda", "ghost", function() P.RaidMenu:Toggle() end },
    { "Anunciar botín", "ghost", function() if P.Botin then P.Botin:SpamLoot() end end },
    { "Invitar hermandad", "ghost", function() P.Hub:Open("invitar") end },
  }, 26)
  qb[1]:SetPoint("BOTTOMLEFT", 20, 16)
  hero.logo = hero:CreateTexture(nil, "ARTWORK"); hero.logo:SetTexture(P.MEDIA .. "Logo"); hero.logo:SetSize(100, 100); hero.logo:SetPoint("RIGHT", -10, 0)
  page.hero = hero

  -- cifras
  page.stats = {}
  local defs = {
    { "agro", "Amenaza", "Interface\\Icons\\Ability_Warrior_DefensiveStance" },
    { "registro", "Banda actual", "Interface\\Icons\\INV_Misc_Book_09" },
    { "botin", "Botín", "Interface\\Icons\\INV_Misc_Coin_02" },
    { "cd", "Enfriamientos", "Interface\\Icons\\Spell_Nature_Reincarnation" },
  }
  for i, d in ipairs(defs) do
    local s = Stat(child, d[2], d[3])
    s.key = d[1]
    s.btn:SetScript("OnClick", function() P.Hub:Open(d[1]) end)
    page.stats[i] = s
  end
  page.toolsLabel = UI.Label(child, "Herramientas")
  page.tiles = {}

  -- actividad
  local act = UI.Card(page, "Actividad", "Interface\\Icons\\INV_Misc_PocketWatch_01")
  act:SetPoint("TOPRIGHT"); act:SetPoint("BOTTOMRIGHT"); act:SetWidth(306)
  page.act = UI.List(act, 40, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("TOPLEFT", 8, -9); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.t = UI.Text(r, 11, C.text); r.t:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1); r.t:SetPoint("RIGHT", -8, 0); r.t:SetHeight(14)
    r.w = UI.Text(r, 9, C.faint); r.w:SetPoint("TOPLEFT", r.t, "BOTTOMLEFT", 0, -3)
  end, function(r, e) r.icon:SetTexture(e.icon or (P.MEDIA .. "Logo")); r.t:SetText(e.text); r.w:SetText(UI.Ago(e.t)) end)
  page.act:SetPoint("TOPLEFT", 12, -44); page.act:SetPoint("BOTTOMRIGHT", -18, 12)
  page.act:SetEmpty("Aquí saldrá lo que vaya pasando:\njefes, botín, invitaciones, pulls...")

  function page:Layout()
    local w = math.max(400, self.sf:GetWidth() - 6)
    local gap = 12
    local sw = (w - gap * 3) / 4
    for i, s in ipairs(self.stats) do
      s:ClearAllPoints(); s:SetWidth(sw); s:SetPoint("TOPLEFT", (i - 1) * (sw + gap), -124)
    end
    self.toolsLabel:ClearAllPoints(); self.toolsLabel:SetPoint("TOPLEFT", 2, -226)
    local cols = w > 760 and 3 or 2
    local tw = (w - gap * (cols - 1)) / cols
    local y, k = -244, 0
    for _, m in ipairs(P.modules) do
      if not m.core and not m.hidden then
        k = k + 1
        local t = self.tiles[k] or Tile(self.child)
        self.tiles[k] = t
        t.m = m
        local col = (k - 1) % cols
        local row = math.floor((k - 1) / cols)
        t:ClearAllPoints(); t:SetWidth(tw); t:SetPoint("TOPLEFT", col * (tw + gap), y - row * (72 + gap))
        t:Show()
      end
    end
    for i = k + 1, #self.tiles do self.tiles[i]:Hide() end
    local rows = math.ceil(k / cols)
    self.sf:SetContentHeight(244 + rows * (72 + gap) + 10)
  end
  page.OnResize = function(p) p:Layout() end
  page.OnTick = function(p) I.show(p, true) end
end

function I.show(page, light)
  if not light then page:Layout() end
  local h = page.hero
  local hour = tonumber(date("%H"))
  local greet = hour < 6 and "Buenas noches" or (hour < 13 and "Buenos días" or (hour < 21 and "Buenas tardes" or "Buenas noches"))
  h.hi:SetText(greet .. ", " .. P:ClassHex(select(2, UnitClass("player"))) .. P.player .. "|r")
  local zone, kind, size, heroic = P:InstanceInfo()
  local where = (kind == "raid" or kind == "party") and (zone .. (size and (" " .. size) or "") .. (heroic and " heroica" or "")) or (GetRealZoneText() or "")
  h.sub:SetText(("%s  ·  %s"):format(P:InRaid() and ("Banda de " .. P:GroupSize()) or (P:InGroup() and ("Grupo de " .. P:GroupSize()) or "Sin grupo"), where))
  for _, s in ipairs(page.stats) do
    local m = P.byKey[s.key]
    local active = P:Active(s.key)
    local ced = P:CededTo(s.key)
    s.value:SetText(ced and ("|cff947affLo lleva " .. ced .. "|r") or (active and m.status and m.status() or "|cff5c6470Apagado|r"))
    s.sub:SetText(m.name)
  end
  for _, t in ipairs(page.tiles) do
    local m = t.m
    if m and t:IsShown() then
      t.icon:SetTexture(m.icon); t.name:SetText(m.name)
      local ced = P:CededTo(m.key)
      t.sw:SetChecked(P:Enabled(m.key)); UI.Shown(t.sw, not ced)
      if ced then t.ced:Set(ced, C.violet); t.ced:Show() else t.ced:Hide() end
      local on = P:Active(m.key)
      t.st:SetText(on and (m.status and m.status() or "Activo") or (ced and "Cedido" or "Apagado"))
      t.icon:SetDesaturated(not on); t.name:SetTextColor(on and C.text[1] or C.dim[1], on and C.text[2] or C.dim[2], on and C.text[3] or C.dim[3])
    end
  end
  if not light then page.act:SetData(P.db.activity) end
end

P:Listen("ACTIVITY", function() local p = P.Hub.pages and P.Hub.pages.inicio; if p and P.Hub.cur == "inicio" and P.Hub:IsShown() then p.act:SetData(P.db.activity) end end)
