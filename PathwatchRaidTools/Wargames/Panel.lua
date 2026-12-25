--[[ Wargames Raid Tools - UI/Panel.lua
     Ventanitas flotantes propias (CD de banda, utilitarios, medidor, pase de lista): cabecera con icono y título,
     filas con barra, icono y dos textos; se mueven arrastrando la cabecera y guardan su sitio en WargamesRaidToolsDB.panels.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = WRT.UI
local C = UI.C
local WHITE = UI.WHITE
local BAR = "Interface\\TargetingFrame\\UI-StatusBar"

WRT.panels = {}

local function pdb(key, def)
  WRT.db.panels = WRT.db.panels or {}
  local d = WRT.db.panels[key]
  if not d then
    d = {}
    WRT.db.panels[key] = d
  end
  for k, v in pairs(def or {}) do if d[k] == nil then d[k] = type(v) == "table" and { unpack(v) } or v end end
  return d
end

local function ClassRGB(class)
  local c = class and RAID_CLASS_COLORS[class]
  if c then return c.r, c.g, c.b end
  return 0.75, 0.62, 0.38
end
UI.ClassRGB = ClassRGB

--- (3.0.0) Ya no hay ventanitas propias de Wargames: todas son las de Pathwatch (UI/Extra.lua), con su aspecto,
--- su menú, «Mover todo» y «Recolocar ventanitas». «settings» añade «Ajustes...» al menú.
function UI.Floating(key, opts)
  local PUI = ns.P.UI
  local o = {}
  for k, v in pairs(opts) do o[k] = v end
  if opts.settings then
    local menu = opts.menu
    o.menu = function(panel, items)
      if menu then menu(panel, items) end
      items[#items + 1] = { text = "Ajustes...", func = opts.settings }
    end
  end
  local f = PUI.Floating("wg_" .. key, o)
  WRT.panels[key] = f
  return f
end

-------------------------------------------------------------------------------
-- Menú desplegable propio (una columna de botones), con submenús de un nivel
-------------------------------------------------------------------------------
local menu
function UI.Menu()
  if menu then return menu end
  menu = CreateFrame("Frame", "WargamesRTMenu", UIParent)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetClampedToScreen(true)
  menu.bg = UI.Tex(menu, "BACKGROUND", C.bg, 0.97); menu.bg:SetAllPoints()
  menu.edge = UI.Border(menu, C.edgeHi)
  menu.btns = {}
  menu:Hide()
  menu:EnableMouse(true)
  tinsert(UISpecialFrames, "WargamesRTMenu")
  local closer = CreateFrame("Button", nil, menu)
  closer:SetFrameStrata("FULLSCREEN")
  closer:SetAllPoints(UIParent)
  closer:RegisterForClicks("AnyUp")
  closer:SetScript("OnClick", function() menu:Hide() end)
  function menu:Open(anchor, items)
    local w = 140
    for i, it in ipairs(items) do
      local b = self.btns[i]
      if not b then
        b = CreateFrame("Button", nil, self)
        b:SetHeight(18)
        b.hl = UI.Tex(b, "BACKGROUND", { 0.45, 0.32, 0.12 }, 0.6); b.hl:SetAllPoints(); b.hl:Hide()
        b.check = b:CreateTexture(nil, "ARTWORK"); b.check:SetSize(12, 12); b.check:SetPoint("LEFT", 4, 0)
        b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        b.t = UI.Text(b, 11, C.text); b.t:SetPoint("LEFT", 18, 0)
        b:SetScript("OnEnter", function(s) if not s.title then s.hl:Show() end end)
        b:SetScript("OnLeave", function(s) s.hl:Hide() end)
        self.btns[i] = b
      end
      b.title = it.title
      b.t:SetText(it.text or "")
      if it.title then b.t:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) else b.t:SetTextColor(C.text[1], C.text[2], C.text[3]) end
      UI.Shown(b.check, it.checked)
      b:SetScript("OnClick", function() if it.title then return end self:Hide(); if it.func then it.func() end end)
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18); b:SetPoint("RIGHT", -4, 0)
      b:Show()
      w = math.max(w, b.t:GetStringWidth() + 34)
    end
    for i = #items + 1, #self.btns do self.btns[i]:Hide() end
    self:SetSize(w, #items * 18 + 8)
    self:ClearAllPoints()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s + 6, y / s + 6)
    self:Show()
    closer:Show()
  end
  menu:SetScript("OnHide", function() closer:Hide() end)
  return menu
end

-------------------------------------------------------------------------------
-- Utilidades compartidas
-------------------------------------------------------------------------------
function WRT.Short(n)
  n = n or 0
  if n >= 1e6 then return ("%.2fM"):format(n / 1e6) end
  if n >= 1e4 then return ("%.1fK"):format(n / 1e3) end
  return tostring(math.floor(n + 0.5))
end

function WRT.Clock(s)
  s = math.max(0, math.floor((s or 0) + 0.5))
  if s >= 60 then return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
  return s .. "s"
end

--- Anuncia según el modo: "none" | "self" | "group".
function WRT:Announce(mode, msg)
  if mode == "self" then self:Print(msg)
  elseif mode == "group" then
    local chan = self:Channel()
    if chan then SendChatMessage((msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), chan) else self:Print(msg) end
  end
end

--- Desplegable sencillo para las páginas de ajustes: un botón que abre el menú propio.
function UI.Choice(parent, w, choices, get, set)
  local b = UI.Button(parent, "", w or 160, 24, "dark")
  local function label()
    for _, c in ipairs(choices) do if c[1] == get() then return c[2] end end
    return tostring(get())
  end
  b.text:SetText(label() .. "  |cffbb9955v|r")
  b:SetScript("OnClick", function()
    local items = {}
    for _, c in ipairs(choices) do
      items[#items + 1] = { text = c[2], checked = c[1] == get(), func = function() set(c[1]); b.text:SetText(label() .. "  |cffbb9955v|r") end }
    end
    UI.Menu():Open(b, items)
  end)
  return b
end

UI.CHANNELS = { { "none", "No avisar" }, { "self", "Solo a mí" }, { "group", "Al grupo" } }

-------------------------------------------------------------------------------
-- Diálogos: pregunta con casilla, confirmar y caja de texto para copiar o pegar
-------------------------------------------------------------------------------
local dlg
local function Dialog()
  if dlg then return dlg end
  dlg = CreateFrame("Frame", "WargamesRTDialog", UIParent)
  dlg:SetFrameStrata("FULLSCREEN_DIALOG"); dlg:SetToplevel(true)
  dlg:SetSize(420, 150); dlg:SetPoint("CENTER", 0, 120)
  dlg:EnableMouse(true); dlg:SetMovable(true); dlg:RegisterForDrag("LeftButton")
  dlg:SetScript("OnDragStart", dlg.StartMoving); dlg:SetScript("OnDragStop", dlg.StopMovingOrSizing)
  dlg.bg = UI.Tex(dlg, "BACKGROUND", C.bg, 0.98); dlg.bg:SetAllPoints()
  dlg.edge = UI.Border(dlg, C.edgeHi)
  dlg.title = UI.Text(dlg, 14, C.gold, UI.SERIF); dlg.title:SetPoint("TOPLEFT", 14, -12); dlg.title:SetPoint("RIGHT", -14, 0)
  dlg.edit = UI.Edit(dlg, 392, 24); dlg.edit:SetPoint("TOPLEFT", 14, -42)
  -- caja grande de varias líneas
  dlg.sf = CreateFrame("ScrollFrame", "WargamesRTDialogScroll", dlg, "UIPanelScrollFrameTemplate")
  dlg.sf:SetPoint("TOPLEFT", 14, -40); dlg.sf:SetPoint("BOTTOMRIGHT", -34, 46)
  dlg.sfbg = UI.Tex(dlg, "BORDER", { 0.03, 0.03, 0.03 }, 0.9); dlg.sfbg:SetPoint("TOPLEFT", dlg.sf, -4, 4); dlg.sfbg:SetPoint("BOTTOMRIGHT", dlg.sf, 24, -4)
  dlg.big = CreateFrame("EditBox", nil, dlg.sf)
  dlg.big:SetMultiLine(true); dlg.big:SetAutoFocus(false); ns.P.UI.SetFont(dlg.big, 11, ""); dlg.big:SetWidth(360)
  dlg.big:SetScript("OnEscapePressed", function() dlg:Hide() end)
  dlg.sf:SetScrollChild(dlg.big)
  dlg.ok = UI.Button(dlg, "Aceptar", 110, 26, "gold"); dlg.ok:SetPoint("BOTTOMRIGHT", -130, 12)
  dlg.cancel = UI.Button(dlg, "Cancelar", 110, 26, "dark", function() dlg:Hide() end); dlg.cancel:SetPoint("BOTTOMRIGHT", -14, 12)
  dlg.edit:SetScript("OnEnterPressed", function() dlg.ok:Click() end)
  dlg.edit:SetScript("OnEscapePressed", function() dlg:Hide() end)
  tinsert(UISpecialFrames, "WargamesRTDialog")
  return dlg
end

local function Mode(d, kind)
  UI.Shown(d.edit, kind == "prompt")
  UI.Shown(d.sf, kind == "box"); UI.Shown(d.sfbg, kind == "box")
  d:SetSize(kind == "box" and 460 or 420, kind == "box" and 300 or (kind == "prompt" and 116 or 96))
  d.big:SetWidth(kind == "box" and 400 or 360)
end

function UI.Prompt(title, value, onOk)
  local d = Dialog(); Mode(d, "prompt")
  d.title:SetText(title)
  d.edit:SetText(value or ""); d.edit:SetFocus(); d.edit:HighlightText()
  d.ok.text:SetText("Aceptar"); d.cancel:Show()
  d.ok:SetScript("OnClick", function() local t = d.edit:GetText(); d:Hide(); if onOk then onOk(t) end end)
  d:Show()
end

function UI.Confirm(title, onYes)
  local d = Dialog(); Mode(d, "confirm")
  d.title:SetText(title)
  d.ok.text:SetText("Sí"); d.cancel:Show()
  d.ok:SetScript("OnClick", function() d:Hide(); if onYes then onYes() end end)
  d:Show()
end

--- Sin onOk: muestra el texto para copiarlo (Ctrl+C). Con onOk: caja para pegar (Ctrl+V) y botón okLabel.
function UI.CopyBox(title, text, onOk, okLabel)
  local d = Dialog(); Mode(d, "box")
  d.title:SetText(title .. (onOk and "  |cff999999(pega con Ctrl+V)|r" or "  |cff999999(copia con Ctrl+C)|r"))
  d.big:SetText(text or ""); d.big:SetFocus(); d.big:HighlightText()
  if onOk then
    d.ok.text:SetText(okLabel or "Aceptar"); d.cancel:Show()
    d.ok:SetScript("OnClick", function() local t = d.big:GetText(); d:Hide(); onOk(t) end)
  else
    d.ok.text:SetText("Cerrar"); d.cancel:Hide()
    d.ok:SetScript("OnClick", function() d:Hide() end)
  end
  d:Show()
end

-------------------------------------------------------------------------------
-- Casilla de varias líneas con desplazamiento
-------------------------------------------------------------------------------
local multiN = 0
function UI.MultiEdit(parent, readOnly)
  multiN = multiN + 1
  local f = CreateFrame("Frame", nil, parent)
  f.bg = UI.Tex(f, "BACKGROUND", { 0.03, 0.03, 0.03 }, 0.9); f.bg:SetAllPoints()
  f.edge = UI.Border(f, { 0.45, 0.36, 0.2 })
  local sf = CreateFrame("ScrollFrame", "WargamesRTMulti" .. multiN, f, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 6, -6); sf:SetPoint("BOTTOMRIGHT", -26, 6)
  local e = CreateFrame("EditBox", nil, sf)
  e:SetMultiLine(true); e:SetAutoFocus(false); ns.P.UI.SetFont(e, 12, ""); e:SetTextColor(C.text[1], C.text[2], C.text[3])
  e:SetWidth(300); e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnCursorChanged", function(self, _, y, _, h)
    local top, vh = sf:GetVerticalScroll(), sf:GetHeight()
    y = -y
    if y < top then sf:SetVerticalScroll(y) elseif y + h > top + vh then sf:SetVerticalScroll(y + h - vh) end
  end)
  if readOnly then e:SetScript("OnTextChanged", function(self, user) if user and self.locked then self:SetText(self.locked) end end) end
  sf:SetScrollChild(e)
  f:SetScript("OnSizeChanged", function(_, w) e:SetWidth(math.max(50, w - 36)) end)
  f:EnableMouse(true); f:SetScript("OnMouseDown", function() e:SetFocus() end)
  f.edit, f.scroll = e, sf
  return f
end
