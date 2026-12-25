--[[ Wargames Raid Tools - Modules/Nota.lua
     Nota de banda propia: varias notas guardadas, editor con vista previa, marcas de banda, nombres con el
     color de su clase, envío a la banda (solo líder y ayudantes) y nota en pantalla para todos. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = WRT.UI
local C = UI.C

-------------------------------------------------------------------------------
-- Formato: {rt1}..{rt8} o {estrella}..{calavera}, {hechizo:ID}, nombres coloreados, tu nombre resaltado
-------------------------------------------------------------------------------
local RT = { star = 1, circle = 2, diamond = 3, triangle = 4, moon = 5, square = 6, cross = 7, x = 7, skull = 8,
  estrella = 1, circulo = 2, ["círculo"] = 2, rombo = 3, diamante = 3, triangulo = 4, ["triángulo"] = 4, luna = 5,
  cuadrado = 6, cruz = 7, calavera = 8 }
local function Icon(n, size) return ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:%d|t"):format(n, size or 0) end

local function RosterColors()
  local t = {}
  for _, u in ipairs(WRT:GroupUnits()) do
    local name = UnitName(u)
    if name then t[name] = WRT:ClassColor(u) end
  end
  return t
end

function WRT.FormatNote(text, size)
  if not text then return "" end
  local me = UnitName("player")
  text = text:gsub("{[Rr][Tt](%d)}", function(n) return Icon(tonumber(n), size) end)
  text = text:gsub("{([^}:]+)}", function(k)
    local n = RT[k:lower()]
    if n then return Icon(n, size) end
  end)
  text = text:gsub("{[hs][^:}]*:(%d+)}", function(id)
    local name, _, icon = GetSpellInfo(tonumber(id))
    if not name then return "" end
    return "|T" .. icon .. ":" .. (size or 0) .. "|t|cff71d5ff" .. name .. "|r"
  end)
  local cols = RosterColors()
  for name, col in pairs(cols) do
    local pat = "%f[%w]" .. name:gsub("(%W)", "%%%1") .. "%f[%W]"
    if name == me then
      text = text:gsub(pat, "|cff00ff00>>|r" .. col .. name .. "|r|cff00ff00<<|r")
    else
      text = text:gsub(pat, col .. name .. "|r")
    end
  end
  return text
end

-------------------------------------------------------------------------------
-- La nota en pantalla
-------------------------------------------------------------------------------
local NF = {}
WRT.NoteFrame = NF
local nf

local function BuildNF()
  local db = WRT.db.noteFrame
  nf = CreateFrame("Frame", "WargamesRaidToolsNote", UIParent)
  nf:SetSize(db.w or 300, db.h or 220)
  nf:SetMovable(true); nf:SetResizable(true); nf:SetClampedToScreen(true)
  nf:SetMinResize(160, 80)
  nf:SetFrameStrata("MEDIUM")
  if db.p then nf:SetPoint(db.p, UIParent, db.rp, db.x, db.y) else nf:SetPoint("RIGHT", -60, 80) end
  -- (3.0.0) con el aspecto de las ventanitas de Pathwatch
  nf.bg = UI.Tex(nf, "BACKGROUND", C.bg, 0.82); nf.bg:SetAllPoints()
  nf.edge = UI.Border(nf, C.edge, 0.9)
  nf.head = UI.Tex(nf, "BORDER", C.panel, 0.98); nf.head:SetPoint("TOPLEFT", 1, -1); nf.head:SetPoint("TOPRIGHT", -1, -1); nf.head:SetHeight(18)
  nf.acc = UI.Tex(nf, "ARTWORK", C.gold, 1); nf.acc:SetPoint("TOPLEFT", 1, -1); nf.acc:SetSize(2, 18)
  nf.title = UI.Text(nf, 11, C.text, nil, "OUTLINE"); nf.title:SetPoint("TOPLEFT", 8, -4)
  nf.from = UI.Text(nf, 9, C.dim); nf.from:SetPoint("TOPRIGHT", -22, -5); nf.from:SetJustifyH("RIGHT")
  nf.x = CreateFrame("Button", nil, nf); nf.x:SetSize(16, 16); nf.x:SetPoint("TOPRIGHT", -2, -1)
  nf.x.t = UI.Text(nf.x, 11, C.goldDim); nf.x.t:SetPoint("CENTER"); nf.x.t:SetText("x")
  nf.x:SetScript("OnClick", function() NF:Hide() end)
  nf.text = UI.Text(nf, 12, C.text)
  nf.text:SetPoint("TOPLEFT", 8, -24); nf.text:SetPoint("BOTTOMRIGHT", -8, 8)
  nf.text:SetJustifyV("TOP"); nf.text:SetSpacing(2)
  nf:EnableMouse(true)
  nf:RegisterForDrag("LeftButton")
  nf:SetScript("OnDragStart", function(self) if not WRT.db.noteFrame.locked then self:StartMoving() end end)
  nf:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint(1)
    db.p, db.rp, db.x, db.y = p, rp, x, y
  end)
  local grip = CreateFrame("Button", nil, nf)
  grip:SetSize(14, 14); grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip.t = grip:CreateTexture(nil, "OVERLAY"); grip.t:SetTexture(WRT.MEDIA .. "Grip"); grip.t:SetAllPoints()
  grip:SetScript("OnMouseDown", function() if not WRT.db.noteFrame.locked then nf:StartSizing("BOTTOMRIGHT") end end)
  grip:SetScript("OnMouseUp", function() nf:StopMovingOrSizing(); db.w, db.h = nf:GetWidth(), nf:GetHeight() end)
  nf.grip = grip
end

function NF:Apply()
  if not nf then BuildNF() end
  local db = WRT.db.noteFrame
  local n = WRT.db.lastNote
  nf.title:SetText("Nota de banda")
  nf.from:SetText(n and n.from and ("de " .. n.from) or "")
  nf.text:SetText(n and WRT.FormatNote(n.text, 14) or "|cff888888Aún no hay nota. El líder la manda desde /wrt nota.|r")
  UI.Shown(nf.grip, not db.locked)
  nf:EnableMouse(not db.locked)
  nf.bg:SetAlpha(db.locked and 0.6 or 0.82)
end
function NF:Show() self:Apply(); nf:Show(); WRT.db.noteFrame.shown = true end
function NF:Hide() if nf then nf:Hide() end WRT.db.noteFrame.shown = false end
function NF:Toggle() if nf and nf:IsShown() then self:Hide() else self:Show() end end
function NF:IsShown() return nf and nf:IsShown() end

WRT:On("PLAYER_ENTERING_WORLD", function() if WRT.db.noteFrame.shown then NF:Show() end end)
-- (3.0.0) entra en «Mover todo» y «Recolocar ventanitas» de Pathwatch (Ajustes)
WRT:OnLoad(function()
  local P = ns.P
  P.panels.wg_nota = { d = WRT.db.noteFrame, ResetPos = function()
    local db = WRT.db.noteFrame
    db.p, db.w, db.h = nil, 300, 220
    if nf then nf:ClearAllPoints(); nf:SetPoint("RIGHT", -60, 80); nf:SetSize(300, 220); NF:Apply() end
  end }
end)
WRT:On("RAID_ROSTER_UPDATE", function() if nf and nf:IsShown() then NF:Apply() end end)

-- recibir
WRT.comm.NOTE = function(text, sender)
  if sender ~= UnitName("player") and not WRT:IsPromoted(sender) then return end
  WRT.db.lastNote = { text = text, from = sender, time = time() }
  if WRT.db.noteAutoShow then NF:Show() elseif nf then NF:Apply() end
  if sender ~= UnitName("player") then WRT:Print("nota de banda recibida de " .. sender .. ".") end
end
WRT.comm.NOTECLEAR = function(_, sender)
  if sender ~= UnitName("player") and not WRT:IsPromoted(sender) then return end
  WRT.db.lastNote = nil
  NF:Hide()
end

-------------------------------------------------------------------------------
-- La página de la nota
-------------------------------------------------------------------------------
local P

local function Current() return WRT.db.notes[WRT.db.noteSel] or WRT.db.notes[1] end

local function Build(p)
  P = p
  p.ic = UI.CircleIcon(p, 44); p.ic:SetPoint("TOPLEFT"); p.ic:SetIcon("Interface\\Icons\\INV_Misc_Note_01")
  p.name = UI.Edit(p, 260, 26, "Nombre de la nota")
  p.name:SetPoint("TOPLEFT", p.ic, "TOPRIGHT", 12, -4)
  ns.P.UI.SetFont(p.name, 16, "")
  p.name.onChange = function(self)
    local n = Current()
    local v = self:GetText()
    if n and not p.loading and v ~= "" and v ~= n.name then n.name = v; WRT.Window:RefreshSide() end
  end
  p.hint = UI.Text(p, 10, C.dim); p.hint:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 2, -4)
  p.hint:SetText("Solo el líder y los ayudantes pueden mandarla. Todos la ven en pantalla.")

  p.send = UI.Button(p, "Enviar a la banda", 150, 28, "gold", function()
    local n = Current()
    if not WRT:Channel() then WRT:Print("no estás en un grupo.") return end
    if not WRT:IsPromoted() then WRT:Print("solo el líder o un ayudante pueden mandar la nota.") return end
    WRT:Send("NOTE", n.text or "")
    WRT:Print("nota «" .. n.name .. "» enviada.")
  end)
  p.send:SetIcon("Interface\\Icons\\Spell_Holy_PrayerOfSpirit", 16)
  p.send:SetPoint("TOPRIGHT", -4, -4)
  p.show = UI.Button(p, "Ver en pantalla", 130, 28, "dark", function()
    WRT.db.lastNote = { text = Current().text, from = UnitName("player"), time = time() }
    NF:Show()
  end)
  p.show:SetPoint("RIGHT", p.send, "LEFT", -6, 0)
  p.clear = UI.Button(p, "Quitar de pantalla", 140, 28, "dark", function()
    if WRT:Channel() and WRT:IsPromoted() then WRT:Send("NOTECLEAR", "") else NF:Hide() end
  end)
  p.clear.tip = { "Quitar de pantalla", "Con permiso de líder o ayudante, la quita a toda la banda." }
  p.clear:SetPoint("RIGHT", p.show, "LEFT", -6, 0)

  -- marcas para insertar
  p.marks = {}
  for i = 1, 8 do
    local b = UI.Button(p, "", 26, 26, "dark", function() p.edit:Insert("{rt" .. i .. "}"); p.edit:SetFocus() end)
    b:SetIcon("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i, 18, false)
    b:SetPoint("TOPLEFT", (i - 1) * 30, -60)
    p.marks[i] = b
  end
  p.names = UI.Button(p, "Insertar la banda", 140, 26, "dark", function()
    local t = {}
    for _, u in ipairs(WRT:GroupUnits()) do t[#t + 1] = UnitName(u) end
    p.edit:Insert(table.concat(t, " "))
  end)
  p.names:SetPoint("TOPLEFT", 250, -60)
  p.names.tip = { "Insertar la banda", "Escribe los nombres de todos los miembros del grupo." }
  p.target = UI.Button(p, "Insertar objetivo", 140, 26, "dark", function()
    if UnitExists("target") then p.edit:Insert(UnitName("target")) end
  end)
  p.target:SetPoint("LEFT", p.names, "RIGHT", 6, 0)

  -- editor (izquierda) y vista previa (derecha)
  local eb = UI.Box(p, "Texto")
  eb:SetPoint("TOPLEFT", 0, -94); eb:SetPoint("BOTTOMLEFT", 0, 34)
  local pv = UI.Box(p, "Así la verá la banda")
  pv:SetPoint("TOPLEFT", eb, "TOPRIGHT", 12, 0); pv:SetPoint("BOTTOMRIGHT", -4, 34)
  p.eb, p.pv = eb, pv
  local sf = CreateFrame("ScrollFrame", nil, eb)
  sf:SetPoint("TOPLEFT", 8, -32); sf:SetPoint("BOTTOMRIGHT", -14, 8)
  local edit = CreateFrame("EditBox", nil, sf)
  edit:SetMultiLine(true); edit:SetAutoFocus(false)
  ns.P.UI.SetFont(edit, 12, ""); edit:SetTextColor(C.text[1], C.text[2], C.text[3])
  edit:SetWidth(300)
  sf:SetScrollChild(edit)
  edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  edit:SetScript("OnCursorChanged", function(self, x, y, w, h)
    y = -y
    local top = sf:GetVerticalScroll()
    if y < top then sf:SetVerticalScroll(y)
    elseif y + h > top + sf:GetHeight() then sf:SetVerticalScroll(y + h - sf:GetHeight()) end
  end)
  edit:SetScript("OnTextChanged", function(self)
    local n = Current()
    if not p.loading and n then n.text = self:GetText() end
    p:Preview()
  end)
  sf:EnableMouse(true)
  sf:SetScript("OnMouseDown", function() edit:SetFocus() end)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, d)
    local max = math.max(0, edit:GetHeight() - self:GetHeight())
    self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - d * 30)))
  end)
  p.edit, p.esf = edit, sf
  local prev = UI.Text(pv, 12, C.text)
  prev:SetPoint("TOPLEFT", 12, -34); prev:SetPoint("BOTTOMRIGHT", -12, 8)
  prev:SetJustifyV("TOP"); prev:SetSpacing(2)
  p.prev = prev

  p.legend = UI.Text(p, 10, C.dim)
  p.legend:SetPoint("BOTTOMLEFT", 2, 10)
  p.legend:SetText("{rt1}..{rt8} o {calavera}, {cruz}...: marcas  ·  {hechizo:ID}: hechizo con icono  ·  los nombres de la banda salen con el color de su clase y el tuyo, resaltado")
  p.del = UI.Button(p, "Borrar esta nota", 130, 24, "dark", function() StaticPopup_Show("WRT_DELNOTE", Current().name) end)
  p.del:SetPoint("BOTTOMRIGHT", -4, 4)

  function p:Preview() self.prev:SetText(WRT.FormatNote(self.edit:GetText(), 16)) end
  function p:Layout()
    local w = self:GetWidth()
    local half = math.floor((w - 16) * 0.55)
    self.eb:SetWidth(half)
    self.edit:SetWidth(half - 24)
  end
  p.OnResize = p.Layout
end

local function Show(p, item)
  if item and item.idx then WRT.db.noteSel = item.idx end
  local n = Current()
  p:Layout()
  p.loading = true
  p.name:SetText(n.name or "")
  p.edit:SetText(n.text or "")
  p.loading = nil
  p.edit:SetCursorPosition(0)
  p:Preview()
  local can = WRT:IsPromoted()
  UI.Enabled(p.send, can and WRT:Channel() ~= nil)
  p.send.tip = can and { "Enviar a la banda", "Todos los que tengan Wargames Raid Tools la verán en pantalla." }
    or { "Enviar a la banda", "Necesitas ser líder o ayudante." }
  UI.Enabled(p.del, #WRT.db.notes > 1)
end

StaticPopupDialogs.WRT_DELNOTE = {
  text = "¿Borrar la nota «%s»?", button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true,
  OnAccept = function()
    if #WRT.db.notes <= 1 then return end
    table.remove(WRT.db.notes, WRT.db.noteSel)
    WRT.db.noteSel = 1
    WRT:Open("nota", "n1")
  end,
}

WRT:AddTab({
  key = "nota", name = "Nota de banda", order = 20, title = "Nota de banda",
  icon = "Interface\\Icons\\INV_Misc_Note_01", emblem = "Interface\\Icons\\INV_Misc_Note_01",
  items = function()
    local t = { { label = "TUS NOTAS" } }
    for i, n in ipairs(WRT.db.notes) do
      t[#t + 1] = { key = "n" .. i, idx = i, name = n.name or ("Nota " .. i), icon = "Interface\\Icons\\INV_Misc_Note_0" .. ((i - 1) % 5 + 1),
        page = "editor", build = Build, show = Show }
    end
    t[#t + 1] = { sep = true }
    t[#t + 1] = { key = "nueva", name = "Nueva nota", icon = "Interface\\PaperDollInfoFrame\\Character-Plus", onClick = function()
      table.insert(WRT.db.notes, { name = "Nota " .. (#WRT.db.notes + 1), text = "" })
      WRT.db.noteSel = #WRT.db.notes
      WRT:Open("nota", "n" .. #WRT.db.notes)
    end }
    t[#t + 1] = { key = "pantalla", name = "Nota en pantalla", icon = "Interface\\Icons\\INV_Misc_Note_02", tip = "Muestra u oculta la nota en pantalla.", onClick = function() NF:Toggle() end }
    t[#t + 1] = { key = "bloquear", name = WRT.db and WRT.db.noteFrame.locked and "Desbloquear la nota" or "Bloquear la nota", icon = "Interface\\Icons\\INV_Misc_Key_03",
      tip = "Bloqueada, la nota no se mueve ni recibe clics.", onClick = function()
        WRT.db.noteFrame.locked = not WRT.db.noteFrame.locked
        if NF:IsShown() then NF:Apply() end
        WRT.Window:RefreshSide()
      end }
    return t
  end,
})
