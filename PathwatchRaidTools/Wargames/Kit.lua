--[[ Pathwatch Raid Tools - Wargames/Kit.lua
     Piezas de interfaz de las herramientas que vienen de Wargames Raid Tools, con los colores del Panel de Pathwatch. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = {}
WRT.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8X8"
local M = WRT.MEDIA
UI.WHITE = WHITE
UI.FONT = "Fonts\\FRIZQT__.TTF"
UI.SERIF = "Fonts\\FRIZQT__.TTF"

-- paleta (3.0.0: la del Panel de Pathwatch, pizarra oscura y acento turquesa)
UI.C = {
  bg = { 0.043, 0.051, 0.067 },
  panel = { 0.071, 0.082, 0.106 },
  row = { 0.071, 0.082, 0.106 },
  rowHi = { 0.098, 0.114, 0.145 },
  sel = { 0.10, 0.30, 0.28 },
  edge = { 0.150, 0.172, 0.212 },
  edgeHi = { 0.250, 0.290, 0.350 },
  gold = { 0.25, 0.86, 0.78 },
  goldDim = { 0.55, 0.60, 0.66 },
  text = { 0.92, 0.94, 0.96 },
  dim = { 0.55, 0.60, 0.66 },
  green = { 0.36, 0.86, 0.46 },
  red = { 1, 0.40, 0.40 },
}
local C = UI.C

function UI.Tex(parent, layer, c, a, sub)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
  t:SetTexture(WHITE)
  if c then t:SetVertexColor(c[1], c[2], c[3], a or 1) end
  return t
end

--- Borde de 1 px por dentro del marco.
function UI.Border(f, c, a, inset, layer)
  inset = inset or 0
  local e = {}
  local function edge(p1, p2, horiz)
    local t = f:CreateTexture(nil, layer or "BORDER")
    t:SetTexture(WHITE)
    t:SetPoint(p1, inset * (p1:find("LEFT") and 1 or -1), inset * (p1:find("TOP") and -1 or 1))
    t:SetPoint(p2, inset * (p2:find("LEFT") and 1 or -1), inset * (p2:find("TOP") and -1 or 1))
    if horiz then t:SetHeight(1) else t:SetWidth(1) end
    e[#e + 1] = t
  end
  edge("TOPLEFT", "TOPRIGHT", true)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  edge("TOPLEFT", "BOTTOMLEFT", false)
  edge("TOPRIGHT", "BOTTOMRIGHT", false)
  function e:SetColor(cc, aa) for _, t in ipairs(self) do t:SetVertexColor(cc[1], cc[2], cc[3], aa or 1) end end
  function e:Show() for _, t in ipairs(self) do t:Show() end end
  function e:Hide() for _, t in ipairs(self) do t:Hide() end end
  e:SetColor(c or C.edge, a)
  return e
end

function UI.Text(parent, size, color, font, flags, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  ns.P.UI.SetFont(fs, size or 12, flags or "", font)   -- (3.0.0) sigue la letra del Panel
  fs:SetShadowOffset(1, -1)
  fs:SetShadowColor(0, 0, 0, 0.9)
  color = color or C.text
  fs:SetTextColor(color[1], color[2], color[3])
  fs:SetJustifyH("LEFT")
  return fs
end

--- Caja (panel con fondo y borde). title: cabecera opcional dentro.
function UI.Box(parent, title, icon)
  local f = CreateFrame("Frame", nil, parent)
  f.bg = UI.Tex(f, "BACKGROUND", C.panel, 0.92)
  f.bg:SetAllPoints()
  f.edge = UI.Border(f, C.edge)
  if title then
    f.head = UI.Tex(f, "BORDER", { 0.13, 0.10, 0.07 }, 0.9)
    f.head:SetPoint("TOPLEFT", 1, -1); f.head:SetPoint("TOPRIGHT", -1, -1); f.head:SetHeight(26)
    if f.head.SetGradientAlpha then f.head:SetGradientAlpha("HORIZONTAL", 0.22, 0.15, 0.07, 0.95, 0.08, 0.07, 0.06, 0.4) end
    local x = 10
    if icon then
      f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(18, 18); f.icon:SetPoint("TOPLEFT", 8, -5)
      f.icon:SetTexture(icon); f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      x = 32
    end
    f.title = UI.Text(f, 13, C.gold, UI.SERIF)
    f.title:SetPoint("TOPLEFT", x, -7)
    f.title:SetText(title)
  end
  function f:Gold(on) self.edge:SetColor(on and C.edgeHi or C.edge) end
  return f
end

--- Línea dorada que se desvanece a los lados.
function UI.Divider(parent, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(M .. "Divider")
  t:SetHeight(6)
  t:SetVertexColor(1, 1, 1, 0.8)
  return t
end

--- Título de sección con línea a la derecha ("General ———").
function UI.SectionHeader(parent, text)
  local fs = UI.Text(parent, 14, C.gold, UI.SERIF)
  fs:SetText(text)
  local line = UI.Tex(parent, "ARTWORK", C.edgeHi, 0.55)
  line:SetHeight(1)
  line:SetPoint("LEFT", fs, "RIGHT", 10, -1)
  line:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
  if line.SetGradientAlpha then line:SetGradientAlpha("HORIZONTAL", 0.8, 0.62, 0.3, 0.8, 0.8, 0.62, 0.3, 0) end
  fs.line = line
  return fs
end

-------------------------------------------------------------------------------
-- Botones: "dark" (por defecto) y "gold" (activo / principal)
-------------------------------------------------------------------------------
local function paint(b)
  local gold = b.style == "gold" or b.active
  local hi = b.hover and b:IsEnabled() == 1
  if b:IsEnabled() ~= 1 then
    b.bg:SetVertexColor(0.05, 0.06, 0.075, 0.9)
    b.edge:SetColor({ 0.13, 0.15, 0.18 })
    b.text:SetTextColor(0.36, 0.40, 0.46)
    if b.icon then b.icon:SetDesaturated(true) end
    return
  end
  if b.icon then b.icon:SetDesaturated(false) end
  if gold then
    b.bg:SetVertexColor(0.25 * (hi and 0.75 or 0.55), 0.86 * (hi and 0.75 or 0.55), 0.78 * (hi and 0.75 or 0.55), 1)
    b.edge:SetColor(hi and { 0.55, 1, 0.94 } or C.gold)
    b.text:SetTextColor(1, 1, 1)
  else
    b.bg:SetVertexColor(hi and 0.098 or 0.071, hi and 0.114 or 0.082, hi and 0.145 or 0.106, 1)
    b.edge:SetColor(hi and C.gold or C.edgeHi)
    b.text:SetTextColor(hi and 1 or 0.92, hi and 1 or 0.94, hi and 1 or 0.96)
  end
end

function UI.Button(parent, text, w, h, style, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w or 120, h or 24)
  b.style = style or "dark"
  b.bg = UI.Tex(b, "BACKGROUND")
  b.bg:SetPoint("TOPLEFT", 1, -1); b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
  b.edge = UI.Border(b)
  b.text = UI.Text(b, 12)
  b.text:SetPoint("CENTER", 0, 0)
  b.text:SetJustifyH("CENTER")
  b:SetFontString(b.text)
  b:SetText(text or "")
  function b:SetIcon(path, size, coords)
    if not self.icon then
      self.icon = self:CreateTexture(nil, "ARTWORK")
    end
    size = size or (self:GetHeight() - 8)
    self.icon:SetSize(size, size)
    self.icon:SetTexture(path)
    if coords ~= false then self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    self.icon:ClearAllPoints()
    if (self:GetText() or "") == "" then
      self.icon:SetPoint("CENTER")
    else
      local tw = self.text:GetStringWidth()
      self.icon:SetPoint("CENTER", -(tw / 2) - 2, 0)
      self.text:ClearAllPoints()
      self.text:SetPoint("CENTER", size / 2 + 3, 0)
    end
  end
  function b:SetActive(on) self.active = on and true or nil; paint(self) end
  function b:SetStyle(s) self.style = s; paint(self) end
  function b:Repaint() paint(self) end
  b:SetScript("OnEnter", function(self)
    self.hover = true; paint(self)
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.tip[1], 0.25, 0.86, 0.78)
      for i = 2, #self.tip do GameTooltip:AddLine(self.tip[i], 1, 1, 1, true) end
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self) self.hover = nil; paint(self); GameTooltip:Hide() end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() == 1 then self.text:SetPoint("CENTER", self.icon and ((self.icon:GetWidth() / 2) + 4) or 1, -1) end end)
  b:SetScript("OnMouseUp", function(self)
    if self.icon and (self:GetText() or "") ~= "" then self.text:SetPoint("CENTER", self.icon:GetWidth() / 2 + 3, 0)
    else self.text:SetPoint("CENTER", 0, 0) end
  end)
  b:HookScript("OnEnable", paint)
  b:HookScript("OnDisable", paint)
  if onClick then b:SetScript("OnClick", onClick) end
  paint(b)
  return b
end

--- Ajusta el ancho del botón a su texto.
function UI.FitButton(b, pad, min)
  b:SetWidth(math.max(min or 0, b.text:GetStringWidth() + (pad or 24) + (b.icon and b.icon:GetWidth() + 6 or 0)))
end

-------------------------------------------------------------------------------
-- Interruptor (tipo píldora)
-------------------------------------------------------------------------------
function UI.Switch(parent, checked, onChange)
  local s = CreateFrame("Button", nil, parent)
  s:SetSize(38, 20)
  s.track = s:CreateTexture(nil, "ARTWORK")
  s.track:SetTexture(M .. "SwitchTrack"); s.track:SetAllPoints()
  s.knob = s:CreateTexture(nil, "OVERLAY")
  s.knob:SetTexture(M .. "SwitchKnob"); s.knob:SetSize(20, 20)
  function s:SetChecked(on)
    self.checked = on and true or false
    self.knob:ClearAllPoints()
    if self.checked then
      self.track:SetVertexColor(0.78, 0.60, 0.28)
      self.knob:SetPoint("RIGHT", 1, 0); self.knob:SetVertexColor(1, 0.95, 0.85)
    else
      self.track:SetVertexColor(0.22, 0.21, 0.2)
      self.knob:SetPoint("LEFT", -1, 0); self.knob:SetVertexColor(0.62, 0.6, 0.57)
    end
  end
  function s:GetChecked() return self.checked end
  s:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    PlaySound("igMainMenuOptionCheckBoxOn")
    if onChange then onChange(self.checked, self) end
  end)
  s:SetChecked(checked)
  return s
end

--- Fila de opción: interruptor + título + descripción.
function UI.SwitchRow(parent, title, desc, checked, onChange)
  local r = CreateFrame("Frame", nil, parent)
  r:SetHeight(desc and 34 or 24)
  r.switch = UI.Switch(r, checked, onChange)
  r.switch:SetPoint("TOPLEFT", 0, -2)
  r.title = UI.Text(r, 12, C.text)
  r.title:SetPoint("TOPLEFT", r.switch, "TOPRIGHT", 10, -3)
  r.title:SetText(title)
  if desc then
    r.desc = UI.Text(r, 10, C.dim)
    r.desc:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2)
    r.desc:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.desc:SetText(desc)
  end
  return r
end

-------------------------------------------------------------------------------
-- Deslizador
-------------------------------------------------------------------------------
function UI.Slider(parent, w, min, max, step, value, onChange, fmt)
  local s = CreateFrame("Slider", nil, parent)
  s:SetSize(w or 140, 16)
  s:SetOrientation("HORIZONTAL")
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step or 1)
  s.track = UI.Tex(s, "BACKGROUND", { 0.16, 0.15, 0.14 })
  s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT"); s.track:SetHeight(4)
  s.fill = UI.Tex(s, "ARTWORK", { 0.78, 0.6, 0.28 })
  s.fill:SetPoint("LEFT"); s.fill:SetHeight(4)
  s:SetThumbTexture(WHITE)
  local th = s:GetThumbTexture()
  th:SetSize(4, 14); th:SetVertexColor(1, 0.9, 0.7)
  s.val = UI.Text(s, 12, C.gold)
  s.val:SetPoint("LEFT", s, "RIGHT", 12, 0)
  local function upd(self, v)
    local lo, hi = self:GetMinMaxValues()
    self.fill:SetWidth(math.max(1, (v - lo) / (hi - lo) * self:GetWidth()))
    self.val:SetText(fmt and fmt(v) or tostring(v))
  end
  s:SetScript("OnValueChanged", function(self, v)
    v = math.floor(v / (step or 1) + 0.5) * (step or 1)
    upd(self, v)
    if onChange and not self.quiet then onChange(v) end
  end)
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * (step or 1)) end)
  s.quiet = true; s:SetValue(value or min); s.quiet = nil
  upd(s, value or min)
  return s
end

-------------------------------------------------------------------------------
-- Casilla de texto (con texto de ayuda)
-------------------------------------------------------------------------------
function UI.Edit(parent, w, h, hint)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w or 200, h or 22)
  e:SetAutoFocus(false)
  ns.P.UI.SetFont(e, 12, "")
  e:SetTextColor(C.text[1], C.text[2], C.text[3])
  e:SetTextInsets(8, 8, 0, 0)
  e.bg = UI.Tex(e, "BACKGROUND", { 0.03, 0.03, 0.03 }, 0.9); e.bg:SetAllPoints()
  e.edge = UI.Border(e, { 0.45, 0.36, 0.2 })
  e.hint = UI.Text(e, 11, { 0.45, 0.43, 0.4 })
  e.hint:SetPoint("LEFT", 8, 0)
  e.hint:SetText(hint or "")
  local function upd(self) if (self:GetText() or "") == "" and not self.focus then self.hint:Show() else self.hint:Hide() end end
  e:SetScript("OnEditFocusGained", function(self) self.focus = true; self.edge:SetColor(C.gold); upd(self) end)
  e:SetScript("OnEditFocusLost", function(self) self.focus = nil; self.edge:SetColor({ 0.45, 0.36, 0.2 }); upd(self) end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTextChanged", function(self) upd(self); if self.onChange then self.onChange(self) end end)
  upd(e)
  return e
end

-------------------------------------------------------------------------------
-- Zona con desplazamiento (rueda del ratón y barra fina)
-------------------------------------------------------------------------------
function UI.Scroll(parent)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(10, 10)
  sf:SetScrollChild(child)
  sf.child = child
  local bar = CreateFrame("Frame", nil, sf)
  bar:SetWidth(4)
  bar:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 6, 0)
  bar.bg = UI.Tex(bar, "BACKGROUND", { 0.15, 0.13, 0.1 }, 0.8); bar.bg:SetAllPoints()
  bar.th = UI.Tex(bar, "ARTWORK", { 0.75, 0.58, 0.28 }, 0.9); bar.th:SetWidth(4)
  sf.bar = bar
  function sf:Update()
    local h, vh = child:GetHeight(), self:GetHeight()
    local max = math.max(0, h - vh)
    if self:GetVerticalScroll() > max then self:SetVerticalScroll(max) end
    if max <= 0 then bar:Hide() return end
    bar:Show()
    local th = math.max(20, vh * vh / h)
    bar.th:SetHeight(th)
    bar.th:ClearAllPoints()
    bar.th:SetPoint("TOP", bar, "TOP", 0, -(vh - th) * (self:GetVerticalScroll() / max))
  end
  function sf:SetContentHeight(h)
    child:SetHeight(math.max(1, h))
    self:Update()
  end
  function sf:ScrollTo(y)
    local max = math.max(0, child:GetHeight() - self:GetHeight())
    self:SetVerticalScroll(math.min(max, math.max(0, y)))
    self:Update()
  end
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, d) self:ScrollTo(self:GetVerticalScroll() - d * 48) end)
  sf:SetScript("OnSizeChanged", function(self, w) child:SetWidth(w); self:Update() end)
  return sf, child
end

-------------------------------------------------------------------------------
-- Icono redondo con aro dorado
-------------------------------------------------------------------------------
function UI.CircleIcon(parent, size, layer)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  f.icon = f:CreateTexture(nil, layer or "ARTWORK")
  f.icon:SetPoint("TOPLEFT", size * 0.08, -size * 0.08)
  f.icon:SetPoint("BOTTOMRIGHT", -size * 0.08, size * 0.08)
  f.ring = f:CreateTexture(nil, "OVERLAY")
  f.ring:SetTexture(M .. "Ring")
  f.ring:SetAllPoints()
  function f:SetIcon(path)
    if path and SetPortraitToTexture and path:lower():find("icons") then
      SetPortraitToTexture(self.icon, path)
      self.icon:SetTexCoord(0, 1, 0, 1)
    else
      self.icon:SetTexture(path)
      self.icon:SetTexCoord(0, 1, 0, 1)
    end
  end
  return f
end

--- Pequeño texto de ayuda al pasar el ratón.
function UI.Tip(frame, title, ...)
  local lines = { ... }
  frame:EnableMouse(true)
  frame:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title, 1, 0.82, 0.3)
    for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

--- Fila genérica de lista (fondo oscuro, borde y resaltado).
function UI.Row(parent, h)
  local r = CreateFrame("Button", nil, parent)
  r:SetHeight(h or 40)
  r.bg = UI.Tex(r, "BACKGROUND", C.row, 0.95); r.bg:SetAllPoints()
  r.edge = UI.Border(r, { 0.2, 0.17, 0.13 })
  r.hl = UI.Tex(r, "BORDER", { 1, 0.8, 0.4 }, 0.06); r.hl:SetAllPoints(); r.hl:Hide()
  function r:SetSelected(on)
    self.selected = on
    if on then
      self.bg:SetVertexColor(C.sel[1], C.sel[2], C.sel[3], 0.85)
      self.edge:SetColor(C.edgeHi)
    else
      self.bg:SetVertexColor(C.row[1], C.row[2], C.row[3], 0.95)
      self.edge:SetColor({ 0.2, 0.17, 0.13 })
    end
  end
  r:SetScript("OnEnter", function(self) self.hl:Show(); if not self.selected then self.edge:SetColor({ 0.42, 0.33, 0.18 }) end if self.onEnter then self:onEnter() end end)
  r:SetScript("OnLeave", function(self) self.hl:Hide(); if not self.selected then self.edge:SetColor({ 0.2, 0.17, 0.13 }) end GameTooltip:Hide() end)
  return r
end

--- Color de dificultad para un nivel (como las misiones).
function UI.LevelColor(lvl)
  if not lvl or not GetQuestDifficultyColor then return "|cffffd100" end
  local c = GetQuestDifficultyColor(lvl)
  return ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255)
end

--- SetShown / SetEnabled no existen en 3.3.5.
function UI.Shown(f, on) if on then f:Show() else f:Hide() end end
function UI.Enabled(b, on) if on then b:Enable() else b:Disable() end end
