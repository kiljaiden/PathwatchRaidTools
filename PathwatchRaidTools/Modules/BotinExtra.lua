--[[ Pathwatch Raid Tools - Modules/BotinExtra.lua
     Cambios de especialización (idea de KaderRaidTools: ahora también se apuntan solos por susurro y salen
     marcados en las tiradas) y Método de botín (idea de Kader's Raid Utilities: se pone solo al formar grupo
     o banda, con un perfil para grupo y otro para banda, y maestro despojador a quien digas). ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

-------------------------------------------------------------------------------
-- Cambios de especialización
-------------------------------------------------------------------------------
local CH = P:Module({
  key = "cambios", name = "Cambios de especialización", group = "botin", order = 20,
  icon = "Interface\\Icons\\Ability_DualWield",
  desc = "Quién tira por otra especialización hoy. Se apuntan solos por susurro («cambio: tanque»).",
  defaults = { list = {}, whisperWord = "cambio", autoReply = true },
})
P.Cambios = CH

local function db() return P.db.cambios end
function CH:Get(name) return db().list[name] end
function CH:Set(name, spec)
  if not name or name == "" then return end
  db().list[name] = (spec and spec ~= "") and spec or nil
  P.Hub:Refresh("cambios")
end
function CH:Ask() P:Say(("Susurradme vuestros cambios de especialización para el botín: «%s: tanque»."):format(db().whisperWord), "GROUP") end
function CH:Announce()
  local t = {}
  for n, s in pairs(db().list) do t[#t + 1] = n .. " » " .. s end
  table.sort(t)
  if #t == 0 then P:Say("No hay cambios de especialización.", "GROUP") return end
  P:Say("Cambios de especialización:", "GROUP")
  local line = ""
  for _, s in ipairs(t) do
    if #line + #s > 220 then P:Say(line, "GROUP"); line = "" end
    line = line .. (line ~= "" and ", " or "") .. s
  end
  if line ~= "" then P:Say(line, "GROUP") end
end

P:On("CHAT_MSG_WHISPER", function(msg, sender)
  if not P:Active("cambios") then return end
  local w = db().whisperWord:lower()
  local spec = msg:lower():match("^%s*" .. w .. "%s*[:%-]?%s*(.+)$")
  if not spec then return end
  if spec == "nada" or spec == "ninguno" or spec == "borrar" then spec = nil end
  CH:Set(sender, spec)
  P:Log("Interface\\Icons\\Ability_DualWield", ("Cambio de %s: %s"):format(sender, spec or "borrado"))
  if db().autoReply then SendChatMessage(spec and ("Pathwatch > Apuntado tu cambio: " .. spec) or "Pathwatch > Borrado tu cambio.", "WHISPER", nil, sender) end
end)

P:Slash({ "cambios" }, "[pedir|anunciar|vaciar]  cambios de especialización", function(r)
  r = (r or ""):lower()
  if r == "pedir" then CH:Ask() elseif r == "anunciar" then CH:Announce() elseif r == "vaciar" then wipe(db().list) else P.Hub:Open("cambios") end
end)

function CH.build(page)
  local card = UI.Card(page, "Lista de hoy", "Interface\\Icons\\Ability_DualWield")
  card:SetPoint("TOPLEFT"); card:SetPoint("BOTTOMLEFT"); card:SetPoint("RIGHT", page, "CENTER", 60, 0)
  local bt = UI.ButtonRow(card, {
    { "Pedir en banda", "primary", function() CH:Ask() end },
    { "Anunciar", "ghost", function() CH:Announce() end },
    { "Añadir", "ghost", function() UI.Prompt("Nombre y especialización (Nombre: tanque):", "", function(t)
      local n, s = t:match("^%s*([^:]+)%s*:%s*(.+)$"); if n then CH:Set((n:gsub("%s+$", "")), s) end end) end },
    { "Vaciar", "danger", function() UI.Confirm("¿Borrar todos los cambios?", function() wipe(db().list); CH.show(page) end) end },
  }, 24)
  bt[1]:SetPoint("TOPLEFT", 14, -42)
  page.list = UI.List(card, 30, function(r)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 12, 0); r.n:SetWidth(180)
    r.s = UI.Text(r, 12, C.accent); r.s:SetPoint("LEFT", r.n, "RIGHT", 8, 0); r.s:SetPoint("RIGHT", -30, 0)
    r.x = UI.Button(r, "x", 20, 20, "flat", function(b) CH:Set(b:GetParent().data.name, nil) end); r.x:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnClick", function(self) local d = self.data; UI.Prompt("Especialización de " .. d.name .. ":", d.spec, function(t) CH:Set(d.name, t) end) end)
  end, function(r, d) r.n:SetText(P:ColorName(d.name)); r.s:SetText(d.spec) end)
  page.list:SetPoint("TOPLEFT", 14, -76); page.list:SetPoint("BOTTOMRIGHT", -18, 14)
  page.list:SetEmpty("Nadie ha pedido cambio. Pulsa «Pedir en banda».")
  local opt = UI.Card(page, "Cómo funciona", "Interface\\Icons\\INV_Misc_Note_01")
  opt:SetPoint("TOPLEFT", card, "TOPRIGHT", 14, 0); opt:SetPoint("BOTTOMRIGHT")
  local t = UI.Text(opt, 11, C.dim); t:SetPoint("TOPLEFT", 16, -44); t:SetPoint("RIGHT", -16, 0)
  t:SetText("Cuando alguien te susurra la palabra clave seguida de su especialización, queda apuntado. En el Maestro despojador sus tiradas salen con el aviso del cambio.\n\nPara borrar el suyo puede susurrar «cambio: nada».")
  local w = UI.Field(opt, "Palabra clave", 200); w:SetPoint("TOPLEFT", 16, -150); w:SetText(db().whisperWord)
  w.onCommit = function(e) local v = (e:GetText() or ""):gsub("%s", ""); if v ~= "" then db().whisperWord = v end end
  local ar = UI.Toggle(opt, "Responder por susurro", "Confirma al jugador que se ha apuntado.", function() return db().autoReply end, function(v) db().autoReply = v end)
  ar:SetPoint("TOPLEFT", 16, -190); ar:SetPoint("RIGHT", -16, 0)
end
function CH.show(page)
  local rows = {}
  for n, s in pairs(db().list) do rows[#rows + 1] = { name = n, spec = s } end
  table.sort(rows, function(a, b) return a.name < b.name end)
  page.list:SetData(rows)
end
function CH.status() local n = 0; for _ in pairs(db().list) do n = n + 1 end; return n .. " cambios" end

-------------------------------------------------------------------------------
-- Método de botín
-------------------------------------------------------------------------------
local LM = P:Module({
  key = "metodo", name = "Método de botín", group = "botin", order = 30,
  icon = "Interface\\Icons\\INV_Box_01",
  desc = "Pone solo el método y el umbral de botín al formar grupo o banda.",
  defaults = { party = { method = "group", threshold = 2 }, raid = { method = "master", threshold = 4, master = "" }, auto = true },
})
local function ldb() return P.db.metodo end
local METHODS = { { "freeforall", "Libre para todos" }, { "roundrobin", "Por turnos" }, { "master", "Maestro despojador" }, { "group", "Botín de grupo" }, { "needbeforegreed", "Necesidad antes que codicia" } }
local QUALS = { { 2, "|cff1eff00Poco común|r" }, { 3, "|cff0070ddRaro|r" }, { 4, "|cffa335eeÉpico|r" } }

function LM:Apply(force)
  if not P:Active("metodo") then return end
  if not P:IsLeader() or not P:InGroup() then return end
  local prof = P:InRaid() and ldb().raid or ldb().party
  local cur = GetLootMethod()
  if cur ~= prof.method or force then
    if prof.method == "master" then
      local ml = (prof.master and prof.master ~= "") and prof.master or P.player
      SetLootMethod("master", ml)
    else
      SetLootMethod(prof.method)
    end
  end
  P:After(1.5, function() if GetLootThreshold() ~= prof.threshold then SetLootThreshold(prof.threshold) end end)
end

local lastKind
local function check()
  local kind = P:InRaid() and "raid" or (P:InGroup() and "party" or nil)
  if kind and kind ~= lastKind and ldb().auto then P:After(1, function() LM:Apply() end) end
  lastKind = kind
end
P:On("PARTY_MEMBERS_CHANGED", check)
P:On("RAID_ROSTER_UPDATE", check)
P:On("PARTY_LEADER_CHANGED", function() lastKind = nil; check() end)
P:Slash({ "metodo" }, "pone ahora el método de botín", function() LM:Apply(true) end)

function LM.build(page)
  local function profile(title, icon, key, anchor)
    local c = UI.Card(page, title, icon)
    c:SetHeight(220)
    if anchor then c:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 14, 0); c:SetPoint("RIGHT") else c:SetPoint("TOPLEFT"); c:SetPoint("RIGHT", page, "CENTER", -7, 0) end
    local p = ldb()[key]
    local l1 = UI.Label(c, "Método"); l1:SetPoint("TOPLEFT", 16, -48)
    local m = UI.Choice(c, 240, METHODS, function() return p.method end, function(v) p.method = v end); m:SetPoint("TOPLEFT", 16, -64)
    local l2 = UI.Label(c, "Umbral"); l2:SetPoint("TOPLEFT", 16, -100)
    local q = UI.Choice(c, 240, QUALS, function() return p.threshold end, function(v) p.threshold = v end); q:SetPoint("TOPLEFT", 16, -116)
    if key == "raid" then
      local e = UI.Field(c, "Maestro despojador", 240, "vacío = tú"); e:SetPoint("TOPLEFT", 16, -168); e:SetText(p.master or "")
      e.onCommit = function(x) p.master = (x:GetText() or ""):gsub("%s", "") end
    end
    return c
  end
  local a = profile("En grupo", "Interface\\Icons\\INV_Misc_GroupNeedMore", "party")
  profile("En banda", "Interface\\Icons\\INV_Misc_GroupLooking", "raid", a)
  local c = UI.Card(page, "Automático", "Interface\\Icons\\INV_Misc_Gear_01")
  c:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -14); c:SetPoint("RIGHT"); c:SetHeight(130)
  local t = UI.Toggle(c, "Ponerlo solo", "Al formar grupo, al pasar a banda o al ser nombrado líder.", function() return ldb().auto end, function(v) ldb().auto = v end)
  t:SetPoint("TOPLEFT", 16, -46); t:SetPoint("RIGHT", -16, 0)
  local b = UI.Button(c, "Poner ahora", 140, 26, "primary", function() LM:Apply(true) end); b:SetPoint("TOPLEFT", 16, -92)
end
function LM.status()
  local m = GetLootMethod()
  for _, x in ipairs(METHODS) do if x[1] == m then return x[2] end end
  return m or "-"
end
