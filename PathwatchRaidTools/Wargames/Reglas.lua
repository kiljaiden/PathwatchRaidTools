--[[ Wargames Raid Tools - Modules/Reglas.lua
     Reglas de banda (absorbe RuleSeparator y Banda > Reglas de Wargames Suite):
       * categorías de reglas (las de siempre + las que crees) con guardado automático;
       * lanzar por aviso de banda, banda, grupo, hermandad o decir, en mensajes de 240 caracteres, una línea cada 0,3 s;
       * ventana «He leído y acepto» para quien lleve WRT, Wargames Suite o RuleSeparator (mismo protocolo RS5) y recuento;
       * asignaciones de mejoras y roles; susurrar las reglas a quien entre en la banda;
       * la primera vez se traen las reglas de Wargames Suite y de RuleSeparator.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = WRT.UI
local C = UI.C

local R = {}
WRT.Reglas = R
local RS = "RS5"
local LIMIT = 240

local BASE = {
  { "guild", "Reglas de la comunidad", "INV_Misc_Note_02" }, { "icc", "Ciudadela (ICC)", "Achievement_Boss_LichKing" },
  { "hero", "ICC heroico", "Spell_Shadow_RaiseDead" }, { "arma", "Armas de LK", "INV_Sword_122" },
  { "sr", "Sagrario Rubí (SR)", "Achievement_Boss_Halion" }, { "toc", "Prueba del Cruzado", "Achievement_Reputation_ArgentCrusader" },
  { "raid", "Otras bandas", "INV_Misc_Bone_TaunkaHelmet_01" }, { "wg", "Noche de wargames", "INV_BannerPVP_02" },
}
local ASSIGN = {
  { "fragmentador", "Fragmentador" }, { "agonia", "Misiones de Agonía" }, { "reyes_salva", "Paladines: Reyes / Salvaguardia" },
  { "poderio_sabiduria", "Paladines: Poderío / Sabiduría" }, { "section1", "Bendiciones detalladas" },
  { "section2", "Nota para chamanes / tótems" }, { "otros", "Otros bufos / notas" },
}
local CHANNELS = { { "RAID_WARNING", "Aviso de banda" }, { "RAID", "Banda" }, { "PARTY", "Grupo" }, { "GUILD", "Hermandad" }, { "SAY", "Decir" } }

local function Trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function db() return WRT.db.reglas end
local function Cat(key) for i, c in ipairs(db().cats) do if c.key == key then return c, i end end end

local function Split(text)
  local out = {}
  for line in tostring(text or ""):gmatch("[^\r\n]+") do
    local cur = ""
    for word in line:gmatch("%S+") do
      while #word > LIMIT do
        if cur ~= "" then out[#out + 1] = cur; cur = "" end
        out[#out + 1] = word:sub(1, LIMIT); word = word:sub(LIMIT + 1)
      end
      if cur == "" then cur = word elseif #cur + 1 + #word <= LIMIT then cur = cur .. " " .. word else out[#out + 1] = cur; cur = word end
    end
    if cur ~= "" then out[#out + 1] = cur end
  end
  return out
end

-- cola: chat una línea cada 0,3 s, mensajes de addon casi seguidos
local queue, wait = {}, 0
local qf = CreateFrame("Frame"); qf:Hide()
qf:SetScript("OnUpdate", function(self, el)
  wait = wait - el
  if wait > 0 then return end
  local m = table.remove(queue, 1)
  if not m then self:Hide() return end
  if m.addon then SendAddonMessage(RS, m.text, m.channel, m.target); wait = 0.05
  elseif m.channel == "LOCAL" then DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[Vista previa]|r " .. m.text); wait = 0
  else SendChatMessage(m.text, m.channel, nil, m.target); wait = 0.3 end
end)
local function Queue(text, channel, addon, target) queue[#queue + 1] = { text = text, channel = channel, addon = addon, target = target }; qf:Show() end

local function InGroup() return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0 end
local function Real(ch)
  local raid, group = GetNumRaidMembers() > 0, InGroup()
  if ch == "RAID_WARNING" then
    if not raid then return group and "PARTY" or "LOCAL" end
    if not (IsRaidLeader() or IsRaidOfficer()) then return "RAID", "sin rango de líder o ayudante: se envía por /banda." end
    return "RAID_WARNING"
  end
  if ch == "RAID" then return raid and "RAID" or (group and "PARTY" or "LOCAL") end
  if ch == "PARTY" then return group and "PARTY" or "LOCAL" end
  if ch == "GUILD" then return IsInGuild() and "GUILD" or "LOCAL" end
  return ch
end

local n = 0
function R:Launch(text, title)
  text = Trim(text)
  if text == "" then return WRT:Print("no hay nada escrito en esa sección.") end
  local d = db()
  local ch, warn = Real(d.channel)
  if warn then WRT:Print(warn) end
  if ch == "LOCAL" then WRT:Print("no estás en grupo: así se vería (solo lo ves tú).") end
  for _, m in ipairs(Split(text)) do Queue(m, ch) end
  if d.popup and InGroup() then
    n = n + 1
    local id = ("%d%d"):format(time() % 100000, n)
    local body = text:gsub("|", "/")
    local parts = {}
    for i = 1, #body, 220 do parts[#parts + 1] = body:sub(i, i + 219) end
    local grp = GetNumRaidMembers() > 0 and "RAID" or "PARTY"
    Queue(("H|%s|%d|%s"):format(id, #parts, (title or "Reglas"):gsub("|", "/"):sub(1, 60)), grp, true)
    for i, t in ipairs(parts) do Queue(("C|%s|%d|%s"):format(id, i, t), grp, true) end
    d.last = { id = id, title = title or "Reglas", ts = time(), total = math.max(GetNumRaidMembers(), GetNumPartyMembers() + 1) - 1, ok = {} }
  end
  if R.page then R.page:RefreshLast() end
end
function R:LaunchCat(key) local c = Cat(key); if c then self:Launch(db().texts[key], c.name) end end
function R:AssignText()
  local a = db().assign
  local lines = { "===== ASIGNACIONES DE BUFOS Y ROLES =====" }
  for _, f in ipairs(ASSIGN) do
    local v = Trim(a[f[1]])
    if v ~= "" then lines[#lines + 1] = "• " .. f[2] .. ": " .. v:gsub("[\r\n]+", " / ")
    elseif not f[1]:find("section") and f[1] ~= "otros" then lines[#lines + 1] = "• " .. f[2] .. ": Por asignar" end
  end
  return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Recibir (si RuleSeparator está cargado, él enseña su ventana)
-------------------------------------------------------------------------------
local popup, incoming = nil, {}
local function ShowPopup(title, body, sender, id)
  if not popup then
    popup = CreateFrame("Frame", "WargamesRTRules", UIParent)
    popup:SetSize(640, 460); popup:SetPoint("CENTER", 0, 40); popup:SetFrameStrata("DIALOG"); popup:SetToplevel(true)
    popup.bg = UI.Tex(popup, "BACKGROUND", C.bg, 0.97); popup.bg:SetAllPoints(); popup.edge = UI.Border(popup, C.edgeHi)
    popup:EnableMouse(true); popup:SetMovable(true); popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart", popup.StartMoving); popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
    local logo = popup:CreateTexture(nil, "ARTWORK"); logo:SetTexture(WRT.MEDIA .. "Logo"); logo:SetSize(64, 64); logo:SetPoint("TOPLEFT", 12, -8)
    popup.title = UI.Text(popup, 18, C.gold, UI.SERIF); popup.title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -12)
    popup.sub = UI.Text(popup, 11, C.dim); popup.sub:SetPoint("TOPLEFT", popup.title, "BOTTOMLEFT", 0, -4)
    popup.area = UI.MultiEdit(popup, true)
    popup.area:SetPoint("TOPLEFT", 16, -80); popup.area:SetPoint("BOTTOMRIGHT", -16, 58)
    ns.P.UI.SetFont(popup.area.edit, 14, "")
    popup.ok = UI.Button(popup, "HE LEÍDO Y ACEPTO LAS REGLAS", 300, 32, "gold", function()
      if popup.sender and popup.id then SendAddonMessage(RS, "A|" .. popup.id, "WHISPER", popup.sender) end
      popup:Hide()
    end)
    popup.ok:SetPoint("BOTTOM", 0, 16)
  end
  popup.sender, popup.id = sender, id
  popup.title:SetText("Reglas: " .. title)
  popup.sub:SetText("Enviadas por " .. (sender or "?") .. "  ·  " .. date("%H:%M"))
  popup.area.edit.locked = body
  popup.area.edit:SetText(body)
  popup.area.scroll:SetVerticalScroll(0)
  popup:Show()
  PlaySound("RaidWarning")
end
WRT:On("CHAT_MSG_ADDON", function(prefix, msg, _, sender)
  if prefix ~= RS or sender == UnitName("player") or not WRT.db then return end
  local kind = msg:sub(1, 1)
  if kind == "A" then
    local id = msg:match("^A|(.+)$")
    local last = db().last
    if last and last.id == id and not last.ok[sender] then last.ok[sender] = true; if R.page then R.page:RefreshLast() end end
    return
  end
  if IsAddOnLoaded("RuleSeparator") or WRT.off.reglas or not db().receive then return end
  if kind == "H" then
    local id, total, title = msg:match("^H|([^|]+)|(%d+)|(.*)$")
    if id then incoming[sender .. id] = { total = tonumber(total), title = title, parts = {}, n = 0 } end
  elseif kind == "C" then
    local id, i, t = msg:match("^C|([^|]+)|(%d+)|(.*)$")
    local r = id and incoming[sender .. id]
    if r and not r.parts[tonumber(i)] then
      r.parts[tonumber(i)] = t; r.n = r.n + 1
      if r.n >= r.total then incoming[sender .. id] = nil; ShowPopup(r.title, table.concat(r.parts), sender, id) end
    end
  end
end)

local known = {}
WRT:On("RAID_ROSTER_UPDATE", function()
  if not WRT.db then return end
  local d = db()
  local now = {}
  for i = 1, GetNumRaidMembers() do local nm = GetRaidRosterInfo(i); if nm then now[nm] = true end end
  if d.whisper and not WRT.off.reglas and IsRaidLeader() and next(known) then
    local text = Trim(d.texts[d.whisperCat or "guild"])
    if text ~= "" then
      for nm in pairs(now) do if not known[nm] and nm ~= UnitName("player") then for _, m in ipairs(Split(text)) do Queue(m, "WHISPER", nil, nm) end end end
    end
  end
  known = now
end)

WRT:OnLoad(function()
  local d = WRT.db.reglas
  if type(d) ~= "table" then
    d = { cats = {}, texts = {}, assign = {}, channel = "RAID_WARNING", popup = true, receive = true, whisper = false, whisperCat = "guild" }
    for _, c in ipairs(BASE) do d.cats[#d.cats + 1] = { key = c[1], name = c[2], icon = "Interface\\Icons\\" .. c[3], base = true }; d.texts[c[1]] = "" end
    WRT.db.reglas = d
  end
end)
-- la primera vez: reglas de Wargames Suite y de RuleSeparator
WRT:On("PLAYER_LOGIN", function()
  local d = db()
  if d.imported then return end
  d.imported = true
  local cnt = 0
  local function take(cats, texts, assign)
    for _, c in ipairs(cats or {}) do
      if not Cat(c.key) then d.cats[#d.cats + 1] = { key = c.key, name = c.name, icon = c.icon } end
      if Trim(texts and texts[c.key]) ~= "" and Trim(d.texts[c.key]) == "" then d.texts[c.key] = texts[c.key]; cnt = cnt + 1 end
    end
    for k, v in pairs(assign or {}) do if Trim(v) ~= "" and Trim(d.assign[k]) == "" then d.assign[k] = v end end
  end
  local wg = WGS and WGS.db and WGS.db.banda and WGS.db.banda.reglas
  if type(wg) == "table" then take(wg.cats, wg.texts, wg.assign) end
  if type(rsDB) == "table" and type(rsDB.rules) == "table" then take(rsDB.cats, rsDB.rules, rsDB.buffs) end
  if cnt > 0 then WRT:Print(("reglas: traídas %d categorías de Wargames Suite y RuleSeparator."):format(cnt)) end
end)

-------------------------------------------------------------------------------
-- Página (pestaña Banda)
-------------------------------------------------------------------------------
local function Build(p)
  R.page = p
  local side = UI.Box(p); side:SetPoint("TOPLEFT"); side:SetPoint("BOTTOMLEFT"); side:SetWidth(210)
  p.navs = {}
  local ed = CreateFrame("Frame", nil, p); ed:SetPoint("TOPLEFT", side, "TOPRIGHT", 12, 0); ed:SetPoint("BOTTOMRIGHT", -6, 0)
  p.title = UI.Text(ed, 16, C.gold, UI.SERIF); p.title:SetPoint("TOPLEFT", 2, -2)
  p.count = UI.Text(ed, 11, C.dim); p.count:SetPoint("TOPRIGHT", -2, -4)
  p.box = UI.MultiEdit(ed); p.box:SetPoint("TOPLEFT", 0, -26); p.box:SetPoint("BOTTOMRIGHT", 0, 80)
  p.box.edit:SetScript("OnTextChanged", function(self, user)
    if user and p.sel and p.sel ~= "__assign" then db().texts[p.sel] = self:GetText() end
    p.count:SetText(#Split(self:GetText()) .. " mensajes")
  end)
  p.assign = CreateFrame("Frame", nil, ed); p.assign:SetPoint("TOPLEFT", 0, -26); p.assign:SetPoint("BOTTOMRIGHT", 0, 80); p.assign:Hide()
  p.fields = {}
  for i, a in ipairs(ASSIGN) do
    local l = UI.Text(p.assign, 12, C.dim); l:SetPoint("TOPLEFT", 2, -6 - (i - 1) * 42); l:SetText(a[2])
    local e = UI.Edit(p.assign, 300, 22); e:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3); e:SetPoint("RIGHT", p.assign, "RIGHT", -2, 0)
    e.onChange = function(s) db().assign[a[1]] = s:GetText() end
    p.fields[a[1]] = e
  end
  local launch = UI.Button(ed, "Lanzar", 110, 28, "gold", function()
    if p.sel == "__assign" then R:Launch(R:AssignText(), "Asignaciones") else R:LaunchCat(p.sel) end
  end)
  launch:SetPoint("BOTTOMLEFT", 0, 44)
  local ch = UI.Choice(ed, 150, CHANNELS, function() return db().channel end, function(v) db().channel = v end); ch:SetPoint("LEFT", launch, "RIGHT", 6, 0)
  local pv = UI.Button(ed, "Vista previa", 110, 28, "dark", function()
    for _, m in ipairs(Split(p.sel == "__assign" and R:AssignText() or db().texts[p.sel])) do Queue(m, "LOCAL") end
  end)
  pv:SetPoint("LEFT", ch, "RIGHT", 6, 0)
  p.del = UI.Button(ed, "Borrar", 80, 28, "dark", function()
    local c, i = Cat(p.sel)
    if c and not c.base then UI.Confirm("¿Borrar la categoría «" .. c.name .. "» y sus reglas?", function() db().texts[p.sel] = nil; table.remove(db().cats, i); p:Nav(); p:Select("guild") end) end
  end)
  p.del:SetPoint("LEFT", pv, "RIGHT", 6, 0)
  local o1 = UI.SwitchRow(ed, "Ventana «He leído y acepto»", nil, db().popup, function(v) db().popup = v end); o1:SetPoint("BOTTOMLEFT", 0, 6); o1:SetWidth(240)
  local o2 = UI.SwitchRow(ed, "Susurrar las reglas a quien entre", nil, db().whisper, function(v) db().whisper = v end); o2:SetPoint("LEFT", o1, "RIGHT", 10, 0); o2:SetWidth(260)
  p.last = UI.Text(ed, 11, C.goldDim); p.last:SetPoint("BOTTOMRIGHT", -2, 52)
  local lb = CreateFrame("Button", nil, ed); lb:SetAllPoints(p.last)
  lb:SetScript("OnEnter", function(self)
    local l = db().last
    if not l then return end
    local names = {}
    for nm in pairs(l.ok) do names[#names + 1] = nm end
    table.sort(names)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(l.title .. " · " .. date("%H:%M", l.ts), 1, 0.82, 0.3)
    GameTooltip:AddLine(#names > 0 and table.concat(names, ", ") or "Nadie ha aceptado todavía.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  lb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function p:RefreshLast()
    local l = db().last
    if not l then self.last:SetText("") return end
    local k = 0; for _ in pairs(l.ok) do k = k + 1 end
    self.last:SetText(("%s: aceptaron %d de %d"):format(l.title, k, l.total or 0))
  end
  function p:Select(key)
    self.sel = key
    for _, b in ipairs(self.navs) do b:SetSelected(b.key == key) end
    if key == "__assign" then
      self.title:SetText("Asignaciones de mejoras y roles"); self.box:Hide(); self.assign:Show(); self.del:Hide()
      for k, e in pairs(self.fields) do e:SetText(db().assign[k] or "") end
      self.count:SetText(#Split(R:AssignText()) .. " mensajes")
    else
      local c = Cat(key)
      self.title:SetText(c and c.name or ""); self.box:Show(); self.assign:Hide()
      self.box.edit:SetText(db().texts[key] or "")
      UI.Shown(self.del, c and not c.base)
    end
  end
  function p:Nav()
    for _, b in ipairs(self.navs) do b:Hide() end
    local list = {}
    for _, c in ipairs(db().cats) do list[#list + 1] = c end
    list[#list + 1] = { key = "__assign", name = "Asignaciones", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings" }
    for i, it in ipairs(list) do
      local b = self.navs[i]
      if not b then
        b = UI.Row(side, 28); b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 30); b:SetPoint("RIGHT", -6, 0)
        b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetSize(20, 20); b.ic:SetPoint("LEFT", 5, 0); b.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.t = UI.Text(b, 11, C.text); b.t:SetPoint("LEFT", b.ic, "RIGHT", 8, 0); b.t:SetPoint("RIGHT", -4, 0)
        self.navs[i] = b
      end
      b.key = it.key; b.ic:SetTexture(it.icon); b.t:SetText(it.name)
      b:SetScript("OnClick", function() p:Select(it.key) end)
      b:Show()
    end
    self.add:ClearAllPoints(); self.add:SetPoint("TOPLEFT", side, "TOPLEFT", 6, -10 - #list * 30)
  end
  p.add = UI.Button(side, "+ Nueva categoría", 196, 24, "dark", function()
    UI.Prompt("Nombre de la nueva categoría de reglas:", "", function(t)
      t = Trim(t)
      if t == "" then return end
      local key = "c" .. time() .. math.random(99)
      db().cats[#db().cats + 1] = { key = key, name = t, icon = "Interface\\Icons\\INV_Misc_Note_01" }
      db().texts[key] = ""
      p:Nav(); p:Select(key)
    end)
  end)
  p:Nav(); p:Select("guild"); p:RefreshLast()
end

ns.BandaItems = ns.BandaItems or {}
table.insert(ns.BandaItems, { key = "reglas", name = "Reglas", icon = "Interface\\Icons\\INV_Misc_Note_02", build = Build, show = function(p) p:RefreshLast() end })
