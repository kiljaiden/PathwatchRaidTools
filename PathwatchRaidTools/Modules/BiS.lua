--[[ Pathwatch Raid Tools - Modules/BiS.lua
     Lista BiS. Ideas de BiSList, con código propio y mejoradas:
       · tu mejor equipo por casilla con nota, en varios perfiles (por especialización);
       · comparar con lo que llevas (diferencia de estadísticas) y cuántas piezas BiS tienes;
       · aviso cuando cae o se anuncia una pieza de tu lista;
       · compartir un perfil con otro jugador;
       · mejoras: la banda comparte sus listas y el Maestro despojador ve quién tiene cada objeto como BiS;
         el texto de ayuda de los objetos lo dice; rellenar desde tu equipo; importar y exportar como texto. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

local B = P:Module({
  key = "bis", name = "Lista BiS", group = "botin", order = 40,
  owner = { "ArsenalBiS" },
  icon = "Interface\\Icons\\INV_Chest_Plate_26",
  desc = "Tu mejor equipo por casilla y perfil, comparado con el tuyo; la banda ve quién quiere cada objeto.",
  defaults = { profiles = {}, active = "Principal", alert = true, share = true, tooltip = true, others = {} },
})
P.BiS = B
local function db() return P.db.bis end

B.SLOTS = {
  { 1, "Cabeza" }, { 2, "Cuello" }, { 3, "Hombros" }, { 15, "Espalda" }, { 5, "Pecho" }, { 9, "Muñecas" },
  { 10, "Manos" }, { 6, "Cintura" }, { 7, "Piernas" }, { 8, "Pies" }, { 11, "Anillo 1" }, { 12, "Anillo 2" },
  { 13, "Abalorio 1" }, { 14, "Abalorio 2" }, { 16, "Mano derecha" }, { 17, "Mano izquierda" }, { 18, "Distancia / reliquia" },
}

P:OnLoad(function()
  local d = db()
  if not next(d.profiles) then d.profiles.Principal = { slots = {} } end
  if not d.profiles[d.active] then d.active = next(d.profiles) end
end)

function B:Profile(name) return db().profiles[name or db().active] end
local function itemId(x)
  if not x then return end
  if type(x) == "number" then return x end
  return tonumber(x) or tonumber(x:match("item:(%d+)")) or (GetItemInfo(x) and tonumber((select(2, GetItemInfo(x))):match("item:(%d+)")))
end
B.ItemID = itemId

function B:Set(slot, x, note)
  local p = self:Profile()
  local id = itemId(x)
  if x and x ~= "" and not id then P:Print("no conozco ese objeto (Mayús+clic en él o escribe su ID).") return end
  p.slots[slot] = id and { id = id, note = note or (p.slots[slot] and p.slots[slot].note) or "" } or nil
  self:Share()
  P.Hub:Refresh("bis")
end

local function Equipped(slot) local l = GetInventoryItemLink("player", slot); return l and tonumber(l:match("item:(%d+)")) end

function B:Progress(p)
  p = p or self:Profile()
  local have, total = 0, 0
  for _, s in ipairs(self.SLOTS) do
    local e = p.slots[s[1]]
    if e then
      total = total + 1
      local eq = Equipped(s[1])
      -- anillos y abalorios cuentan en cualquiera de las dos casillas
      local pair = (s[1] == 11 and 12) or (s[1] == 12 and 11) or (s[1] == 13 and 14) or (s[1] == 14 and 13)
      if eq == e.id or (pair and Equipped(pair) == e.id) then have = have + 1 end
    end
  end
  return have, total
end

function B:FromGear()
  local p = self:Profile()
  for _, s in ipairs(self.SLOTS) do
    local id = Equipped(s[1])
    if id then p.slots[s[1]] = { id = id, note = (p.slots[s[1]] and p.slots[s[1]].note) or "" } end
  end
  self:Share()
end

--- ¿Este objeto está en alguna de mis listas? Devuelve el nombre del perfil.
function B:Mine(id)
  for name, p in pairs(db().profiles) do
    for _, e in pairs(p.slots) do if e.id == id then return name end end
  end
end

--- Quién de la banda lo tiene como BiS (listas compartidas).
function B:WhoWants(id)
  local t = {}
  local mine = self:Mine(id)
  if mine and mine == db().active then t[#t + 1] = P.player end
  for name, o in pairs(db().others) do
    if o.items and o.items[id] and P:UnitByName(name) then t[#t + 1] = name end
  end
  table.sort(t)
  return t
end

-------------------------------------------------------------------------------
-- Compartir: la banda (perfil activo) y un perfil entero a un jugador
-------------------------------------------------------------------------------
local function Encode(p)
  local t = {}
  for slot, e in pairs(p.slots) do t[#t + 1] = slot .. ":" .. e.id end
  return table.concat(t, ",")
end
local lastShare = 0
function B:Share(force)
  if not db().share or not P:InGroup() then return end
  if not force and GetTime() - lastShare < 10 then
    if not self.shareLater then self.shareLater = P:After(10, function() B.shareLater = nil; B:Share(true) end) end
    return
  end
  lastShare = GetTime()
  P:Send("BL", P.Pack(db().active, Encode(self:Profile())))
end
P.comm.BL = function(data, sender)
  if sender == P.player then return end
  local prof, list = P.Unpack(data)
  local items = {}
  for _, id in (list or ""):gmatch("(%d+):(%d+)") do items[tonumber(id)] = true end
  db().others[sender] = { profile = prof, items = items, t = time() }
end
P.comm.BQ = function(_, sender) if sender ~= P.player then lastShare = 0; B:Share(true) end end
P:On("RAID_ROSTER_UPDATE", function() if P:Active("bis") then B:Share() end end)
P:On("PARTY_MEMBERS_CHANGED", function() if P:Active("bis") then B:Share() end end)
P:OnLogin(function() P:After(10, function() if P:Active("bis") and P:InGroup() then P:Send("BQ", "") end end) end)

function B:SendProfile(to)
  local name = db().active
  P:Send("BP", P.Pack(name, Encode(self:Profile())), "WHISPER", to)
  P:Print(("perfil «%s» mandado a %s."):format(name, to))
end
P.comm.BP = function(data, sender)
  if not P:Active("bis") then return end
  local prof, list = P.Unpack(data)
  UI.Confirm(("%s te manda su lista BiS «%s». ¿Guardarla como perfil nuevo?"):format(sender, prof or "?"), function()
    local name = (prof or "Perfil") .. " (" .. sender .. ")"
    local p = { slots = {} }
    for slot, id in (list or ""):gmatch("(%d+):(%d+)") do p.slots[tonumber(slot)] = { id = tonumber(id), note = "" } end
    db().profiles[name] = p
    P:Print("perfil guardado: " .. name)
    P.Hub:Refresh("bis")
  end)
end

-------------------------------------------------------------------------------
-- Avisos: cuando cae o se anuncia una pieza de tu lista
-------------------------------------------------------------------------------
local warned = {}
local function Warn(id, where)
  if not P:Active("bis") or not db().alert then return end
  if warned[id] and GetTime() - warned[id] < 60 then return end
  local prof = B:Mine(id)
  if not prof then return end
  warned[id] = GetTime()
  local _, link = GetItemInfo(id)
  P:Alert("¡Tu BiS! " .. (link or ("objeto " .. id)), C.good, "Sound\\Interface\\LevelUp.wav")
  P:Print(("|cff5cdb75tu BiS (%s)|r %s %s"):format(prof, link or id, where or ""))
end
P:On("LOOT_OPENED", function()
  for slot = 1, GetNumLootItems() do
    local l = GetLootSlotLink(slot)
    local id = l and tonumber(l:match("item:(%d+)"))
    if id then Warn(id, "en la ventana de botín") end
  end
end)
local function scan(msg)
  for id in (msg or ""):gmatch("|Hitem:(%d+)") do Warn(tonumber(id), "anunciado en el chat") end
end
for _, e in ipairs({ "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" }) do P:On(e, scan) end

-- texto de ayuda de los objetos
P:OnLogin(function()
  GameTooltip:HookScript("OnTooltipSetItem", function(tt)
    if not P:Active("bis") or not db().tooltip then return end
    local _, link = tt:GetItem()
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then return end
    local prof = B:Mine(id)
    if prof then tt:AddLine("BiS de tu perfil «" .. prof .. "»", C.good[1], C.good[2], C.good[3]) end
    local who = B:WhoWants(id)
    local others = {}
    for _, n in ipairs(who) do if n ~= P.player then others[#others + 1] = n end end
    if #others > 0 then tt:AddLine("BiS en la banda: " .. table.concat(others, ", "), C.violet[1], C.violet[2], C.violet[3], true) end
  end)
end)

--- Diferencia de estadísticas entre dos objetos (idea de BiSList).
function B:CompareTip(tt, bisId, eqId)
  if not GetItemStats then return end
  local _, bl = GetItemInfo(bisId)
  local el = eqId and select(2, GetItemInfo(eqId))
  if not bl then return end
  local bs, es = GetItemStats(bl) or {}, el and GetItemStats(el) or {}
  local keys = {}
  for k in pairs(bs) do keys[k] = true end
  for k in pairs(es) do keys[k] = true end
  local lines = {}
  for k in pairs(keys) do
    local diff = (bs[k] or 0) - (es[k] or 0)
    if diff ~= 0 and _G[k] then lines[#lines + 1] = { _G[k], diff } end
  end
  table.sort(lines, function(a, b) return a[1] < b[1] end)
  if #lines == 0 then return end
  tt:AddLine(" ")
  tt:AddLine(el and "Frente a lo que llevas:" or "Estadísticas:", C.accent[1], C.accent[2], C.accent[3])
  for _, l in ipairs(lines) do
    local up = l[2] > 0
    tt:AddDoubleLine(l[1], (up and "+" or "") .. l[2], 1, 1, 1, up and 0.36 or 1, up and 0.86 or 0.4, up and 0.46 or 0.4)
  end
end

-------------------------------------------------------------------------------
-- Importar y exportar como texto: «casilla=id;nota» por línea
-------------------------------------------------------------------------------
function B:Export(p)
  local t = {}
  for _, s in ipairs(self.SLOTS) do
    local e = p.slots[s[1]]
    if e then t[#t + 1] = s[1] .. "=" .. e.id .. (e.note ~= "" and (";" .. e.note) or "") end
  end
  return table.concat(t, "\n")
end
function B:Import(p, text)
  local n = 0
  for slot, id, note in (text or ""):gmatch("(%d+)%s*=%s*(%d+);?([^\n]*)") do
    p.slots[tonumber(slot)] = { id = tonumber(id), note = note or "" }; n = n + 1
  end
  return n
end

P:Slash({ "bis" }, "abre tu lista BiS", function() P.Hub:Open("bis") end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
function B.build(page)
  local left = UI.Card(page, "Perfiles", "Interface\\Icons\\INV_Misc_Book_11")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(240)
  local pb = UI.ButtonRow(left, {
    { "Nuevo", "primary", function() UI.Prompt("Nombre del perfil (por ejemplo «Sagrado»):", "", function(t)
      if t ~= "" and not db().profiles[t] then db().profiles[t] = { slots = {} }; db().active = t; B:Share(); B.show(page) end end) end },
    { "Copiar", "ghost", function() UI.Prompt("Nombre de la copia:", db().active .. " 2", function(t)
      if t ~= "" and not db().profiles[t] then local src = B:Profile(); local p = { slots = {} }
        for k, v in pairs(src.slots) do p.slots[k] = { id = v.id, note = v.note } end
        db().profiles[t] = p; db().active = t; B.show(page) end end) end },
  }, 24)
  pb[1]:SetPoint("TOPLEFT", 14, -42)
  page.profs = UI.List(left, 32, function(r)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 10, 0); r.n:SetPoint("RIGHT", -50, 0)
    r.c = UI.Text(r, 10, C.dim); r.c:SetPoint("RIGHT", -8, 0)
    r:SetScript("OnClick", function(self, btn)
      local name = self.data
      if btn == "RightButton" then
        UI.Menu():Open(nil, {
          { text = name, title = true },
          { text = "Renombrar", func = function() UI.Prompt("Nuevo nombre:", name, function(t)
            if t ~= "" and not db().profiles[t] then db().profiles[t] = db().profiles[name]; db().profiles[name] = nil
              if db().active == name then db().active = t end; B.show(page) end end) end },
          { text = "Borrar", color = C.bad, func = function()
            local n = 0; for _ in pairs(db().profiles) do n = n + 1 end
            if n <= 1 then P:Print("tiene que quedar al menos un perfil.") return end
            UI.Confirm("¿Borrar el perfil «" .. name .. "»?", function() db().profiles[name] = nil; if db().active == name then db().active = next(db().profiles) end; B.show(page) end)
          end },
        })
      else db().active = name; B:Share(); B.show(page) end
    end)
  end, function(r, name)
    local h, t = B:Progress(db().profiles[name])
    r.n:SetText(name); r.c:SetText(h .. "/" .. t)
    r:SetSelected(name == db().active)
  end)
  page.profs:SetPoint("TOPLEFT", 14, -76); page.profs:SetPoint("BOTTOMRIGHT", -18, 150)
  local opts = CreateFrame("Frame", nil, left); opts:SetPoint("BOTTOMLEFT", 14, 14); opts:SetPoint("RIGHT", -14, 0); opts:SetHeight(126)
  local y = 0
  for _, o in ipairs({ { "Avisar cuando caiga", "alert" }, { "Compartir con la banda", "share" }, { "En el texto de los objetos", "tooltip" } }) do
    local t = UI.Toggle(opts, o[1], nil, function() return db()[o[2]] end, function(v) db()[o[2]] = v; if o[2] == "share" and v then B:Share(true) end end)
    t:SetPoint("TOPLEFT", 0, -y); t:SetPoint("RIGHT"); y = y + 30
  end
  local sh = UI.Button(opts, "Mandar perfil a...", 212, 24, "ghost", function()
    local def = UnitIsPlayer("target") and UnitName("target") or ""
    UI.Prompt("¿A quién le mandas este perfil? (tiene que llevar Pathwatch)", def, function(t) if t ~= "" then B:SendProfile(t) end end)
  end)
  sh:SetPoint("TOPLEFT", 0, -y - 4)

  -- casillas
  local mid = UI.Card(page)
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 0); mid:SetPoint("BOTTOMRIGHT")
  page.title = UI.Text(mid, 15, C.text); page.title:SetPoint("TOPLEFT", 16, -14)
  page.bar = CreateFrame("StatusBar", nil, mid); page.bar:SetSize(220, 10); page.bar:SetPoint("TOPRIGHT", -16, -18)
  page.bar:SetStatusBarTexture(P.MEDIA .. "Bar"); page.bar:SetStatusBarColor(C.accent[1], C.accent[2], C.accent[3]); page.bar:SetMinMaxValues(0, 1)
  page.bar.bg = UI.Tex(page.bar, "BACKGROUND", C.input, 1); page.bar.bg:SetAllPoints()
  page.barText = UI.Text(mid, 10, C.dim); page.barText:SetPoint("RIGHT", page.bar, "LEFT", -8, 0)
  local mb = UI.ButtonRow(mid, {
    { "Desde mi equipo", "ghost", function() UI.Confirm("¿Rellenar este perfil con lo que llevas puesto?", function() B:FromGear(); B.show(page) end) end },
    { "Exportar", "ghost", function() UI.CopyBox("Lista BiS «" .. db().active .. "»", B:Export(B:Profile())) end },
    { "Importar", "ghost", function() UI.CopyBox("Pega la lista (casilla=id;nota por línea)", "", function(t) local n = B:Import(B:Profile(), t); P:Print(n .. " casillas importadas."); B:Share(); B.show(page) end, "Importar") end },
    { "Quién quiere qué", "ghost", function() page.who = not page.who; B.show(page) end, { "Listas de la banda", "Lo que comparten los demás con Pathwatch." } },
  }, 24)
  mb[1]:SetPoint("TOPLEFT", 16, -42)
  page.add = UI.Edit(mid, 10, 24, "") -- casilla invisible para recoger Mayús+clic
  page.add:Hide()
  page.slots = {}
  local function SlotRow(i, s)
    local r = UI.Row(mid, 38)
    r.slot = s[1]
    r.eq = r:CreateTexture(nil, "ARTWORK"); r.eq:SetSize(28, 28); r.eq:SetPoint("LEFT", 6, 0); r.eq:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", r.eq, "RIGHT", 6, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.ok = r:CreateTexture(nil, "OVERLAY"); r.ok:SetSize(14, 14); r.ok:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 4, -4); r.ok:SetTexture("Interface\\RAIDFRAME\\ReadyCheck-Ready")
    r.s = UI.Text(r, 9, C.faint); r.s:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 0)
    r.n = UI.Text(r, 11, C.text); r.n:SetPoint("TOPLEFT", r.s, "BOTTOMLEFT", 0, -2); r.n:SetPoint("RIGHT", -8, 0)
    r.note = UI.Text(r, 9, C.dim); r.note:SetPoint("TOPRIGHT", -8, -4)
    r:SetScript("OnClick", function(self, btn)
      local p = B:Profile()
      local e = p.slots[self.slot]
      if IsShiftKeyDown() and e then local _, l = GetItemInfo(e.id); if l then ChatEdit_InsertLink(l) end return end
      if btn == "RightButton" then
        UI.Menu():Open(nil, {
          { text = s[2], title = true },
          { text = "Poner lo que llevo", func = function() local id = Equipped(self.slot); if id then B:Set(self.slot, id) end end },
          { text = "Nota", func = function() UI.Prompt("Nota (dónde cae, prioridad...):", e and e.note or "", function(t) if e then e.note = t; B.show(page) end end) end },
          { text = "Vaciar", func = function() B:Set(self.slot, nil) end },
        })
      else
        page.editing = self.slot
        UI.Prompt(s[2] .. ": ID del objeto, su nombre o Mayús+clic en él", e and tostring(e.id) or "", function(t) page.editing = nil; if t ~= "" then B:Set(self.slot, t) end end)
      end
    end)
    r.onEnter = function(self)
      local e = B:Profile().slots[self.slot]
      if not e then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. e.id)
      B:CompareTip(GameTooltip, e.id, Equipped(self.slot))
      if e.note ~= "" then GameTooltip:AddLine("Nota: " .. e.note, 1, 0.82, 0.3, true) end
      GameTooltip:AddLine("Clic: cambiar · clic derecho: más · Mayús+clic: enlazar", 0.55, 0.6, 0.66)
      GameTooltip:Show()
    end
    page.slots[i] = r
  end
  for i, s in ipairs(B.SLOTS) do SlotRow(i, s) end
  -- Mayús+clic en un objeto mientras se edita una casilla
  hooksecurefunc("ChatEdit_InsertLink", function(link)
    local dlg = _G.PathwatchRTDialog
    if page.editing and link and dlg and dlg:IsShown() and not (ChatFrameEditBox and ChatFrameEditBox:IsShown()) then
      local id = link:match("item:(%d+)")
      if id then dlg.edit:SetText(id) end
    end
  end)
  page.whoList = UI.List(mid, 30, function(r)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 10, 0); r.n:SetWidth(160)
    r.c = UI.Text(r, 10, C.dim); r.c:SetPoint("LEFT", r.n, "RIGHT", 8, 0); r.c:SetPoint("RIGHT", -8, 0)
  end, function(r, d) r.n:SetText(P:ColorName(d.name)); r.c:SetText(("perfil «%s» · %d objetos · %s"):format(d.profile or "?", d.n, UI.Ago(d.t))) end)
  page.whoList:SetPoint("TOPLEFT", 16, -76); page.whoList:SetPoint("BOTTOMRIGHT", -20, 14)
  page.whoList:SetEmpty("Nadie de tu grupo ha compartido su lista todavía.\nLos que llevan Pathwatch la mandan solos.")

  function page:Layout()
    local w = mid:GetWidth() - 32
    local cw = (w - 12) / 2
    local half = math.ceil(#B.SLOTS / 2)
    for i, r in ipairs(self.slots) do
      local col = i <= half and 0 or 1
      local row = col == 0 and (i - 1) or (i - 1 - half)
      r:ClearAllPoints(); r:SetWidth(cw); r:SetPoint("TOPLEFT", mid, "TOPLEFT", 16 + col * (cw + 12), -76 - row * 41)
    end
  end
  page.OnResize = function(p) p:Layout() end
end

function B.show(page)
  local d = db()
  local names = {}
  for n in pairs(d.profiles) do names[#names + 1] = n end
  table.sort(names)
  page.profs:SetData(names)
  local p = B:Profile()
  local have, total = B:Progress(p)
  page.title:SetText("BiS · " .. d.active)
  page.bar:SetValue(total > 0 and have / total or 0)
  page.barText:SetText(("%d de %d piezas"):format(have, total))
  page:Layout()
  for _, r in ipairs(page.slots) do
    UI.Shown(r, not page.who)
    local s
    for _, x in ipairs(B.SLOTS) do if x[1] == r.slot then s = x end end
    local e = p.slots[r.slot]
    local eq = Equipped(r.slot)
    r.eq:SetTexture(GetInventoryItemTexture("player", r.slot) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"); r.eq:SetAlpha(0.6)
    r.s:SetText(s[2]:upper())
    if e then
      local name, link, _, _, _, _, _, _, _, tex = GetItemInfo(e.id)
      r.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark"); r.icon:SetDesaturated(false)
      r.n:SetText(link or name or ("objeto " .. e.id .. " |cff8c99a8(míralo una vez para cargarlo)|r"))
      local pair = (r.slot == 11 and 12) or (r.slot == 12 and 11) or (r.slot == 13 and 14) or (r.slot == 14 and 13)
      UI.Shown(r.ok, eq == e.id or (pair and Equipped(pair) == e.id))
      r.note:SetText(e.note or "")
    else
      r.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot"); r.icon:SetDesaturated(true)
      r.n:SetText("|cff5c6470Sin elegir: clic para poner uno|r"); r.ok:Hide(); r.note:SetText("")
    end
  end
  UI.Shown(page.whoList, page.who)
  if page.who then
    local rows = {}
    for name, o in pairs(d.others) do
      if P:UnitByName(name) then
        local n = 0; for _ in pairs(o.items or {}) do n = n + 1 end
        rows[#rows + 1] = { name = name, profile = o.profile, n = n, t = o.t }
      end
    end
    table.sort(rows, function(a, b) return a.name < b.name end)
    page.whoList:SetData(rows)
  end
end
function B.status() local h, t = B:Progress(); return ("%s: %d/%d BiS"):format(db().active, h, t) end
