--[[ Pathwatch Raid Tools - Wargames/Puente.lua
     (3.0.0) Cada herramienta que viene de Wargames Raid Tools es ahora un módulo más del Panel de Pathwatch:
     su página se construye dentro del cuerpo del Panel, sale en la barra lateral con su punto de estado, se
     enciende y se apaga con el interruptor de arriba y cede a su addon dueño si está cargado (Reglas ->
     Wargames Reglas, Bendiciones -> Wargames Pally Power). La Nota de banda trae su propio menú de notas. ]]
local _, ns = ...
local P = ns.P
local WRT = ns.WRT
local PUI = P.UI
local PC = PUI.C
local UI = WRT.UI
local C = UI.C


local function ItemByKey(list, key) for _, it in ipairs(list or {}) do if it.key == key then return it end end end

-------------------------------------------------------------------------------
-- Página de una sola herramienta
-------------------------------------------------------------------------------
local function Single(item)
  return function(page)
    local inner = CreateFrame("Frame", nil, page)
    inner:SetAllPoints(page)
    page.inner = inner
    if item.build then P.Safe(item.build, inner, item) end
    page.OnResize = function() if inner.OnResize then P.Safe(inner.OnResize, inner) end end
    page.OnLeave = function() if inner.OnLeave then P.Safe(inner.OnLeave, inner) end end
  end, function(page, ...)
    if item.show and page.inner then P.Safe(item.show, page.inner, item, ...) end
  end
end

-------------------------------------------------------------------------------
-- Página con menú propio (Nota de banda)
-------------------------------------------------------------------------------
local SIDE_W = 200
local hosts = {}

local function SideRow(host)
  local r = CreateFrame("Button", nil, host.list)
  r:SetHeight(28)
  r.sel = PUI.Tex(r, "BACKGROUND", PC.accent, 0.13); r.sel:SetAllPoints(); r.sel:Hide()
  r.bar = PUI.Tex(r, "ARTWORK", PC.accent); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(3); r.bar:Hide()
  r.hl = PUI.Tex(r, "BORDER", { 1, 1, 1 }, 0.045); r.hl:SetAllPoints(); r.hl:Hide()
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 10, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.text = PUI.Text(r, 12, PC.text); r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.text:SetPoint("RIGHT", -8, 0); r.text:SetJustifyH("LEFT")
  r.label = PUI.Label(r, ""); r.label:SetPoint("BOTTOMLEFT", 10, 4)
  r.line = PUI.Tex(r, "ARTWORK", PC.line, 1); r.line:SetHeight(1); r.line:SetPoint("LEFT", 6, 0); r.line:SetPoint("RIGHT", -6, 0)
  r:SetScript("OnEnter", function(self)
    if self.item and not self.item.sep and not self.item.label then self.hl:Show() end
    if self.item and self.item.tip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(self.item.name, PC.accent[1], PC.accent[2], PC.accent[3])
      GameTooltip:AddLine(self.item.tip, 1, 1, 1, true); GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
  r:SetScript("OnClick", function(self)
    local it = self.item
    if not it or it.sep or it.label then return end
    if it.onClick then it.onClick(it) return end
    host:Select(it.key)
  end)
  return r
end

local function NewHost(tab, page)
  local host = { tab = tab, page = page, pages = {}, rows = {} }
  local side = CreateFrame("Frame", nil, page)
  side:SetPoint("TOPLEFT"); side:SetPoint("BOTTOMLEFT"); side:SetWidth(SIDE_W)
  side.bg = PUI.Tex(side, "BACKGROUND", PC.card, 1); side.bg:SetAllPoints()
  side.edge = PUI.Border(side, PC.line)
  host.sf, host.list = PUI.Scroll(side)
  host.sf:SetPoint("TOPLEFT", 0, -6); host.sf:SetPoint("BOTTOMRIGHT", -8, 6)
  host.side = side
  local body = CreateFrame("Frame", nil, page)
  host.body = body
  function host:SetFull(full)
    body:ClearAllPoints()
    if full then side:Hide(); body:SetPoint("TOPLEFT") else side:Show(); body:SetPoint("TOPLEFT", side, "TOPRIGHT", 16, 0) end
    body:SetPoint("BOTTOMRIGHT")
  end
  function host:Items()
    local items = self.tab.items
    if type(items) == "function" then items = items() end
    return items or {}
  end
  function host:RefreshSide()
    local y = 0
    local items = {}
    for _, it in ipairs(self:Items()) do if not it.hiddenItem then items[#items + 1] = it end end
    for i, it in ipairs(items) do
      local r = self.rows[i] or SideRow(self)
      self.rows[i] = r
      r.item = it
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", self.list, "RIGHT", 0, 0)
      r.icon:Hide(); r.text:Hide(); r.label:Hide(); r.line:Hide(); r.sel:Hide(); r.bar:Hide()
      if it.sep then r:SetHeight(12); r.line:Show()
      elseif it.label then r:SetHeight(24); r.label:SetText(it.label); r.label:Show()
      else
        r:SetHeight(28)
        if it.icon then r.icon:SetTexture(it.icon); r.icon:Show() end
        r.text:SetText(it.name or ""); r.text:Show()
        local on = self.cur and self.cur.key == it.key
        r.text:SetTextColor(on and 1 or PC.text[1] * 0.92, on and 1 or PC.text[2] * 0.92, on and 1 or PC.text[3] * 0.92)
        PUI.Shown(r.sel, on); PUI.Shown(r.bar, on)
      end
      r:Show()
      y = y + r:GetHeight() + 2
    end
    for i = #items + 1, #self.rows do self.rows[i]:Hide() end
    self.sf:SetContentHeight(y)
  end
  function host:Select(itemKey, ...)
    local items = self:Items()
    local want = itemKey or WRT.db.last[self.tab.key]
    local item
    for _, it in ipairs(items) do
      if not it.sep and not it.label and not it.onClick and not it.disabled then
        if it.key == want then item = it break end
        if not it.hiddenItem then item = item or it end
      end
    end
    if not item then return end
    local old = self.curPage
    if old and old.OnLeave and self.cur ~= item then P.Safe(old.OnLeave, old) end
    self.cur = item
    if not item.full then WRT.db.last[self.tab.key] = item.key end
    self:SetFull(item.full)
    local pk = item.page or item.key
    local p = self.pages[pk]
    if not p then
      p = CreateFrame("Frame", nil, body); p:SetAllPoints(body); p:Hide()
      self.pages[pk] = p
      if item.build then P.Safe(item.build, p, item) end
    end
    for _, x in pairs(self.pages) do if x ~= p then x:Hide() end end
    self.curPage = p
    p:Show()
    if item.show then P.Safe(item.show, p, item, ...) end
    if not item.full then self:RefreshSide() end
  end
  page.OnResize = function() local p = host.curPage; if p and p.OnResize then P.Safe(p.OnResize, p) end end
  page.OnLeave = function() local p = host.curPage; if p and p.OnLeave then P.Safe(p.OnLeave, p) end end
  host:SetFull(false)
  hosts[tab.key] = host
  return host
end

-- Lo que algunos módulos piden a la «ventana» de antes
WRT.Window = {
  RefreshSide = function() for _, h in pairs(hosts) do if h.page:IsVisible() then h:RefreshSide() end end end,
  Open = function(_, ...) WRT:Open(...) end,
  Toggle = function() if P.Hub then P.Hub:Toggle() end end,
  IsShown = function() return P.Hub and P.Hub:IsShown() end,
  ApplyLook = function() end, LayoutTabs = function() end, ResetPos = function() end,
}

-------------------------------------------------------------------------------
-- Registro de los módulos en el Panel
-------------------------------------------------------------------------------
local function Gate(key, apply)
  return function() WRT.off[key] = nil; if apply then P.Safe(apply) end end,
         function() WRT.off[key] = true; if apply then P.Safe(apply) end end
end

local DEFS = {
  { key = "composicion", list = "BandaItems", name = "Composición de banda", group = "banda", order = 30, icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
    desc = "Planifica los grupos con especializaciones, mira qué bufos y debufos cubres y aplícalos a la banda (código ERC1 de Eternal Reapers)." },
  { key = "reglas", list = "BandaItems", name = "Reglas de banda", group = "banda", order = 60, icon = "Interface\\Icons\\INV_Misc_Note_02", owner = { "WargamesReglas" },
    desc = "Reglas por categorías, lanzarlas por aviso o chat y ventana «He leído y acepto» con recuento." },
  { key = "bendiciones", list = "BandaItems", name = "Bendiciones y auras", group = "banda", order = 70, icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings", owner = { "WargamesPallyPower" },
    desc = "Reparto de bendiciones mayores y auras de los paladines, compartido con la banda, y botones para lanzarlas.",
    apply = function() if WRT.Bendiciones then WRT.Bendiciones:Apply() end end },
  { key = "versiones", list = "BandaItems", name = "Versiones", group = "banda", order = 80, icon = "Interface\\Icons\\INV_Misc_Gear_02",
    desc = "Qué versión lleva cada uno de Pathwatch Raid Tools, Wargames Medidor, Centinela, Wargames Suite, Eternal Reapers y Campañas." },
  { key = "marcas", list = "CombateItems", name = "Marcas", group = "combate", order = 55, icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8",
    desc = "Marcado automático de quien recibe una mecánica, marcar con el ratón y los iconos de marca del Menú de banda.",
    apply = function() if WRT.Marcas then WRT.Marcas:Apply() end end },
  { key = "pizarra", list = "CombateItems", name = "Pizarra táctica", group = "notas", order = 20, icon = "Interface\\Icons\\INV_Misc_Map02",
    desc = "Un tablero con marcas, jugadores y textos que se arrastran y se enseñan a la banda." },
}

for _, d in ipairs(DEFS) do
  local item = ItemByKey(ns[d.list], d.key)
  if item then
    local build, show = Single(item)
    local enable, disable = Gate(d.key, d.apply)
    P:Module({ key = d.key, name = d.name, group = d.group, order = d.order, icon = d.icon, desc = d.desc, owner = d.owner,
      build = build, show = show, enable = enable, disable = disable, init = function() if not P:Active(d.key) then WRT.off[d.key] = true end end })
  end
end

-- Nota de banda: módulo con su menú de notas
P:Module({
  key = "nota", name = "Nota de banda", group = "notas", order = 10, icon = "Interface\\Icons\\INV_Misc_Note_01",
  desc = "Varias notas con vista previa, marcas y nombres con color; se mandan a la banda y cada uno la ve en pantalla.",
  build = function(page) local tab = WRT:GetTab("nota"); if tab then page.host = NewHost(tab, page) end end,
  show = function(page, itemKey, ...) if page.host then page.host:Select(itemKey, ...) end end,
})

-- Mazmorras y bandas: lo hace Pathwatch Boss Loot (la ficha vieja de WRT dependía de WarGames Boss Loot, ya retirado)
P:Module({
  key = "mazmorras", name = "Mazmorras y bandas", group = "notas", order = 30, icon = "Interface\\Icons\\Achievement_Boss_LichKing", core = true,
  desc = "Jefes, botín, mapas y lista de deseos de cada mazmorra y banda: lo lleva Pathwatch Boss Loot.",
  build = function(page)
    local card = PUI.Card(page, "Mazmorras y bandas", "Interface\\Icons\\Achievement_Boss_LichKing")
    card:SetPoint("TOPLEFT"); card:SetPoint("RIGHT"); card:SetHeight(150)
    page.txt = PUI.Text(card, 12, PC.dim); page.txt:SetPoint("TOPLEFT", 18, -48); page.txt:SetPoint("RIGHT", -18, 0); page.txt:SetJustifyH("LEFT")
    page.btn = PUI.Button(card, "Abrir Pathwatch Boss Loot", 220, 28, "primary", function()
      if SlashCmdList.PATHWATCHBL then SlashCmdList.PATHWATCHBL("") end
    end)
    page.btn:SetPoint("BOTTOMLEFT", 18, 18)
  end,
  show = function(page)
    local ok = IsAddOnLoaded("PathwatchBossLoot")
    page.txt:SetText(ok and "La ficha de cada instancia (jefes, botín sobre el mapa, misiones y lista de deseos) está en Pathwatch Boss Loot. Así no se repite en dos addons."
      or "Activa Pathwatch Boss Loot para ver jefes, botín y mapas de cada mazmorra y banda.")
    PUI.Enabled(page.btn, ok)
  end,
})
