--[[ Pathwatch Raid Tools - Modules/Reclutar.lua
     Anuncio LFM (idea de KaderRaidTools, mejorada: se para solo al llenar la banda, enlaces de logros,
     varios canales a la vez y vista previa) e Invitaciones (idea de Kader's Raid Utilities, mejorada:
     palabras clave, solo hermandad o amigos, convertir a banda al llenarse, ayudantes automáticos,
     invitar a la hermandad por nivel, rango o zona y desde una lista pegada). ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

-------------------------------------------------------------------------------
-- Anuncio LFM
-------------------------------------------------------------------------------
local L = P:Module({
  key = "lfm", name = "Anuncio de banda (LFM)", group = "reclutar", order = 10,
  icon = "Interface\\Icons\\INV_Letter_15",
  desc = "Repite tu anuncio de busco gente en los canales que elijas y se para solo al llenar la banda.",
  defaults = { raid = "ICC", size = 25, tanks = 0, heals = 0, melee = 0, ranged = 0, gs = "", extra = "", interval = 60,
               channels = { GUILD = false, YELL = false }, numbered = {}, autoStop = true, sent = 0 },
})
P.LFM = L
local function ldb() return P.db.lfm end
L.running = false

function L:Build()
  local d = ldb()
  local need = {}
  if d.tanks > 0 then need[#need + 1] = d.tanks .. " tanque" .. (d.tanks > 1 and "s" or "") end
  if d.heals > 0 then need[#need + 1] = d.heals .. " sanador" .. (d.heals > 1 and "es" or "") end
  if d.melee > 0 then need[#need + 1] = d.melee .. " cuerpo a cuerpo" end
  if d.ranged > 0 then need[#need + 1] = d.ranged .. " a distancia" end
  local msg = ("LFM %s %d"):format(d.raid ~= "" and d.raid or "banda", d.size)
  if #need > 0 then msg = msg .. " - Falta: " .. table.concat(need, ", ") end
  if d.gs ~= "" then msg = msg .. " - GS " .. d.gs .. "+" end
  if d.extra ~= "" then msg = msg .. " - " .. d.extra end
  msg = msg:gsub("{(%d+)}", function(id) return GetAchievementLink(tonumber(id)) or "" end)
  return msg
end

function L:Send()
  local d = ldb()
  local msg = self:Build()
  if #msg > 255 then P:Print("el anuncio es demasiado largo (" .. #msg .. " de 255).") self:Stop() return end
  local any = false
  for num, on in pairs(d.numbered) do
    if on then
      local id = GetChannelName(num)
      if id and id > 0 then SendChatMessage(msg, "CHANNEL", nil, id); any = true end
    end
  end
  if d.channels.GUILD and IsInGuild() then SendChatMessage(msg, "GUILD"); any = true end
  if d.channels.YELL then SendChatMessage(msg, "YELL"); any = true end
  if not any then P:Print("elige al menos un canal para el anuncio.") self:Stop() return end
  d.sent = d.sent + 1
  self.nextAt = GetTime() + d.interval
end

function L:Start()
  if self.running then return end
  self.running = true
  self:Send()
  if not self.running then return end
  self.timer = P:Every(1, function()
    if not L.running then return end
    if ldb().autoStop and P:GroupSize() >= ldb().size then P:Print("banda llena: anuncio parado."); L:Stop() return end
    if GetTime() >= (L.nextAt or 0) then L:Send() end
  end)
  P:Log("Interface\\Icons\\INV_Letter_15", "Anuncio LFM en marcha")
  P.Hub:Refresh("lfm")
end
function L:Stop()
  self.running = false
  if self.timer then self.timer:Cancel(); self.timer = nil end
  P.Hub:Refresh("lfm")
end
P:Slash({ "lfm" }, "[empezar|parar]  anuncio de banda", function(r)
  r = (r or ""):lower()
  if r == "empezar" or r == "start" then L:Start() elseif r == "parar" or r == "stop" then L:Stop() else P.Hub:Open("lfm") end
end)
P:Slash({ "logro" }, "<enlace de logro>  dice su número para usar {número} en el anuncio", function(r)
  local id = r and r:match("achievement:(%d+)")
  P:Print(id and ("ese logro es {" .. id .. "}") or "Mayús+clic en un logro después de /prt logro.")
end)

function L.build(page)
  local d = ldb()
  local form = UI.Card(page, "Anuncio", "Interface\\Icons\\INV_Letter_15")
  form:SetPoint("TOPLEFT"); form:SetPoint("RIGHT", page, "CENTER", 40, 0); form:SetHeight(330)
  local function field(label, key, w, x, y, num)
    local e = UI.Field(form, label, w); e:SetPoint("TOPLEFT", x, y)
    e:SetText(tostring(d[key] or ""))
    if num then e:SetNumeric(true) end
    e.onChange = function(x2, user)
      if not user then return end
      if num then d[key] = tonumber(x2:GetText()) or 0 else d[key] = x2:GetText() or "" end
      if page.preview then L.show(page) end
    end
    return e
  end
  field("Banda", "raid", 200, 16, -62)
  field("Tamaño", "size", 70, 226, -62, true)
  field("GearScore mínimo", "gs", 110, 306, -62)
  field("Tanques", "tanks", 70, 16, -116, true)
  field("Sanadores", "heals", 70, 96, -116, true)
  field("Cuerpo a cuerpo", "melee", 110, 176, -116, true)
  field("A distancia", "ranged", 90, 296, -116, true)
  field("Texto extra (usa {número} para un logro)", "extra", 370, 16, -170)
  local pl = UI.Label(form, "Vista previa"); pl:SetPoint("TOPLEFT", 16, -208)
  page.preview = UI.Text(form, 11, C.accent); page.preview:SetPoint("TOPLEFT", 16, -224); page.preview:SetPoint("RIGHT", -16, 0)
  page.len = UI.Text(form, 10, C.dim); page.len:SetPoint("TOPRIGHT", -16, -208)
  page.start = UI.Button(form, "Empezar", 120, 30, "primary", function() if L.running then L:Stop() else L:Start() end end)
  page.start:SetPoint("BOTTOMLEFT", 16, 16)
  page.once = UI.Button(form, "Mandar una vez", 130, 30, "ghost", function() L:Send() end); page.once:SetPoint("LEFT", page.start, "RIGHT", 8, 0)
  page.state = UI.Chip(form, "", C.dim); page.state:SetPoint("LEFT", page.once, "RIGHT", 14, 0)

  local ch = UI.Card(page, "Canales", "Interface\\Icons\\INV_Misc_Horn_01")
  ch:SetPoint("TOPLEFT", form, "TOPRIGHT", 14, 0); ch:SetPoint("TOPRIGHT"); ch:SetHeight(330)
  page.chCard = ch
  page.chRows = {}
  local il = UI.Label(ch, "Cada cuánto"); il:SetPoint("BOTTOMLEFT", 16, 58)
  local sl = UI.Slider(ch, 180, 20, 300, 10, d.interval, function(v) d.interval = v end, function(v) return v .. " s" end)
  sl:SetPoint("BOTTOMLEFT", 16, 36)
  local as = UI.Toggle(ch, "Parar al llenar la banda", nil, function() return d.autoStop end, function(v) d.autoStop = v end)
  as:SetPoint("BOTTOMLEFT", 16, 6); as:SetPoint("RIGHT", -16, 0)

  local help = UI.Card(page, "Consejos", "Interface\\Icons\\INV_Misc_Note_01")
  help:SetPoint("TOPLEFT", form, "BOTTOMLEFT", 0, -14); help:SetPoint("BOTTOMRIGHT")
  local ht = UI.Text(help, 11, C.dim); ht:SetPoint("TOPLEFT", 16, -44); ht:SetPoint("RIGHT", -16, 0)
  ht:SetText("· Usa 30 segundos o más para que el servidor no te silencie.\n· Para poner un logro: escribe /prt logro y Mayús+clic en el logro; pon el número entre llaves en el texto extra, por ejemplo {4530}.\n· Los números de tanques, sanadores, cuerpo a cuerpo y distancia que dejes en 0 no salen en el anuncio.")
end

function L.show(page)
  local d = ldb()
  local msg = L:Build()
  page.preview:SetText(msg)
  page.len:SetText(#msg .. " / 255"); page.len:SetTextColor(#msg > 255 and 1 or C.dim[1], #msg > 255 and 0.4 or C.dim[2], #msg > 255 and 0.4 or C.dim[3])
  page.start.text:SetText(L.running and "Parar" or "Empezar"); page.start:SetStyle(L.running and "danger" or "primary")
  page.state:Set(L.running and ("En marcha · " .. d.sent .. " enviados") or "Parado", L.running and C.good or C.dim)
  -- canales
  local list = { { key = "GUILD", name = "Hermandad" }, { key = "YELL", name = "Gritar" } }
  local chans = { GetChannelList() }
  for i = 1, #chans, 2 do list[#list + 1] = { num = chans[i], name = chans[i] .. ". " .. chans[i + 1] } end
  for i, c in ipairs(list) do
    local r = page.chRows[i]
    if not r then
      r = UI.Toggle(page.chCard, "", nil, function() return false end, function() end)
      page.chRows[i] = r
    end
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 16, -46 - (i - 1) * 30); r:SetPoint("RIGHT", -16, 0)
    r.title:SetText(c.name)
    if c.num then
      r.switch:SetChecked(d.numbered[c.num]); r.switch:SetScript("OnClick", function(s) s:SetChecked(not s.checked); d.numbered[c.num] = s.checked or nil end)
    else
      r.switch:SetChecked(d.channels[c.key]); r.switch:SetScript("OnClick", function(s) s:SetChecked(not s.checked); d.channels[c.key] = s.checked end)
    end
    UI.Shown(r, i <= 7)
  end
  for i = #list + 1, #page.chRows do page.chRows[i]:Hide() end
end
function L.status() return L.running and ("En marcha (" .. ldb().sent .. ")") or "Parado" end
P:OnLogin(function() P:Every(1, function() if L.running then P.Hub:Refresh("lfm") end end) end)

-------------------------------------------------------------------------------
-- Invitaciones
-------------------------------------------------------------------------------
local I = P:Module({
  key = "invitar", name = "Invitaciones", group = "reclutar", order = 20,
  icon = "Interface\\Icons\\Spell_Holy_PrayerOfSpirit",
  desc = "Invita solo a quien te susurra la palabra clave e invita a la hermandad en bloque.",
  defaults = { keywords = "inv, invitar, +", onlyTrusted = false, autoRaid = true, autoPromote = "", minLevel = 80, maxRank = 10, sameZone = false, reply = true },
})
local function idb() return P.db.invitar end

local function Trusted(name)
  if not idb().onlyTrusted then return true end
  for i = 1, GetNumGuildMembers() do if GetGuildRosterInfo(i) == name then return true end end
  for i = 1, GetNumFriends() do if GetFriendInfo(i) == name then return true end end
  return false
end

local function Full()
  if P:InRaid() then return GetNumRaidMembers() >= 40 end
  return false
end

function I:Invite(name)
  if not name or name == "" or name == P.player or P:UnitByName(name) then return end
  if not P:InRaid() and GetNumPartyMembers() >= 4 then
    if idb().autoRaid and P:IsLeader() then ConvertToRaid() else P:Print("el grupo está lleno: conviértelo en banda.") return end
  end
  if Full() then return end
  InviteUnit(name)
end

P:On("CHAT_MSG_WHISPER", function(msg, sender)
  if not P:Active("invitar") then return end
  local m = msg:lower():gsub("^%s+", ""):gsub("%s+$", "")
  for w in (idb().keywords .. ","):gmatch("%s*(.-)%s*,") do
    if w ~= "" and m == w:lower() then
      if Trusted(sender) then
        I:Invite(sender)
        P:Log("Interface\\Icons\\Spell_Holy_PrayerOfSpirit", "Invitado " .. sender)
      elseif idb().reply then
        SendChatMessage("Pathwatch > Ahora solo invito a la hermandad y a mis amigos.", "WHISPER", nil, sender)
      end
      return
    end
  end
end)

-- ayudantes automáticos (convertir a banda solo se hace al invitar a un sexto, en I:Invite:
-- así un grupo de 5 en mazmorra no se convierte en banda)
P:On("RAID_ROSTER_UPDATE", function()
  if not P:Active("invitar") or not IsRaidLeader() then return end
  local list = {}
  for n in (idb().autoPromote .. ","):gmatch("%s*(.-)%s*,") do if n ~= "" then list[n:lower()] = true end end
  for i = 1, GetNumRaidMembers() do
    local name, rank = GetRaidRosterInfo(i)
    if name and rank == 0 and list[name:lower()] then PromoteToAssistant(name) end
  end
end)

function I:Guild()
  if not IsInGuild() then P:Print("no tienes hermandad.") return end
  GuildRoster()
  local d, zone, n = idb(), GetRealZoneText(), 0
  for i = 1, GetNumGuildMembers() do
    local name, _, rankIndex, level, _, gzone, _, _, online = GetGuildRosterInfo(i)
    if online and name ~= P.player and level >= d.minLevel and rankIndex <= d.maxRank and (not d.sameZone or gzone == zone) then
      self:Invite(name); n = n + 1
    end
  end
  P:Print(n .. " invitaciones a la hermandad.")
  if IsInGuild() and n > 0 then SendChatMessage(("Invitando a la banda (nivel %d+). Si no te llega, susurra «%s»."):format(d.minLevel, (d.keywords:match("^%s*([^,]+)") or "inv")), "GUILD") end
end

function I:List(text)
  local n = 0
  for name in (text or ""):gmatch("[^%s,;]+") do self:Invite(name); n = n + 1 end
  P:Print(n .. " invitaciones.")
end

P:Slash({ "invitar", "inv" }, "[hermandad]  invitaciones", function(r)
  if (r or ""):lower() == "hermandad" then I:Guild() else P.Hub:Open("invitar") end
end)

function I.build(page)
  local d = idb()
  local a = UI.Card(page, "Por susurro", "Interface\\Icons\\INV_Letter_02")
  a:SetPoint("TOPLEFT"); a:SetPoint("RIGHT", page, "CENTER", -7, 0); a:SetHeight(300)
  local kw = UI.Field(a, "Palabras clave (separadas por comas)", 300); kw:SetPoint("TOPLEFT", 16, -62); kw:SetText(d.keywords)
  kw.onCommit = function(e) d.keywords = e:GetText() or "" end
  local y = -100
  for _, o in ipairs({
    { "Solo hermandad y amigos", "A los demás les responde que no.", "onlyTrusted" },
    { "Convertir en banda al llenarse", nil, "autoRaid" },
    { "Responder por susurro", nil, "reply" },
  }) do
    local t = UI.Toggle(a, o[1], o[2], function() return d[o[3]] end, function(v) d[o[3]] = v end)
    t:SetPoint("TOPLEFT", 16, y); t:SetPoint("RIGHT", -16, 0); y = y - t:GetHeight() - 8
  end
  local pr = UI.Field(a, "Hacer ayudante al entrar (nombres)", 300, "Nombre, Nombre"); pr:SetPoint("TOPLEFT", 16, y - 20); pr:SetText(d.autoPromote)
  pr.onCommit = function(e) d.autoPromote = e:GetText() or "" end

  local g = UI.Card(page, "Hermandad", "Interface\\Icons\\INV_Shirt_GuildTabard_01")
  g:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0); g:SetPoint("RIGHT"); g:SetHeight(300)
  local l1 = UI.Label(g, "Nivel mínimo"); l1:SetPoint("TOPLEFT", 16, -48)
  local s1 = UI.Slider(g, 200, 1, 80, 1, d.minLevel, function(v) d.minLevel = v end); s1:SetPoint("TOPLEFT", 16, -66)
  local l2 = UI.Label(g, "Hasta el rango (0 = maestro)"); l2:SetPoint("TOPLEFT", 16, -98)
  local s2 = UI.Slider(g, 200, 0, 10, 1, d.maxRank, function(v) d.maxRank = v end, function(v)
    local n = GuildControlGetRankName and GuildControlGetRankName(v + 1); return (n and n ~= "") and (v .. " · " .. n) or tostring(v) end)
  s2:SetPoint("TOPLEFT", 16, -116)
  local z = UI.Toggle(g, "Solo los que están en mi zona", nil, function() return d.sameZone end, function(v) d.sameZone = v end)
  z:SetPoint("TOPLEFT", 16, -150); z:SetPoint("RIGHT", -16, 0)
  local gb = UI.Button(g, "Invitar a la hermandad", 200, 30, "primary", function() I:Guild() end); gb:SetPoint("BOTTOMLEFT", 16, 16)

  local l = UI.Card(page, "Desde una lista", "Interface\\Icons\\INV_Scroll_03")
  l:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -14); l:SetPoint("BOTTOMRIGHT")
  local box = UI.MultiEdit(l); box:SetPoint("TOPLEFT", 16, -44); box:SetPoint("BOTTOMRIGHT", -180, 16)
  local lb = UI.Button(l, "Invitar a la lista", 150, 30, "primary", function() I:List(box.edit:GetText()) end); lb:SetPoint("TOPRIGHT", -16, -44)
  local lt = UI.Text(l, 10, C.dim); lt:SetPoint("TOPLEFT", lb, "BOTTOMLEFT", 0, -10); lt:SetWidth(150)
  lt:SetText("Pega nombres separados por espacios, comas o líneas (por ejemplo, la lista de asistentes de otra banda).")
end
function I.status() return ("Palabras: %s"):format(idb().keywords) end
