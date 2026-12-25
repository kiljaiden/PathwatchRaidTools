--[[ Pathwatch Raid Tools - Modules/Pantallas.lua
     Pantallas de mensajes (idea de los «overlays» de PhenomRaidTools, código propio): marcos en pantalla donde
     llegan los mensajes de los planes de jefe. Cada pantalla enseña texto, iconos o barras, crece hacia donde
     quieras, empieza en su ancla o centrada en ella, y tiene su propia fuente, tamaño, contorno y sombra.
     De serie: mensajes arriba, enfriamientos de sanación a la izquierda y de utilidad a la derecha, más dos
     listas: «Lo próximo para ti» (cuenta atrás de tus asignaciones) y «Vista del líder» (tiempo de combate y lo
     siguiente del plan). La demo (/prt demo) enseña un combate de ejemplo en todas.
       P.Overlay:Push(destino, { text, icon, duration, at, pre, color, sound })   destino: "msg", "heal", "util" o clave
       P.Overlay:SetList(destino, { {texto, derecha, icon=, color=} })            listas: "next", "lead", "ttk" ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

local O = {}
P.Overlay = O

local KINDS = { { "text", "Texto" }, { "icons", "Iconos con texto" }, { "bars", "Barras" } }
local GROWS = { { "DOWN", "Hacia abajo" }, { "UP", "Hacia arriba" }, { "RIGHT", "Hacia la derecha" }, { "LEFT", "Hacia la izquierda" } }
local ALIGNS = { { "CENTER", "Centrado" }, { "LEFT", "A la izquierda" }, { "RIGHT", "A la derecha" } }
local OUTLINES = { { "", "Sin contorno" }, { "OUTLINE", "Contorno" }, { "THICKOUTLINE", "Contorno grueso" } }

local function def(key, name, kind, point, size, accepts, extra)
  local t = { key = key, name = name, kind = kind, grow = "DOWN", from = "anchor", align = "CENTER", font = "",
              size = size, outline = "OUTLINE", shadow = true, point = point, max = 5, width = 320, barH = 22, iconSize = 28,
              bg = false, enabled = true, accepts = accepts }
  for k, v in pairs(extra or {}) do t[k] = v end
  return t
end
local M = P:Module({
  key = "pantallas", name = "Pantallas de mensajes", group = "planes", order = 20,
  icon = "Interface\\Icons\\INV_Misc_Note_02",
  desc = "Dónde y cómo ves los mensajes de los planes: texto, iconos o barras, con tu fuente y tamaño. Demo incluida.",
  defaults = {
    list = {
      __noMerge = true,   -- la lista es del usuario: no se rellena con las de serie si borra alguna
      def("msg", "Mensajes", "text", { "TOP", "TOP", 0, -150 }, 22, { msg = true }),
      def("heal", "Enfriamientos de sanación", "bars", { "LEFT", "CENTER", -420, 60 }, 13, { heal = true }, { width = 230, align = "LEFT", max = 6 }),
      def("util", "Enfriamientos de utilidad", "bars", { "RIGHT", "CENTER", 420, 60 }, 13, { util = true }, { width = 230, align = "LEFT", max = 6 }),
      def("next", "Lo próximo para ti", "icons", { "TOPLEFT", "CENTER", 220, -120 }, 12, { next = true }, { width = 260, align = "LEFT", max = 4, iconSize = 20, bg = true }),
      def("lead", "Vista del líder", "icons", { "TOPRIGHT", "CENTER", -220, -120 }, 12, { lead = true, ttk = true }, { width = 280, align = "LEFT", max = 7, iconSize = 18, bg = true }),
    },
    locked = true, preEarly = 5, sound = "Sound\\Interface\\RaidWarning.wav",
  },
})
local function mdb() return P.db.pantallas end

-------------------------------------------------------------------------------
-- Texto: marcas de banda, iconos de hechizo y segundos restantes
-------------------------------------------------------------------------------
function O.Format(text, remaining)
  text = tostring(text or "")
  text = text:gsub("{rt(%d)}", function(n) return ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t"):format(tonumber(n)) end)
  text = text:gsub("{spell:(%d+)}", function(id) local _, _, icon = GetSpellInfo(tonumber(id)); return icon and ("|T%s:0|t"):format(icon) or "" end)
  local marks = { star = 1, estrella = 1, circle = 2, circulo = 2, diamond = 3, diamante = 3, triangle = 4, triangulo = 4, moon = 5, luna = 5,
                  square = 6, cuadrado = 6, cross = 7, cruz = 7, skull = 8, calavera = 8 }
  text = text:gsub("{(%a+)}", function(w) local n = marks[w:lower()]; if n then return ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:0|t"):format(n) end end)
  if remaining then text = text:gsub("%%%.0f", ("%d"):format(math.ceil(math.max(0, remaining)))) end
  return text
end

-------------------------------------------------------------------------------
-- Marcos
-------------------------------------------------------------------------------
O.frames, O.items, O.lists = {}, {}, {}

local function Conf(key) for _, c in ipairs(mdb().list) do if c.key == key then return c end end end
O.Conf = Conf

local function MakeRow(f)
  local r = CreateFrame("Frame", nil, f)
  r.bar = CreateFrame("StatusBar", nil, r); r.bar:SetStatusBarTexture(P.MEDIA .. "Bar"); r.bar:SetMinMaxValues(0, 1)
  r.bar.bg = r.bar:CreateTexture(nil, "BACKGROUND"); r.bar.bg:SetAllPoints(); r.bar.bg:SetTexture(UI.WHITE); r.bar.bg:SetVertexColor(0.05, 0.06, 0.08, 0.75)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.text = r:CreateFontString(nil, "OVERLAY")
  r.right = r:CreateFontString(nil, "OVERLAY"); r.right:SetJustifyH("RIGHT")
  return r
end

function O:Frame(key)
  local c = Conf(key)
  if not c then return end
  local f = self.frames[key]
  if not f then
    f = CreateFrame("Frame", "PathwatchRT_Pantalla_" .. key, UIParent)
    f:SetFrameStrata("HIGH"); f:SetClampedToScreen(true); f:SetMovable(true)
    f.bg = UI.Tex(f, "BACKGROUND", C.bg, 0.7); f.bg:SetAllPoints()
    f.mover = CreateFrame("Frame", nil, f)
    f.mover:SetAllPoints(); f.mover:EnableMouse(true); f.mover:RegisterForDrag("LeftButton")
    f.mover.bg = UI.Tex(f.mover, "OVERLAY", C.accent, 0.18); f.mover.bg:SetAllPoints()
    f.mover.edge = UI.Border(f.mover, C.accent, 0.9, 0, "OVERLAY")
    f.mover.text = UI.Text(f.mover, 11, C.text, "OUTLINE"); f.mover.text:SetPoint("CENTER")
    f.mover:SetScript("OnDragStart", function() f:StartMoving() end)
    f.mover:SetScript("OnDragStop", function()
      f:StopMovingOrSizing()
      local cx, cy = f:GetCenter()
      local ux, uy = UIParent:GetCenter()
      local p = c.point
      -- se guarda respecto al centro de la pantalla para que no dependa del tamaño
      local ax = (p[1]:find("LEFT") and f:GetLeft()) or (p[1]:find("RIGHT") and f:GetRight()) or cx
      local ay = (p[1]:find("TOP") and f:GetTop()) or (p[1]:find("BOTTOM") and f:GetBottom()) or cy
      c.point = { p[1], "CENTER", math.floor(ax - ux + 0.5), math.floor(ay - uy + 0.5) }
      self:Apply(key)
    end)
    f.rows = {}
    self.frames[key] = f
    self.items[key] = self.items[key] or {}
  end
  return f
end

function O:Apply(key)
  local c, f = Conf(key), self:Frame(key)
  if not f then return end
  f:ClearAllPoints()
  f:SetPoint(c.point[1], UIParent, c.point[2], c.point[3], c.point[4])
  local h = c.kind == "text" and (c.size + 6) or (c.kind == "bars" and c.barH or c.iconSize + 4)
  f.rowH = h
  f:SetWidth(c.width)
  f:SetHeight(h)
  UI.Shown(f.bg, c.bg)
  f.mover.text:SetText(c.name .. "\n|cff8c99a8arrastra para moverla|r")
  UI.Shown(f.mover, not mdb().locked)
  if not mdb().locked then f:Show(); f:SetHeight(math.max(h, 40)) end
  for _, r in ipairs(f.rows) do r:Hide() end
end
function O:ApplyAll() for _, c in ipairs(mdb().list) do self:Apply(c.key) end; self:Render() end

-- qué pantalla recibe un destino
local function Targets(dest)
  local out = {}
  for _, c in ipairs(mdb().list) do if c.enabled and (c.key == dest or (c.accepts and c.accepts[dest])) then out[#out + 1] = c.key end end
  if #out == 0 and dest ~= "msg" then return Targets("msg") end
  return out
end

--- Mensaje que se va solo. it = { text, icon, duration, at (hora en GetTime en que hay que pulsar), pre, color, sound }
function O:Push(dest, it)
  it.born = GetTime()
  it.duration = it.duration or 5
  if it.at then it.die = it.at + 2 else it.die = it.born + it.duration end
  for _, key in ipairs(Targets(dest)) do
    local list = self.items[key] or {}
    self.items[key] = list
    local copy = {}
    for k, v in pairs(it) do copy[k] = v end
    table.insert(list, copy)
  end
  if it.sound ~= false then D.PlaySound(it.sound or mdb().sound) end
  self:Render()
end
--- Lista fija (sustituye a la anterior).
function O:SetList(dest, lines)
  for _, key in ipairs(Targets(dest)) do self.lists[key] = self.lists[key] or {}; self.lists[key][dest] = lines end
  self:Render()
end
function O:Clear(dest)
  if dest then for _, key in ipairs(Targets(dest)) do self.items[key] = {}; if self.lists[key] then self.lists[key][dest] = nil end end
  else for k in pairs(self.items) do self.items[k] = {} end; wipe(self.lists) end
  self:Render()
end

local function Paint(r, c, e, now)
  local h = r.h
  local font = UI.Face(c.font)   -- "" = la fuente del Panel; el tamaño es el de la pantalla
  UI.SetFont(r.text, c.size, c.outline or "", font, true)
  UI.SetFont(r.right, math.max(8, c.size - 1), c.outline or "", font, true)
  if c.shadow then r.text:SetShadowOffset(1, -1); r.text:SetShadowColor(0, 0, 0, 0.9) else r.text:SetShadowOffset(0, 0) end
  r.right:SetShadowOffset(r.text:GetShadowOffset())
  local remain = e.at and (e.at - now) or (e.die and e.die - now)
  local txt = O.Format(e.text or e[1], e.at and remain or remain)
  local right = e[2]
  if e.at then
    if remain > 0 then right = ("%.1f"):format(remain) else txt = "|cffff6666¡YA!|r " .. txt; right = "" end
  end
  local col = e.color or C.text
  r.text:SetTextColor(col[1], col[2], col[3])
  r.text:SetText(txt); r.right:SetText(right or "")
  r.icon:ClearAllPoints(); r.text:ClearAllPoints(); r.right:ClearAllPoints(); r.bar:ClearAllPoints()
  if c.kind == "text" then
    r.icon:Hide(); r.bar:Hide(); r.right:Hide()
    r.text:SetAllPoints(); r.text:SetJustifyH(c.align or "CENTER")
    if e.icon then r.text:SetText(("|T%s:0|t %s"):format(e.icon, txt)) end
  else
    local isz = c.kind == "bars" and h or c.iconSize
    if e.icon then r.icon:SetTexture(e.icon); r.icon:SetSize(isz, isz); r.icon:SetPoint("LEFT"); r.icon:Show() else r.icon:SetSize(0.1, isz); r.icon:SetPoint("LEFT"); r.icon:Hide() end
    r.right:Show(); r.right:SetPoint("RIGHT", -4, 0)
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 5, 0); r.text:SetPoint("RIGHT", r.right, "LEFT", -4, 0); r.text:SetJustifyH(c.align == "CENTER" and "CENTER" or c.align or "LEFT")
    if c.kind == "bars" then
      r.bar:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 1, 0); r.bar:SetPoint("BOTTOMRIGHT")
      r.bar:Show()
      local total = e.at and (e.pre or 5) or (e.duration or 5)
      local v = e.value or (remain and total > 0 and math.max(0, math.min(1, remain / total))) or 1
      local bc = e.barColor or (e.at and remain and remain <= 0 and C.bad) or C.accent
      r.bar:SetStatusBarColor(bc[1], bc[2], bc[3], 0.85); r.bar:SetValue(v)
    else r.bar:Hide() end
  end
  -- se apaga en el último medio segundo
  local a = 1
  if e.die and not e.at then a = math.max(0, math.min(1, (e.die - now) / 0.5)) end
  r:SetAlpha(a)
end

function O:Render()
  local now = GetTime()
  local busy = false
  for _, c in ipairs(mdb().list) do
    local f = self:Frame(c.key)
    local list = self.items[c.key] or {}
    for i = #list, 1, -1 do if list[i].die and list[i].die < now then table.remove(list, i) end end
    local show = {}
    for _, lines in pairs(self.lists[c.key] or {}) do for _, l in ipairs(lines) do show[#show + 1] = l end end
    for _, e in ipairs(list) do show[#show + 1] = e end
    local n = math.min(#show, c.max or 5)
    local h = f.rowH or 24
    for i = 1, n do
      local r = f.rows[i] or MakeRow(f)
      f.rows[i] = r
      r.h = h
      r:ClearAllPoints()
      local g = c.grow or "DOWN"
      local off = (i - 1) * (h + 2)
      local anchorTop = c.from ~= "center"
      if g == "DOWN" then r:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -off); r:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -off)
      elseif g == "UP" then r:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, off); r:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, off)
      elseif g == "RIGHT" then r:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (c.width + 4), 0); r:SetWidth(c.width)
      else r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(i - 1) * (c.width + 4), 0); r:SetWidth(c.width) end
      r:SetHeight(h)
      Paint(r, c, show[i], now)
      r:Show()
    end
    for i = n + 1, #f.rows do f.rows[i]:Hide() end
    if mdb().locked then
      local vert = c.grow == "DOWN" or c.grow == "UP"
      if n > 0 and c.enabled then
        f:SetHeight(vert and (n * (h + 2)) or h)
        f:Show()
      else f:Hide() end
    end
    if #list > 0 then busy = true end
  end
  O.ticker:Run(busy)
end
O.ticker = CreateFrame("Frame")
function O.ticker:Run(on) if on then self:Show() else self:Hide() end end
local acc = 0
O.ticker:SetScript("OnUpdate", function(_, el) acc = acc + el; if acc > 0.1 then acc = 0; O:Render() end end)
O.ticker:Hide()

function O:SetLocked(on)
  mdb().locked = on and true or false
  if not on then
    -- de prueba, para ver dónde está cada una
    for _, c in ipairs(mdb().list) do
      if not (self.items[c.key] and #self.items[c.key] > 0) then
        self.lists[c.key] = self.lists[c.key] or {}
        self.lists[c.key].demo = { { c.name, "", icon = "Interface\\Icons\\INV_Misc_Note_02" } }
      end
    end
  else for _, l in pairs(self.lists) do l.demo = nil end end
  self:ApplyAll()
end

-------------------------------------------------------------------------------
-- Demo: un combate de ejemplo de unos 40 segundos en todas las pantallas
-------------------------------------------------------------------------------
local demoTimers = {}
function O:Demo()
  for _, t in ipairs(demoTimers) do t:Cancel() end
  wipe(demoTimers)
  local pre = mdb().preEarly or 5
  local start = GetTime()
  local function at(s, fn) demoTimers[#demoTimers + 1] = P:After(s, fn) end
  P:Print("demo de las pantallas: unos 40 segundos.")
  at(0, function() O:Push("msg", { text = "Demo de Pathwatch: así verás los mensajes", duration = 4 }) end)
  at(3, function() O:Push("heal", { text = "Himno divino", icon = select(3, GetSpellInfo(64843)), at = GetTime() + pre, pre = pre }) end)
  at(6, function() O:Push("util", { text = "Heroísmo", icon = select(3, GetSpellInfo(32182)), at = GetTime() + pre, pre = pre }) end)
  at(9, function() O:Push("msg", { text = "{rt8} Separaos: quedan %.0f s", duration = 6, color = C.warn }) end)
  at(14, function() O:Push("msg", { text = "{spell:69762} Desencadenar magia en ti: ¡aléjate!", duration = 5, color = C.bad }) end)
  at(18, function() O:Push("heal", { text = "Maestría en auras", icon = select(3, GetSpellInfo(31821)), at = GetTime() + pre, pre = pre }) end)
  at(22, function() O:Push("util", { text = "Mano de sacrificio en el tanque", icon = select(3, GetSpellInfo(6940)), at = GetTime() + pre, pre = pre }) end)
  local function upcoming()
    local el = GetTime() - start
    O:SetList("next", { { "Himno divino", UI.Clock(math.max(0, 30 - el)), icon = select(3, GetSpellInfo(64843)) },
                        { "Separaos", UI.Clock(math.max(0, 36 - el)), icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" } })
    O:SetList("lead", { { "|cff40dcc8Combate de ejemplo|r", UI.Clock(el) }, { "Siguiente: Himno divino (Ana)", UI.Clock(math.max(0, 30 - el)) },
                        { "Jefe al 55% · muere en", "1:20" } })
  end
  for s = 0, 40 do at(s, upcoming) end
  at(30, function() O:Push("msg", { text = "Último mensaje de la demo", duration = 4, color = C.good }) end)
  at(41, function() O:Clear("next"); O:Clear("lead") end)
end
P:Slash({ "demo" }, "combate de ejemplo en las pantallas de mensajes", function() O:Demo() end)
P:Slash({ "pantallas" }, "desbloquea o bloquea las pantallas de mensajes para moverlas", function() O:SetLocked(not mdb().locked) end)

function M.enable() O:ApplyAll() end
function M.disable() for _, f in pairs(O.frames) do f:Hide() end end
P:OnLogin(function() if P:Active("pantallas") then O:ApplyAll() end end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local sel = 1
function M.build(page)
  local top = UI.Card(page, "Pantallas", "Interface\\Icons\\INV_Misc_Note_02")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(96)
  local row = UI.ButtonRow(top, {
    { "Mover las pantallas", "primary", function() O:SetLocked(not mdb().locked); M.show(page) end, { "Mover", "Desbloquea las pantallas para arrastrarlas; otro clic las fija." } },
    { "Demo", "ghost", function() O:Demo() end, { "Demo", "Un combate de ejemplo de unos 40 segundos con todos los tipos de mensaje. También /prt demo." } },
    { "Nueva pantalla", "ghost", function()
      UI.Prompt("Nombre de la pantalla", "Mi pantalla", function(n)
        if not n or n == "" then return end
        local key = "p" .. time()
        table.insert(mdb().list, def(key, n, "icons", { "CENTER", "CENTER", 0, 0 }, 13, {}, { width = 260, align = "LEFT" }))
        sel = #mdb().list; O:ApplyAll(); M.show(page)
      end)
    end },
    { "Limpiar mensajes", "ghost", function() O:Clear() end },
  }, 28)
  row[1]:SetPoint("TOPLEFT", 16, -46)
  page.moveBtn = row[1]
  local tx = UI.Text(top, 10, C.dim); tx:SetPoint("TOPLEFT", row[1], "BOTTOMLEFT", 0, -8); tx:SetPoint("RIGHT", -16, 0)
  tx:SetText("En el texto: {rt1}-{rt8} o {calavera}, {cruz}... ponen la marca; {spell:31821} el icono del hechizo; %.0f los segundos que quedan.")

  local left = UI.Card(page, "Lista")
  left:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12); left:SetPoint("BOTTOMLEFT"); left:SetWidth(250)
  page.list = UI.List(left, 34, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("LEFT", 10, 4); r.t:SetPoint("RIGHT", -40, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("LEFT", 10, -9)
    r.sw = UI.Switch(r, true, function(on) r.data.enabled = on; O:ApplyAll() end); r.sw:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnClick", function(self) sel = self.index; M.show(page) end)
  end, function(r, c, i)
    r.t:SetText(c.name); r.s:SetText((KINDS[c.kind == "text" and 1 or c.kind == "icons" and 2 or 3][2]) .. " · " .. c.size .. " pt")
    r.sw:SetChecked(c.enabled); r:SetSelected(i == sel)
  end)
  page.list:SetPoint("TOPLEFT", 12, -44); page.list:SetPoint("BOTTOMRIGHT", -16, 12)

  local right = UI.Card(page, "Ajustes de la pantalla")
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0); right:SetPoint("BOTTOMRIGHT")
  page.right = right
  local function cur() return mdb().list[sel] end
  local function upd() O:ApplyAll(); page.list:SetData(mdb().list) end
  local y = -48
  local function line(label, w)
    local l = UI.Label(right, label); l:SetPoint("TOPLEFT", 16, y)
    y = y - 16
    return l
  end
  page.name = UI.Field(right, "Nombre", 220); page.name:SetPoint("TOPLEFT", 16, y - 14)
  page.name.onCommit = function(e) if cur() and e:GetText() ~= "" then cur().name = e:GetText(); upd() end end
  page.kind = UI.Choice(right, 160, KINDS, function() return cur() and cur().kind end, function(v) cur().kind = v; upd() end)
  page.kind:SetPoint("TOPLEFT", 260, y - 14)
  y = y - 56
  local lg = UI.Label(right, "Crece"); lg:SetPoint("TOPLEFT", 16, y)
  page.grow = UI.Choice(right, 160, GROWS, function() return cur() and cur().grow end, function(v) cur().grow = v; upd() end); page.grow:SetPoint("TOPLEFT", 16, y - 16)
  local la = UI.Label(right, "Alineado"); la:SetPoint("TOPLEFT", 196, y)
  page.align = UI.Choice(right, 150, ALIGNS, function() return cur() and cur().align end, function(v) cur().align = v; upd() end); page.align:SetPoint("TOPLEFT", 196, y - 16)
  local lf = UI.Label(right, "Empieza"); lf:SetPoint("TOPLEFT", 366, y)
  page.from = UI.Choice(right, 150, { { "anchor", "En su ancla" }, { "center", "Centrada en el ancla" } }, function() return cur() and cur().from end, function(v) cur().from = v; upd() end)
  page.from:SetPoint("TOPLEFT", 366, y - 16)
  y = y - 58
  local lfo = UI.Label(right, "Fuente"); lfo:SetPoint("TOPLEFT", 16, y)
  page.font = UI.Choice(right, 160, function() return UI.FontList(true) end, function() return cur() and cur().font end, function(v) cur().font = v; upd() end); page.font:SetPoint("TOPLEFT", 16, y - 16)
  local lo = UI.Label(right, "Contorno"); lo:SetPoint("TOPLEFT", 196, y)
  page.outline = UI.Choice(right, 150, OUTLINES, function() return cur() and cur().outline end, function(v) cur().outline = v; upd() end); page.outline:SetPoint("TOPLEFT", 196, y - 16)
  y = y - 58
  local sliders = {
    { "size", "Tamaño de letra", 8, 40, 1 }, { "width", "Ancho", 120, 700, 10 }, { "max", "Mensajes a la vez", 1, 12, 1 },
    { "barH", "Alto de las barras", 12, 40, 1 }, { "iconSize", "Tamaño de los iconos", 12, 48, 1 },
  }
  page.sliders = {}
  for k, s in ipairs(sliders) do
    local col, rowN = (k - 1) % 2, math.floor((k - 1) / 2)
    local l = UI.Label(right, s[2]); l:SetPoint("TOPLEFT", 16 + col * 280, y - rowN * 44)
    local sl = UI.Slider(right, 200, s[3], s[4], s[5], 10, function(v) if cur() then cur()[s[1]] = v; upd() end end)
    sl:SetPoint("TOPLEFT", 16 + col * 280, y - rowN * 44 - 18)
    page.sliders[s[1]] = sl
  end
  y = y - 3 * 44 - 10
  page.shadow = UI.Toggle(right, "Sombra en el texto", nil, function() return cur() and cur().shadow end, function(v) cur().shadow = v; upd() end)
  page.shadow:SetPoint("TOPLEFT", 16, y); page.shadow:SetWidth(240)
  page.bg = UI.Toggle(right, "Fondo oscuro", nil, function() return cur() and cur().bg end, function(v) cur().bg = v; upd() end)
  page.bg:SetPoint("TOPLEFT", 296, y); page.bg:SetWidth(240)
  y = y - 34
  local la2 = UI.Label(right, "Qué recibe"); la2:SetPoint("TOPLEFT", 16, y)
  page.acc = {}
  local ACC = { { "msg", "Mensajes" }, { "heal", "CD de sanación" }, { "util", "CD de utilidad" }, { "next", "Lo próximo" }, { "lead", "Vista del líder" }, { "ttk", "Tiempo hasta matar" } }
  for k, a in ipairs(ACC) do
    local t = UI.Toggle(right, a[2], nil, function() return cur() and cur().accepts and cur().accepts[a[1]] end, function(v) cur().accepts = cur().accepts or {}; cur().accepts[a[1]] = v or nil end)
    t:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 190, y - 18 - math.floor((k - 1) / 3) * 28); t:SetWidth(170)
    page.acc[#page.acc + 1] = t
  end
  page.del = UI.Button(right, "Borrar esta pantalla", 150, 24, "danger", function()
    local c = cur()
    if not c or #mdb().list <= 1 then return end
    UI.Confirm("¿Borrar la pantalla " .. c.name .. "?", function()
      local f = O.frames[c.key]; if f then f:Hide() end
      table.remove(mdb().list, sel); sel = 1; O:ApplyAll(); M.show(page)
    end)
  end)
  page.del:SetPoint("BOTTOMRIGHT", -16, 14)
end

function M.show(page)
  if sel > #mdb().list then sel = 1 end
  page.list:SetData(mdb().list)
  page.moveBtn.text:SetText(mdb().locked and "Mover las pantallas" or "Fijar las pantallas"); UI.Fit(page.moveBtn, 26, 64)
  local c = mdb().list[sel]
  if not c then return end
  page.name:SetText(c.name)
  for _, ch in ipairs({ page.kind, page.grow, page.align, page.from, page.font, page.outline }) do ch:Refresh() end
  for k, sl in pairs(page.sliders) do sl.quiet = true; sl:SetValue(c[k] or 10); sl.quiet = nil end
  page.shadow:Refresh(); page.bg:Refresh()
  for _, t in ipairs(page.acc) do t:Refresh() end
end
function M.status() return #mdb().list .. " pantallas" .. (mdb().locked and "" or " · sin fijar") end

-- (3.0.0) Las pantallas que tenían la fuente de serie pasan a «La del Panel» (una vez).
P:OnLoad(function()
  local d = P.db.pantallas
  if not d or d.letra3 then return end
  d.letra3 = true
  for _, c in ipairs(d.list or {}) do if c.font == "Fonts\\FRIZQT__.TTF" then c.font = "" end end
end)
