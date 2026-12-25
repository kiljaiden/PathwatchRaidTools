--[[ Pathwatch Raid Tools - Modules/Tacticas.lua
     Tácticas y avisos. Une los avisos guardados de KaderRaidTools con las ideas de Tacticator, en código propio:
       · tácticas de varias líneas con nombre y canal propio;
       · papeles {T1}-{T9}, {H1}-{H9}, {D1}-{D9} que se rellenan con nombres al mandar (del objetivo o de la banda);
       · botones rápidos 1-8 con atajo de teclado;
       · los que llevan Pathwatch reciben la táctica en su historial (ventana emergente opcional) y pueden guardarla;
       · mejoras: táctica ligada a un jefe que se ofrece sola al ponerlo de objetivo, líneas largas partidas sin
         perder texto, importar las tácticas de Tacticator si está instalado. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

local T = P:Module({
  key = "tacticas", name = "Tácticas y avisos", group = "avisos", order = 10,
  icon = "Interface\\Icons\\INV_Misc_Book_06",
  desc = "Tácticas de varias líneas con papeles, botones rápidos con atajo, historial recibido y sugerencia por jefe.",
  defaults = { list = {}, sel = 1, history = {}, popup = true, bar = false, suggest = true, migrated = false },
})
P.Tacticas = T
local function tdb() return P.db.tacticas end

T.CHANNELS = { { "RAID_WARNING", "Aviso de banda" }, { "GROUP", "Banda o grupo" }, { "SAY", "Decir" }, { "YELL", "Gritar" }, { "GUILD", "Hermandad" }, { "OFFICER", "Oficiales" } }
T.ROLES = { { "T", "Tanques" }, { "H", "Sanadores" }, { "D", "Daño" } }

-- de la 1.0.0: los avisos guardados pasan a ser tácticas
P:OnLoad(function()
  local d = tdb()
  if d.migrated then return end
  d.migrated = true
  local old = P.db.avisos
  if old and old.list then
    for _, w in ipairs(old.list) do table.insert(d.list, { name = w.name, text = w.text, chan = old.chan or "RAID_WARNING", actors = {} }) end
  end
  if #d.list == 0 then
    table.insert(d.list, { name = "Agrupar", text = "Agrupad en el jefe, pull en breve", chan = "RAID_WARNING", actors = {} })
    table.insert(d.list, { name = "Bufos", text = "Poned bufos, frascos y comida, por favor", chan = "RAID_WARNING", actors = {} })
  end
end)

-------------------------------------------------------------------------------
-- Mandar
-------------------------------------------------------------------------------
function T:Fill(t)
  local a = t.actors or {}
  return ((t.text or ""):gsub("{([THDthd])(%d)}", function(r, n)
    local v = a[r:upper() .. n]
    return (v and v ~= "") and v or ("{" .. r:upper() .. n .. "}")
  end))
end

local function Split(line)
  local out = {}
  while #line > 250 do
    local cut = 250
    local sp = line:sub(1, 250):match(".*() ")
    if sp and sp > 120 then cut = sp end
    out[#out + 1] = line:sub(1, cut)
    line = line:sub(cut + 1)
  end
  out[#out + 1] = line
  return out
end

function T:Send(i, chan)
  local t = tdb().list[i]
  if not t then return end
  chan = chan or t.chan or "RAID_WARNING"
  local text = self:Fill(t)
  local n = 0
  for line in (text .. "\n"):gmatch("(.-)\r?\n") do
    if line:find("%S") then
      for _, part in ipairs(Split(line)) do
        local c = chan
        P:After(n * 0.25, function() P:Say(part, c) end)
        n = n + 1
      end
    end
  end
  if P:InGroup() then P:Send("TA", P.Pack(t.name or "", text)) end
  P:Log("Interface\\Icons\\INV_Misc_Book_06", "Táctica mandada: " .. (t.name or ""))
end

-- recibidas de otros con Pathwatch
P.comm.TA = function(data, sender)
  if sender == P.player or not P:Active("tacticas") then return end
  local name, text = P.Unpack(data)
  table.insert(tdb().history, 1, { from = sender, name = name, text = text, t = time() })
  while #tdb().history > 40 do table.remove(tdb().history) end
  if tdb().popup then T:Popup(tdb().history[1]) end
  P.Hub:Refresh("tacticas")
end

local pop
function T:Popup(e)
  if not pop then
    pop = CreateFrame("Frame", "PathwatchRT_Tactica", UIParent)
    pop:SetSize(340, 180); pop:SetPoint("RIGHT", -120, 60); pop:SetFrameStrata("DIALOG")
    pop:EnableMouse(true); pop:SetMovable(true); pop:RegisterForDrag("LeftButton")
    pop:SetScript("OnDragStart", pop.StartMoving); pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
    pop.bg = UI.Tex(pop, "BACKGROUND", C.card, 0.97); pop.bg:SetAllPoints(); pop.edge = UI.Border(pop, C.lineHi)
    pop.stripe = UI.Tex(pop, "BORDER", C.accent, 1); pop.stripe:SetPoint("TOPLEFT"); pop.stripe:SetPoint("TOPRIGHT"); pop.stripe:SetHeight(2)
    UI.Shadow(pop, 10)
    pop.title = UI.Text(pop, 12, C.text); pop.title:SetPoint("TOPLEFT", 12, -12); pop.title:SetPoint("RIGHT", -12, 0)
    pop.text = UI.Text(pop, 11, C.dim); pop.text:SetPoint("TOPLEFT", 12, -34); pop.text:SetPoint("BOTTOMRIGHT", -12, 44); pop.text:SetJustifyV("TOP")
    pop.save = UI.Button(pop, "Guardar copia", 120, 24, "primary"); pop.save:SetPoint("BOTTOMLEFT", 12, 12)
    pop.close = UI.Button(pop, "Cerrar", 90, 24, "ghost", function() pop:Hide() end); pop.close:SetPoint("BOTTOMRIGHT", -12, 12)
  end
  pop.title:SetText(("Táctica de %s: |cff40dcc8%s|r"):format(e.from, e.name or ""))
  pop.text:SetText(e.text or "")
  pop.save:SetScript("OnClick", function() T:SaveCopy(e); pop:Hide() end)
  pop:Show()
end

function T:SaveCopy(e)
  table.insert(tdb().list, { name = (e.name ~= "" and e.name or "Táctica") .. " (" .. (e.from or "?") .. ")", text = e.text, chan = "RAID_WARNING", actors = {} })
  P:Print("táctica guardada.")
  P.Hub:Refresh("tacticas")
end

-------------------------------------------------------------------------------
-- Botones rápidos 1-8 (atajos de teclado en el menú de teclas del juego)
-------------------------------------------------------------------------------
function T:Quick(n)
  for i, t in ipairs(tdb().list) do if t.quick == n then self:Send(i) return end end
  P:Print("no hay táctica en el botón rápido " .. n .. ".")
end
for i = 1, 8 do _G["BINDING_NAME_PATHWATCHRT_TACTIC" .. i] = "Táctica rápida " .. i end

local bar
function T:Bar()
  if bar then return bar end
  bar = UI.Floating("tacticasBarra", { title = "Tácticas", icon = "Interface\\Icons\\INV_Misc_Book_06", width = 190, maxRows = 20, point = { "LEFT", "LEFT", 30, -120 },
    onHide = function() tdb().bar = false end, empty = "Sin tácticas." })
  function bar:Refresh()
    local lines = {}
    for i, t in ipairs(tdb().list) do
      lines[#lines + 1] = { (t.quick and ("|cff40dcc8[" .. t.quick .. "]|r ") or "") .. (t.name or ""), "", tip = { t.name, T:Fill(t), "Clic: mandar." }, click = function() T:Send(i) end }
    end
    self:SetLines(lines)
  end
  return bar
end
function T.enable() if tdb().bar then T:Bar():Open() end end
function T.disable() if bar then bar:Hide() end end

-------------------------------------------------------------------------------
-- Sugerencia al poner un jefe de objetivo
-------------------------------------------------------------------------------
local toast, lastSuggest = nil, {}
P:On("PLAYER_TARGET_CHANGED", function()
  if not P:Active("tacticas") or not tdb().suggest or not P:IsPromoted() or not P:InGroup() then return end
  local name = UnitName("target")
  if not name or UnitIsFriend("player", "target") then return end
  for i, t in ipairs(tdb().list) do
    if t.boss and t.boss ~= "" and name:lower() == t.boss:lower() and (GetTime() - (lastSuggest[i] or 0)) > 300 then
      lastSuggest[i] = GetTime()
      if not toast then
        toast = CreateFrame("Frame", nil, UIParent)
        toast:SetSize(300, 64); toast:SetPoint("TOP", 0, -120); toast:SetFrameStrata("DIALOG")
        toast.bg = UI.Tex(toast, "BACKGROUND", C.card, 0.97); toast.bg:SetAllPoints(); toast.edge = UI.Border(toast, C.accentDim)
        toast.t = UI.Text(toast, 12, C.text); toast.t:SetPoint("TOPLEFT", 12, -10); toast.t:SetPoint("RIGHT", -12, 0)
        toast.go = UI.Button(toast, "Mandar", 90, 22, "primary"); toast.go:SetPoint("BOTTOMLEFT", 12, 8)
        toast.no = UI.Button(toast, "Ahora no", 90, 22, "ghost", function() toast:Hide() end); toast.no:SetPoint("LEFT", toast.go, "RIGHT", 6, 0)
      end
      toast.t:SetText(("Táctica para %s: |cff40dcc8%s|r"):format(name, t.name or ""))
      toast.go:SetScript("OnClick", function() T:Send(i); toast:Hide() end)
      toast:Show()
      P:After(12, function() if toast then toast:Hide() end end)
      return
    end
  end
end)

-- importar de Tacticator (si está instalado en este cliente)
function T:ImportTacticator()
  local sv = _G.TacticatorSavings
  if not sv or not sv.TACTIC_INSTANCE then P:Print("Tacticator no está cargado en este cliente.") return end
  local n = 0
  for name, e in pairs(sv.TACTIC_INSTANCE) do
    if type(e) == "table" and e.tactic then
      local actors = {}
      for k, v in pairs(e.actors or {}) do actors[k:upper()] = v end
      table.insert(tdb().list, { name = name, text = e.tactic, chan = "RAID_WARNING", actors = actors })
      n = n + 1
    end
  end
  P:Print(n .. " tácticas importadas de Tacticator.")
end

P:Slash({ "tactica", "aviso" }, "<número o nombre>  manda una táctica", function(r)
  local i = tonumber(r)
  if not i and r and r ~= "" then for k, t in ipairs(tdb().list) do if (t.name or ""):lower() == r:lower() then i = k end end end
  if i then T:Send(i) else P.Hub:Open("tacticas") end
end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local VIEWS = { { "editar", "Editar" }, { "papeles", "Papeles" }, { "recibidas", "Recibidas" } }

function T.build(page)
  page.view = "editar"
  local left = UI.Card(page, "Tácticas", "Interface\\Icons\\INV_Misc_Book_06")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(300)
  local nb = UI.ButtonRow(left, {
    { "Nueva", "primary", function() table.insert(tdb().list, { name = "Nueva táctica", text = "", chan = "RAID_WARNING", actors = {} }); tdb().sel = #tdb().list; T.show(page) end },
    { "Barra", "ghost", function() tdb().bar = not tdb().bar; if tdb().bar then T:Bar():Open() else T:Bar():Hide() end end, { "Barra de tácticas", "Ventanita: clic en una y se manda." } },
    { "Importar", "ghost", function() T:ImportTacticator(); T.show(page) end, { "Importar de Tacticator", "Si Tacticator está instalado en este cliente." } },
  }, 24)
  nb[1]:SetPoint("TOPLEFT", 14, -42)
  page.list = UI.List(left, 36, function(r)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("TOPLEFT", 10, -5); r.n:SetPoint("RIGHT", -70, 0)
    r.t = UI.Text(r, 10, C.dim); r.t:SetPoint("BOTTOMLEFT", 10, 5); r.t:SetPoint("RIGHT", -70, 0); r.t:SetHeight(12)
    r.go = UI.Button(r, "Mandar", 58, 22, "primary", function(b) T:Send(b:GetParent().index) end); r.go:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnClick", function(self) if IsControlKeyDown() then T:Send(self.index) else tdb().sel = self.index; T.show(page) end end)
  end, function(r, t, i)
    r.n:SetText((t.quick and ("|cff40dcc8[" .. t.quick .. "]|r ") or "") .. (t.name or "") .. ((t.boss and t.boss ~= "") and ("  |cff947aff" .. t.boss .. "|r") or ""))
    r.t:SetText(((t.text or ""):gsub("\n", " / ")))
    r:SetSelected(i == tdb().sel)
  end)
  page.list:SetPoint("TOPLEFT", 14, -76); page.list:SetPoint("BOTTOMRIGHT", -18, 14)

  local right = UI.Card(page)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 0); right:SetPoint("BOTTOMRIGHT")
  page.tabs = {}
  local prev
  for _, v in ipairs(VIEWS) do
    local b = UI.Button(right, v[2], 90, 26, "ghost", function() page.view = v[1]; T.show(page) end)
    UI.Fit(b, 28, 80)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 14, -14) end
    page.tabs[v[1]] = b; prev = b
  end
  local function cur() return tdb().list[tdb().sel] end

  -- editar
  local ve = CreateFrame("Frame", nil, right); ve:SetPoint("TOPLEFT", 14, -54); ve:SetPoint("BOTTOMRIGHT", -14, 14)
  page.vEditar = ve
  ve.name = UI.Field(ve, "Nombre", 220); ve.name:SetPoint("TOPLEFT", 0, -16)
  ve.name.onChange = function(e, user) if user and cur() then cur().name = e:GetText(); page.list:SetData(tdb().list) end end
  ve.boss = UI.Field(ve, "Jefe (se ofrece al ponerlo de objetivo)", 220, "opcional"); ve.boss:SetPoint("LEFT", ve.name, "RIGHT", 14, 0)
  ve.boss.onChange = function(e, user) if user and cur() then cur().boss = e:GetText(); page.list:SetData(tdb().list) end end
  local tl = UI.Label(ve, "Texto (una línea por mensaje; usa {T1}, {H2}, {D3} y marcas como {rt8})"); tl:SetPoint("TOPLEFT", 0, -54)
  ve.text = UI.MultiEdit(ve); ve.text:SetPoint("TOPLEFT", 0, -70); ve.text:SetPoint("BOTTOMRIGHT", 0, 120)
  ve.text.onCommit = function(t) if cur() then cur().text = t; page.list:SetData(tdb().list) end end
  local cl = UI.Label(ve, "Canal"); cl:SetPoint("BOTTOMLEFT", 0, 96)
  ve.chan = UI.Choice(ve, 180, T.CHANNELS, function() return cur() and cur().chan or "RAID_WARNING" end, function(v) if cur() then cur().chan = v end end)
  ve.chan:SetPoint("BOTTOMLEFT", 0, 68)
  local ql = UI.Label(ve, "Botón rápido"); ql:SetPoint("BOTTOMLEFT", 200, 96)
  local qc = { { 0, "Ninguno" } }
  for i = 1, 8 do qc[#qc + 1] = { i, "Botón " .. i } end
  ve.quick = UI.Choice(ve, 140, qc, function() return cur() and cur().quick or 0 end, function(v)
    if not cur() then return end
    for _, t in ipairs(tdb().list) do if t.quick == v then t.quick = nil end end
    cur().quick = v > 0 and v or nil; page.list:SetData(tdb().list)
  end)
  ve.quick:SetPoint("BOTTOMLEFT", 200, 68)
  local ab = UI.ButtonRow(ve, {
    { "Mandar", "primary", function() T:Send(tdb().sel) end },
    { "Vista previa", "ghost", function() if cur() then UI.CopyBox("Así saldrá", T:Fill(cur())) end end },
    { "Subir", "ghost", function() local s, l = tdb().sel, tdb().list; if s > 1 then l[s], l[s - 1] = l[s - 1], l[s]; tdb().sel = s - 1; T.show(page) end end },
    { "Bajar", "ghost", function() local s, l = tdb().sel, tdb().list; if s < #l then l[s], l[s + 1] = l[s + 1], l[s]; tdb().sel = s + 1; T.show(page) end end },
    { "Borrar", "danger", function() UI.Confirm("¿Borrar esta táctica?", function() table.remove(tdb().list, tdb().sel); tdb().sel = math.max(1, tdb().sel - 1); T.show(page) end) end },
  }, 26)
  ab[1]:SetPoint("BOTTOMLEFT", 0, 20)
  local opts = CreateFrame("Frame", nil, ve); opts:SetPoint("BOTTOMLEFT", 360, 60); opts:SetPoint("RIGHT"); opts:SetHeight(60)
  local t1 = UI.Toggle(opts, "Ventana al recibir una táctica", nil, function() return tdb().popup end, function(v) tdb().popup = v end)
  t1:SetPoint("TOPLEFT"); t1:SetPoint("RIGHT")
  local t2 = UI.Toggle(opts, "Ofrecer la táctica del jefe", nil, function() return tdb().suggest end, function(v) tdb().suggest = v end)
  t2:SetPoint("TOPLEFT", 0, -30); t2:SetPoint("RIGHT")

  -- papeles
  local vp = CreateFrame("Frame", nil, right); vp:SetPoint("TOPLEFT", 14, -54); vp:SetPoint("BOTTOMRIGHT", -14, 14)
  page.vPapeles = vp
  local help = UI.Text(vp, 10, C.dim); help:SetPoint("TOPLEFT"); help:SetPoint("RIGHT")
  help:SetText("Nombres de esta táctica. Al mandarla, {T1} se cambia por el tanque 1, {H1} por el sanador 1, {D1} por el daño 1... Clic en «>» para poner a tu objetivo o elegir de la banda.")
  vp.edits = {}
  for c, role in ipairs(T.ROLES) do
    local lab = UI.Label(vp, role[2]); lab:SetPoint("TOPLEFT", (c - 1) * 180, -40)
    for n = 1, 9 do
      local key = role[1] .. n
      local e = UI.Edit(vp, 120, 22, "{" .. key .. "}")
      e:SetPoint("TOPLEFT", (c - 1) * 180, -56 - (n - 1) * 28)
      e.onChange = function(x, user) if user and cur() then cur().actors = cur().actors or {}; cur().actors[key] = x:GetText() end end
      local pick = UI.Button(vp, ">", 24, 22, "ghost", function()
        if not cur() then return end
        local items = { { text = "{" .. key .. "}", title = true } }
        if UnitExists("target") and UnitIsPlayer("target") then items[#items + 1] = { text = "Mi objetivo: " .. UnitName("target"), func = function() cur().actors = cur().actors or {}; cur().actors[key] = UnitName("target"); T.show(page) end } end
        P:ForGroup(function(_, name, class) items[#items + 1] = { text = P:ColorName(name, class), func = function() cur().actors = cur().actors or {}; cur().actors[key] = name; T.show(page) end } end)
        items[#items + 1] = { text = "Vaciar", func = function() if cur().actors then cur().actors[key] = nil end; T.show(page) end }
        UI.Menu():Open(nil, items)
      end)
      pick:SetPoint("LEFT", e, "RIGHT", 4, 0)
      vp.edits[key] = e
    end
  end

  -- recibidas
  local vr = CreateFrame("Frame", nil, right); vr:SetPoint("TOPLEFT", 14, -54); vr:SetPoint("BOTTOMRIGHT", -14, 14)
  page.vRecibidas = vr
  vr.list = UI.List(vr, 54, function(r)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("TOPLEFT", 10, -6); r.n:SetPoint("RIGHT", -110, 0)
    r.t = UI.Text(r, 10, C.dim); r.t:SetPoint("TOPLEFT", r.n, "BOTTOMLEFT", 0, -4); r.t:SetPoint("RIGHT", -110, 0); r.t:SetHeight(26); r.t:SetJustifyV("TOP")
    r.save = UI.Button(r, "Guardar copia", 96, 22, "ghost", function(b) T:SaveCopy(b:GetParent().data) end); r.save:SetPoint("RIGHT", -8, 0)
  end, function(r, e)
    r.n:SetText(("%s  ·  |cff40dcc8%s|r  ·  |cff8c99a8%s|r"):format(e.from or "?", e.name or "", UI.Ago(e.t)))
    r.t:SetText(((e.text or ""):gsub("\n", " / ")))
  end)
  vr.list:SetPoint("TOPLEFT"); vr.list:SetPoint("BOTTOMRIGHT", -6, 0)
  vr.list:SetEmpty("Aquí llegan las tácticas que mandan otros con Pathwatch.")
end

function T.show(page)
  local d = tdb()
  if d.sel > #d.list then d.sel = math.max(1, #d.list) end
  for k, b in pairs(page.tabs) do b:SetActive(k == page.view) end
  UI.Shown(page.vEditar, page.view == "editar"); UI.Shown(page.vPapeles, page.view == "papeles"); UI.Shown(page.vRecibidas, page.view == "recibidas")
  page.list:SetData(d.list)
  local t = d.list[d.sel]
  local ve = page.vEditar
  ve.name:SetText(t and t.name or ""); ve.boss:SetText(t and t.boss or "")
  if not ve.text.edit:HasFocus() then ve.text.edit:SetText(t and t.text or "") end
  ve.chan:Refresh(); ve.quick:Refresh()
  for key, e in pairs(page.vPapeles.edits) do e:SetText(t and t.actors and t.actors[key] or "") end
  page.vRecibidas.list:SetData(d.history)
  if bar and bar:IsShown() then bar:Refresh() end
end
function T.status() return #tdb().list .. " tácticas" end
