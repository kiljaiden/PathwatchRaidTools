--[[ Wargames Raid Tools - Modules/Composicion.lua
     Composición de banda: copia de la de Eternal Reapers (RaidComp.lua) con la ventana de Wargames Raid Tools.
     Paleta de especializaciones (10 clases x 3), grupos en rejilla de 3 columnas + banquillo, «Añadir grupo»,
     cobertura de bufos y debufos. Clic en una especialización y luego en un hueco, arrastrarla a un hueco, o
     arrastrar de hueco a hueco (intercambia). Clic derecho en un hueco: nombre o vaciar.
     Herramientas: rellenar desde mi banda, aplicar los grupos a la banda real (líder o ayudante), guardadas,
     importar y exportar (código ERC1, el mismo de Eternal Reapers, y enlaces de wowtbc.gg en BETA).
     Lógica -> ComposicionDatos.lua. Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = WRT.UI
local C = UI.C
local RC = ns.RaidComp

local Tab = {}
WRT.Composicion = Tab

local SLOT_H, ICON = 30, 26

local function specIcon(i) return "Interface\\Icons\\" .. RC.SPECS[i].icon end
local function specLabel(i)
  local s = RC.SPECS[i]
  local cn = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[s.class] or s.class
  return ("%s %s"):format(s.es or s.spec, cn)
end
local function Norm(n)
  n = tostring(n or ""):match("^%s*(.-)%s*$"):match("^[^%-]+") or ""
  if n == "" then return nil end
  return n:sub(1, 1):upper() .. n:sub(2):lower()
end

function Tab:Comp()
  local store = WRT.db.comp
  if not self.comp then self.comp = store.current and RC.Decode(store.current) or RC.NewComp(5) end
  return self.comp
end
function Tab:Save() WRT.db.comp.current = RC.Encode(self.comp) end
local function Redo() Tab:Save(); Tab:Layout(); Tab:Refresh() end

-------------------------------------------------------------------------------
-- Arrastrar y soltar (un icono sigue al cursor)
-------------------------------------------------------------------------------
local dragIcon
local function startDrag(spec, fromSlot)
  if not dragIcon then
    dragIcon = CreateFrame("Frame", nil, UIParent)
    dragIcon:SetFrameStrata("TOOLTIP"); dragIcon:SetSize(ICON, ICON)
    dragIcon.tex = dragIcon:CreateTexture(nil, "OVERLAY"); dragIcon.tex:SetAllPoints(); dragIcon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    dragIcon:SetScript("OnUpdate", function(self)
      local x, y = GetCursorPosition()
      local s = UIParent:GetEffectiveScale()
      self:ClearAllPoints(); self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end)
  end
  Tab.drag = { spec = spec, from = fromSlot }
  dragIcon.tex:SetTexture(specIcon(spec))
  dragIcon:Show()
end
local function endDrag()
  if dragIcon then dragIcon:Hide() end
  local d = Tab.drag
  Tab.drag = nil
  if not d then return end
  for _, slot in ipairs(Tab.slots or {}) do
    if slot:IsVisible() and MouseIsOver(slot) then
      local target = slot.ref
      if d.from then
        local src = d.from.ref
        src.spec, target.spec = target.spec, src.spec
        src.name, target.name = target.name, src.name
      else
        target.spec = d.spec
      end
      Tab:Save(); Tab:Refresh()
      return
    end
  end
end

-------------------------------------------------------------------------------
-- Ventana
-------------------------------------------------------------------------------
function Tab:Build(panel)
  self.panel = panel
  self:Comp()

  -- columna derecha: roles y bufos
  local right = UI.Box(panel, "Bufos y debufos", "Interface\\Icons\\Spell_Holy_WordFortitude")
  right:SetPoint("TOPRIGHT", -6, 0); right:SetPoint("BOTTOMRIGHT", -6, 0); right:SetWidth(270)
  self.roles = UI.Text(right, 11, C.text); self.roles:SetPoint("TOPLEFT", 12, -34); self.roles:SetPoint("RIGHT", -12, 0)
  local bsf, bchild = UI.Scroll(right)
  bsf:SetPoint("TOPLEFT", 10, -76); bsf:SetPoint("BOTTOMRIGHT", -16, 8)
  self.buffRows = {}
  local y = 0
  local function addHeader(text)
    local h = UI.SectionHeader(bchild, text); h:SetPoint("TOPLEFT", 0, -y)
    y = y + 24
  end
  local function addRow(b)
    local r = CreateFrame("Frame", nil, bchild); r:SetHeight(18)
    r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", bchild, "RIGHT", -4, 0)
    r.dot = UI.Tex(r, "ARTWORK", C.green); r.dot:SetSize(6, 6); r.dot:SetPoint("LEFT", 2, 0)
    r.fs = UI.Text(r, 11, C.text); r.fs:SetPoint("LEFT", 14, 0); r.fs:SetText(b.label)
    r.n = UI.Text(r, 11, C.dim); r.n:SetPoint("RIGHT")
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine(b.label, 1, 1, 1)
      GameTooltip:AddLine(b.source, 0.7, 0.66, 0.58, true)
      local cov = Tab.coverage and Tab.coverage[b.key]
      if cov and #cov.by > 0 then
        for _, idx in ipairs(cov.by) do GameTooltip:AddLine("|T" .. specIcon(idx) .. ":14:14:0:0:64:64:5:59:5:59|t " .. specLabel(idx), 1, 0.82, 0.4) end
      else
        GameTooltip:AddLine("Falta en esta composición", 1, 0.35, 0.3)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.key = b.key
    self.buffRows[#self.buffRows + 1] = r
    y = y + 19
  end
  addHeader("Bufos")
  for _, b in ipairs(RC.BUFFS) do addRow(b) end
  y = y + 6
  addHeader("Debufos")
  for _, b in ipairs(RC.DEBUFFS) do addRow(b) end
  bsf:SetContentHeight(y + 10)

  -- zona izquierda
  local left = CreateFrame("Frame", nil, panel)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -12, 0)
  self.left = left

  local cap = UI.Text(left, 11, C.dim); cap:SetPoint("TOPLEFT")
  cap:SetText("Especializaciones (arrástralas o haz clic para añadir)")
  self.palette = CreateFrame("Frame", nil, left)
  self.palette:SetPoint("TOPLEFT", 0, -16); self.palette:SetPoint("RIGHT"); self.palette:SetHeight(80)
  self.classBoxes, self.specButtons = {}, {}
  for ci, classFile in ipairs(RC.CLASSES) do
    local box = UI.Box(self.palette)
    box:SetHeight(38)
    local cc = RAID_CLASS_COLORS[classFile]
    if cc then box.edge:SetColor({ cc.r * 0.6, cc.g * 0.6, cc.b * 0.6 }) end
    self.classBoxes[ci] = box
    local n = 0
    for si, s in ipairs(RC.SPECS) do
      if s.class == classFile then
        n = n + 1
        local b = CreateFrame("Button", nil, box)
        b:SetSize(28, 28)
        b.tex = b:CreateTexture(nil, "ARTWORK"); b.tex:SetAllPoints(); b.tex:SetTexture(specIcon(si)); b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.sel = UI.Tex(b, "BACKGROUND", C.gold); b.sel:SetPoint("TOPLEFT", -2, 2); b.sel:SetPoint("BOTTOMRIGHT", 2, -2); b.sel:Hide()
        b.idx, b.n = si, n
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", function(self) Tab.pick = (Tab.pick ~= self.idx) and self.idx or nil; Tab:PaintPalette() end)
        b:SetScript("OnDragStart", function(self) startDrag(self.idx) end)
        b:SetScript("OnDragStop", endDrag)
        b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(specLabel(self.idx)); GameTooltip:Show() end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.specButtons[si] = b
      end
    end
  end

  -- grupos (rejilla con desplazamiento)
  self.grid, self.gridChild = UI.Scroll(left)
  self.grid:SetPoint("TOPLEFT", self.palette, "BOTTOMLEFT", 0, -10); self.grid:SetPoint("BOTTOMRIGHT", -8, 40)
  self.cards, self.slots = {}, {}

  -- herramientas
  local tools = CreateFrame("Frame", nil, left)
  tools:SetPoint("BOTTOMLEFT"); tools:SetPoint("BOTTOMRIGHT"); tools:SetHeight(30)
  local add = UI.Button(tools, "Añadir grupo", 130, 28, "gold", function()
    local comp = Tab:Comp()
    if #comp.groups >= 8 then return WRT:Print("una banda tiene como mucho 8 grupos.") end
    local g = {}
    for s = 1, 5 do g[s] = {} end
    comp.groups[#comp.groups + 1] = g
    Redo()
  end)
  add:SetPoint("LEFT")
  local last = add
  local function tool(label, w, fn, tip)
    local b = UI.Button(tools, label, w, 28, "dark", fn); b:SetPoint("LEFT", last, "RIGHT", 6, 0); last = b
    if tip then UI.Tip(b, label, tip) end
    return b
  end
  tool("Desde mi banda", 120, function() Tab:FillFromRaid() end, "Rellena los grupos con tu banda actual (especialización según su rol o sus talentos).")
  tool("Aplicar a la banda", 130, function() Tab:ApplyToRaid() end, "Mueve a los jugadores reales a los grupos de esta composición (líder o ayudante, fuera de combate).")
  tool("Guardadas", 90, function(b) Tab:SavedMenu(b) end)
  tool("Importar", 80, function() Tab:ImportBox() end, "Tu código (ERC1:..., el mismo de Eternal Reapers) o un enlace de wowtbc.gg (BETA).")
  tool("Exportar", 80, function() UI.CopyBox("Composición de banda", RC.Encode(Tab:Comp())) end)
  tool("Vaciar", 70, function() UI.Confirm("¿Vaciar toda la composición?", function() Tab.comp = RC.NewComp(5); Redo() end) end)

  self.grid:HookScript("OnSizeChanged", function() Tab:Layout() end)
  left:SetScript("OnSizeChanged", function() Tab:LayoutPalette() end)
  self:LayoutPalette()
  self:Layout()
end

function Tab:LayoutPalette()
  local w = self.palette:GetWidth()
  if w <= 0 then return end
  local gap = 8
  local bw = (w - gap * 4) / 5
  for ci, box in ipairs(self.classBoxes) do
    local col, row = (ci - 1) % 5, math.floor((ci - 1) / 5)
    box:ClearAllPoints(); box:SetPoint("TOPLEFT", col * (bw + gap), -row * 42); box:SetWidth(bw)
    local start = (bw - (3 * 28 + 2 * 10)) / 2
    for _, b in pairs(self.specButtons) do
      if b:GetParent() == box then b:ClearAllPoints(); b:SetPoint("LEFT", start + (b.n - 1) * 38, 0) end
    end
  end
end

local function slotFrame(parent)
  local s = CreateFrame("Button", nil, parent)
  s:SetHeight(SLOT_H)
  s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  s:RegisterForDrag("LeftButton")
  s.iconBg = UI.Tex(s, "BACKGROUND", C.row); s.iconBg:SetPoint("TOPLEFT", 2, -2); s.iconBg:SetSize(ICON, ICON)
  s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetAllPoints(s.iconBg); s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  s.nameBg = UI.Tex(s, "BACKGROUND", C.row); s.nameBg:SetPoint("TOPLEFT", s.iconBg, "TOPRIGHT", 4, 0); s.nameBg:SetPoint("BOTTOMRIGHT", -2, 2)
  s.name = UI.Text(s, 12, C.text); s.name:SetPoint("LEFT", s.nameBg, "LEFT", 8, 0); s.name:SetPoint("RIGHT", s.nameBg, "RIGHT", -6, 0)
  s.hl = UI.Tex(s, "HIGHLIGHT", C.gold, 0.12); s.hl:SetAllPoints(s.nameBg)
  s:SetScript("OnClick", function(self, button)
    local ref = self.ref
    if button == "RightButton" then
      UI.Menu():Open(self, {
        { text = "Poner nombre", func = function()
            UI.Prompt("Nombre del jugador:", ref.name or "", function(t) ref.name = Norm(t); Tab:Save(); Tab:Refresh() end)
          end },
        { text = "Vaciar el hueco", func = function() ref.spec, ref.name = nil, nil; Tab:Save(); Tab:Refresh() end },
      })
    elseif Tab.pick then
      ref.spec = Tab.pick; Tab:Save(); Tab:Refresh()
    elseif not ref.spec then
      WRT:Print("elige antes una especialización de la paleta, o arrástrala aquí.")
    end
  end)
  s:SetScript("OnDragStart", function(self) if self.ref.spec then startDrag(self.ref.spec, self) end end)
  s:SetScript("OnDragStop", endDrag)
  s:SetScript("OnEnter", function(self)
    if not self.ref.spec then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(specLabel(self.ref.spec))
    if self.ref.name then GameTooltip:AddLine(self.ref.name, 1, 1, 1) end
    GameTooltip:AddLine("Arrastra para mover. Clic derecho: nombre o vaciar.", 0.7, 0.66, 0.58)
    GameTooltip:Show()
  end)
  s:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return s
end

function Tab:Layout()
  if not self.grid then return end
  local comp = self:Comp()
  local child = self.gridChild
  local w = self.grid:GetWidth()
  if w <= 0 then return end
  local gap = 12
  local cw = (w - gap * 2) / 3
  local cardH = 5 * (SLOT_H + 2) + 12
  local lists = {}
  for g, group in ipairs(comp.groups) do lists[#lists + 1] = { title = "Grupo " .. g, slots = group } end
  lists[#lists + 1] = { title = "Banquillo", slots = comp.bench, bench = true }
  for _, c in ipairs(self.cards) do c:Hide() end
  local si = 0
  for i, entry in ipairs(lists) do
    local card = self.cards[i]
    if not card then
      card = UI.Box(child)
      card.title = UI.Text(card, 13, C.gold, UI.SERIF); card.title:SetPoint("BOTTOMLEFT", card, "TOPLEFT", 2, 4)
      card.box = CreateFrame("Frame", nil, card); card.box:SetPoint("TOPLEFT", 4, -6); card.box:SetPoint("BOTTOMRIGHT", -4, 6)
      self.cards[i] = card
    end
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    card:ClearAllPoints(); card:SetPoint("TOPLEFT", col * (cw + gap), -(20 + row * (cardH + 30))); card:SetWidth(cw); card:SetHeight(cardH)
    card.title:SetText(entry.title)
    if entry.bench then card.title:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) else card.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
    for s = 1, 5 do
      si = si + 1
      local slot = self.slots[si]
      if not slot then slot = slotFrame(child); self.slots[si] = slot end
      slot:SetParent(card.box)
      slot:ClearAllPoints(); slot:SetPoint("TOPLEFT", 0, -(s - 1) * (SLOT_H + 2)); slot:SetPoint("RIGHT")
      slot.ref = entry.slots[s]
      slot:Show()
    end
    card:Show()
  end
  for i = si + 1, #self.slots do self.slots[i]:Hide() end
  self.grid:SetContentHeight(math.ceil(#lists / 3) * (cardH + 30) + 10)
  self:Refresh()
end

function Tab:PaintPalette()
  for idx, b in pairs(self.specButtons) do UI.Shown(b.sel, idx == self.pick) end
end

function Tab:Refresh()
  if not self.panel then return end
  self:PaintPalette()
  for _, slot in ipairs(self.slots) do
    if slot:IsShown() and slot.ref then
      local ref = slot.ref
      if ref.spec then
        slot.icon:SetTexture(specIcon(ref.spec)); slot.icon:Show()
        local s = RC.SPECS[ref.spec]
        slot.name:SetText(ref.name or (s.es or s.spec))
        slot.name:SetTextColor(UI.ClassRGB(s.class))
      else
        slot.icon:Hide(); slot.name:SetText("")
      end
    end
  end
  local comp = self:Comp()
  self.coverage = RC.Coverage(comp)
  local r = RC.Roles(comp)
  self.roles:SetText(("%d jugadores  ·  %d tanques  ·  %d sanadores\n%d cuerpo a cuerpo  ·  %d a distancia"):format(r.total, r.T, r.H, r.M, r.R))
  for _, row in ipairs(self.buffRows) do
    local c = self.coverage[row.key]
    local ok = c and c.count > 0
    local col = ok and C.green or C.red
    row.dot:SetVertexColor(col[1], col[2], col[3])
    local tc = ok and C.text or C.dim
    row.fs:SetTextColor(tc[1], tc[2], tc[3])
    row.n:SetText(ok and tostring(c.count) or "")
  end
end

-------------------------------------------------------------------------------
-- Herramientas
-------------------------------------------------------------------------------
-- especialización de un miembro: la tuya por talentos; la de los demás por el rol del buscador o la primera de su clase
local function MySpecText()
  local best, bestPts
  for t = 1, GetNumTalentTabs() do
    local name, _, pts = GetTalentTabInfo(t)
    if not bestPts or (pts or 0) > bestPts then best, bestPts = name, pts or 0 end
  end
  return best
end

function Tab:FillFromRaid()
  local n = GetNumRaidMembers()
  if n == 0 then return WRT:Print("no estás en una banda.") end
  local comp = RC.NewComp(math.max(5, math.min(8, math.ceil(n / 5))))
  local counts = {}
  local me = UnitName("player")
  for i = 1, n do
    local name, _, subgroup, _, _, classFile = GetRaidRosterInfo(i)
    if name and subgroup and comp.groups[subgroup] then
      local role
      if UnitGroupRolesAssigned then
        local t, h, d = UnitGroupRolesAssigned("raid" .. i)
        role = t and "TANK" or h and "HEALER" or d and "DPS" or nil
      end
      local spec = RC.GuessSpec(classFile, name == me and MySpecText() or nil, role)
      counts[subgroup] = (counts[subgroup] or 0) + 1
      local slot = comp.groups[subgroup][counts[subgroup]]
      if slot then slot.spec, slot.name = spec, Norm(name) end
    end
  end
  self.comp = comp
  Redo()
end

--- Mueve a los jugadores reales a los grupos planeados (solo huecos con nombre; un movimiento cada 0,3 s).
function Tab:ApplyToRaid()
  if GetNumRaidMembers() == 0 then return WRT:Print("no estás en una banda.") end
  if not (IsRaidLeader() or IsRaidOfficer()) then return WRT:Print("tienes que ser líder o ayudante de la banda.") end
  if InCombatLockdown() then return WRT:Print("no se puede en combate.") end
  local want = {}
  for g, group in ipairs(self:Comp().groups) do
    for _, slot in ipairs(group) do if slot.name then want[slot.name] = g end end
  end
  local tries = 0
  local function step()
    tries = tries + 1
    if tries > 80 then return WRT:Print("no se pudo terminar de ordenar los grupos.") end
    local index, groupCount = {}, {}
    for i = 1, GetNumRaidMembers() do
      local name, _, subgroup = GetRaidRosterInfo(i)
      name = Norm(name)
      if name then index[name] = { i = i, g = subgroup }; groupCount[subgroup] = (groupCount[subgroup] or 0) + 1 end
    end
    for name, g in pairs(want) do
      local cur = index[name]
      if cur and cur.g ~= g then
        if (groupCount[g] or 0) < 5 then
          SetRaidSubgroup(cur.i, g)
        else
          for other, o in pairs(index) do
            if o.g == g and want[other] ~= g then SwapRaidSubgroup(cur.i, o.i) break end
          end
        end
        return WRT:After(0.3, step)
      end
    end
    WRT:Print("grupos de la banda ordenados.")
  end
  step()
end

function Tab:SavedMenu(anchor)
  local store = WRT.db.comp
  local items = { { text = "|cffffd100Guardar la actual como...|r", func = function()
    UI.Prompt("Nombre de la composición:", "", function(t)
      if t and t ~= "" then store.saved[t] = RC.Encode(Tab:Comp()); WRT:Print(("composición «%s» guardada."):format(t)) end
    end)
  end } }
  local names = {}
  for k in pairs(store.saved) do names[#names + 1] = k end
  table.sort(names)
  for _, k in ipairs(names) do
    items[#items + 1] = { text = k, func = function()
      local comp = RC.Decode(store.saved[k])
      if comp then Tab.comp = comp; Redo() end
    end }
  end
  if #names > 0 then
    items[#items + 1] = { text = "|cffff5555Borrar una guardada...|r", func = function()
      UI.Prompt("Nombre que quieres borrar:", "", function(t) if t and store.saved[t] then store.saved[t] = nil end end)
    end }
  end
  UI.Menu():Open(anchor, items)
end

function Tab:ImportBox()
  UI.CopyBox("Importar composición", "", function(text)
    text = tostring(text or ""):match("^%s*(.-)%s*$")
    local comp, info
    if text:find("ERC1:", 1, true) then
      comp = RC.Decode(text)
    elseif text:find("c=", 1, true) then
      comp, info = RC.FromWowtbc(text)
      if comp then WRT:Print("la importación de wowtbc.gg está en BETA: revisa el resultado.") end
      if comp and info and info > 0 then WRT:Print(("%d huecos tenían un código desconocido."):format(info)) end
    end
    if not comp then return WRT:Print("composición no reconocida.") end
    Tab.comp = comp
    Redo()
  end, "Importar")
end

WRT:OnLoad(function()
  WRT.db.comp = WRT.db.comp or {}
  WRT.db.comp.saved = WRT.db.comp.saved or {}
end)

ns.BandaItems = ns.BandaItems or {}
table.insert(ns.BandaItems, 1, { key = "composicion", name = "Composición", icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
  build = function(p) Tab:Build(p) end, show = function() Tab:LayoutPalette(); Tab:Layout() end })
