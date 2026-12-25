--[[ Pathwatch Raid Tools - Core/Core.lua
     Núcleo propio: eventos, temporizadores, ajustes, mensajes entre addons, módulos, actividad y órdenes.
     Todo el código es propio; las ideas vienen de KaderRaidTools, Kader's Raid Utilities e Invisus Raid Tools.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local ADDON, ns = ...
local P = {}
ns.P = P
_G.PathwatchRaidTools = P

P.name = ADDON
P.version = GetAddOnMetadata(ADDON, "Version") or "1.0.0"
P.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
P.PREFIX = "PRT"
P.player = UnitName("player")

function P:Print(...)
  local t = {}
  for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
  DEFAULT_CHAT_FRAME:AddMessage("|cff40dcc8Pathwatch RT|r: " .. table.concat(t, " "))
end

local function safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then geterrorhandler()(err) end
  return ok
end
P.Safe = safe

-------------------------------------------------------------------------------
-- Eventos (varios oyentes por evento)
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local handlers = {}
function P:On(event, fn)
  if not handlers[event] then handlers[event] = {}; ev:RegisterEvent(event) end
  table.insert(handlers[event], fn)
end
ev:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event]) do safe(fn, ...) end
end)

-- Mensajes internos entre módulos
local bus = {}
function P:Listen(msg, fn) bus[msg] = bus[msg] or {}; table.insert(bus[msg], fn) end
function P:Fire(msg, ...) if bus[msg] then for _, fn in ipairs(bus[msg]) do safe(fn, ...) end end end

-------------------------------------------------------------------------------
-- Temporizadores sin librerías
-------------------------------------------------------------------------------
local timers = {}
local tf = CreateFrame("Frame")
tf:Hide()
tf:SetScript("OnUpdate", function(self)
  local now = GetTime()
  for i = #timers, 1, -1 do
    local x = timers[i]
    if x.dead then table.remove(timers, i)
    elseif now >= x.t then
      if x.every then x.t = now + x.every else table.remove(timers, i) end
      safe(x.fn)
    end
  end
  if #timers == 0 then self:Hide() end
end)
--- Ejecuta fn dentro de sec segundos. Devuelve un objeto con :Cancel().
function P:After(sec, fn)
  local x = { t = GetTime() + (sec or 0), fn = fn }
  function x:Cancel() self.dead = true end
  timers[#timers + 1] = x
  tf:Show()
  return x
end
--- Repite fn cada sec segundos hasta :Cancel().
function P:Every(sec, fn)
  local x = self:After(sec, fn)
  x.every = sec
  return x
end

-------------------------------------------------------------------------------
-- Ajustes guardados
-------------------------------------------------------------------------------
P.DEFAULTS = {
  hub = { w = 1180, h = 740, scale = 1, alpha = 0.97, last = "inicio" },
  minimap = { hide = false, angle = 200 },
  modules = {},      -- clave -> false si está apagado
  force = {},        -- clave -> true para no ceder aunque esté el dueño
  activity = {},     -- últimos sucesos { t, icon, text }
  panels = {},
  letra = { font = "", scale = 1, barra = "" },   -- (3.0.0) fuente y tamaño de letra de todo el Panel ("" = la del juego)
}
local function merge(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then dst[k] = {}; merge(dst[k], v) else dst[k] = v end
    elseif type(v) == "table" and type(dst[k]) == "table" and not v.__noMerge then
      merge(dst[k], v)
    end
  end
end
P.Merge = merge

P.onLoad, P.onLogin = {}, {}
function P:OnLoad(fn) table.insert(self.onLoad, fn) end
function P:OnLogin(fn) table.insert(self.onLogin, fn) end

P:On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  PathwatchRaidToolsDB = PathwatchRaidToolsDB or {}
  merge(PathwatchRaidToolsDB, P.DEFAULTS)
  P.db = PathwatchRaidToolsDB
  for _, m in ipairs(P.modules) do
    if m.defaults then
      P.db[m.key] = P.db[m.key] or {}
      merge(P.db[m.key], m.defaults)
    end
  end
  for _, fn in ipairs(P.onLoad) do safe(fn) end
end)

P:On("PLAYER_LOGIN", function()
  P.player = UnitName("player")
  P:CheckOwners()
  for _, m in ipairs(P.modules) do
    if m.init then safe(m.init, m) end
  end
  for _, m in ipairs(P.modules) do
    if P:Active(m.key) and m.enable then safe(m.enable, m) end
  end
  for _, fn in ipairs(P.onLogin) do safe(fn) end
  P:Print("cargado. |cff40dcc8/prt|r abre el Panel de control.")
end)

-------------------------------------------------------------------------------
-- Módulos
--   m = { key, name, group, icon, desc, order, defaults, owner = {addon,...}, init(m), enable(m), disable(m),
--         build(page), show(page), status() -> texto corto para el panel, card = true para la portada }
-------------------------------------------------------------------------------
P.modules, P.byKey = {}, {}
function P:Module(m)
  m.order = m.order or 50
  self.modules[#self.modules + 1] = m
  self.byKey[m.key] = m
  table.sort(self.modules, function(a, b) return a.order < b.order end)
  return m
end
function P:Get(key) return self.byKey[key] end
function P:DB(key) return self.db and self.db[key] end

--- ¿Lo lleva otro addon de la comunidad? Devuelve el título del dueño.
function P:CededTo(key)
  local m = self.byKey[key]
  if not m or not m.owner or (self.db and self.db.force[key]) then return nil end
  for _, a in ipairs(m.owner) do
    if self.loadedOwners and self.loadedOwners[a] then return self.loadedOwners[a] end
  end
end

function P:Enabled(key) return self.db and self.db.modules[key] ~= false end
function P:Active(key) return self:Enabled(key) and not self:CededTo(key) end

function P:SetEnabled(key, on)
  local m = self.byKey[key]
  local was = self:Active(key)
  self.db.modules[key] = on and true or false
  local now = self:Active(key)
  if m and was ~= now then
    if now and m.enable then safe(m.enable, m) elseif not now and m.disable then safe(m.disable, m) end
  end
  self:Fire("MODULES")
end

function P:SetForced(key, on)
  local was = self:Active(key)
  self.db.force[key] = on and true or nil
  local now, m = self:Active(key), self.byKey[key]
  if m and was ~= now then
    if now and m.enable then safe(m.enable, m) elseif not now and m.disable then safe(m.disable, m) end
  end
  self:Fire("MODULES")
end

-------------------------------------------------------------------------------
-- Actividad reciente (la portada del Panel la enseña)
-------------------------------------------------------------------------------
function P:Log(icon, text)
  local a = self.db and self.db.activity
  if not a then return end
  table.insert(a, 1, { t = time(), icon = icon, text = text })
  while #a > 60 do table.remove(a) end
  self:Fire("ACTIVITY")
end

-------------------------------------------------------------------------------
-- Grupo
-------------------------------------------------------------------------------
function P:InRaid() return GetNumRaidMembers() > 0 end
function P:InGroup() return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0 end
function P:GroupSize() local n = GetNumRaidMembers(); if n > 0 then return n end return GetNumPartyMembers() + 1 end

function P:Units()
  local t = {}
  local n = GetNumRaidMembers()
  if n > 0 then for i = 1, n do t[#t + 1] = "raid" .. i end
  else
    t[1] = "player"
    for i = 1, GetNumPartyMembers() do t[#t + 1] = "party" .. i end
  end
  return t
end

--- Recorre el grupo: fn(unit, name, class, subgroup, online, rank)
function P:ForGroup(fn)
  local n = GetNumRaidMembers()
  if n > 0 then
    for i = 1, n do
      local name, rank, sub, _, _, class, _, online = GetRaidRosterInfo(i)
      if name then fn("raid" .. i, name, class, sub, online, rank) end
    end
  else
    local _, c = UnitClass("player")
    fn("player", self.player, c, 1, true, IsPartyLeader() and 2 or 0)
    for i = 1, GetNumPartyMembers() do
      local u = "party" .. i
      local nm = UnitName(u)
      if nm then local _, cl = UnitClass(u); fn(u, nm, cl, 1, UnitIsConnected(u), UnitIsPartyLeader(u) and 2 or 0) end
    end
  end
end

function P:UnitByName(name)
  local found
  self:ForGroup(function(u, n) if n == name then found = u end end)
  return found
end

function P:Channel()
  if select(2, IsInInstance()) == "pvp" then return "BATTLEGROUND" end
  if GetNumRaidMembers() > 0 then return "RAID" end
  if GetNumPartyMembers() > 0 then return "PARTY" end
end

function P:IsLeader()
  if GetNumRaidMembers() > 0 then return IsRaidLeader() and true or false end
  return GetNumPartyMembers() == 0 or IsPartyLeader() and true or false
end
function P:IsPromoted()
  if GetNumRaidMembers() > 0 then return (IsRaidLeader() or IsRaidOfficer()) and true or false end
  return GetNumPartyMembers() == 0 or IsPartyLeader() and true or false
end

function P:ClassHex(class)
  local c = class and RAID_CLASS_COLORS[class]
  if c then return ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) end
  return "|cffffffff"
end
function P:ColorName(name, class)
  if not class then
    local u = self:UnitByName(name)
    if u then class = select(2, UnitClass(u)) end
  end
  return self:ClassHex(class) .. (name or "?") .. "|r"
end

--- Id de PNJ a partir del GUID (3.3.5a: 0xF13000xxxx...).
function P.NpcID(guid)
  if not guid then return end
  local kind = tonumber(guid:sub(5, 5), 16)
  if not kind or (kind % 8) ~= 3 and (kind % 8) ~= 5 then return end
  return tonumber(guid:sub(9, 12), 16)
end

--- Quita colores y texturas para el chat.
function P.Plain(msg) return ((msg or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end

--- Manda al chat. chan: "RAID_WARNING" (cae a RAID si no puede), "RAID", "PARTY", "GROUP", "SAY", "YELL", "GUILD", "SELF", "WHISPER:Nombre"
function P:Say(msg, chan)
  if not msg or msg == "" then return end
  chan = chan or "GROUP"
  if chan == "NONE" then return end
  if chan == "SELF" then self:Print(msg) return end
  local target
  if chan:find("^WHISPER:") then target = chan:sub(9); chan = "WHISPER" end
  if chan == "RAID_WARNING" then
    if not (GetNumRaidMembers() > 0 and self:IsPromoted()) then chan = "GROUP" end
  end
  if chan == "GROUP" or chan == "RAID" and GetNumRaidMembers() == 0 then chan = self:Channel() end
  if not chan then self:Print(msg) return end
  -- los enlaces de objeto se mantienen, el resto se limpia
  local clean = msg:gsub("|T.-|t", "")
  SendChatMessage(clean, chan, nil, target)
end

-------------------------------------------------------------------------------
-- Mensajes entre addons: "tipo\tid\tparte\ttotal\tdatos" en trozos de 220
-------------------------------------------------------------------------------
P.comm = {}
local queue, sending = {}, false
local function pump()
  local m = table.remove(queue, 1)
  if not m then sending = false return end
  SendAddonMessage(P.PREFIX, m[1], m[2], m[3])
  P:After(0.08, pump)
end
local msgId = 0
function P:Send(kind, payload, chan, target)
  chan = chan or self:Channel()
  if not chan then return false end
  msgId = (msgId % 999) + 1
  payload = payload or ""
  local size = 220
  local total = math.max(1, math.ceil(#payload / size))
  for i = 1, total do
    queue[#queue + 1] = { kind .. "\t" .. msgId .. "\t" .. i .. "\t" .. total .. "\t" .. payload:sub((i - 1) * size + 1, i * size), chan, target }
  end
  if not sending then sending = true; pump() end
  return true
end
local partial = {}
P:On("CHAT_MSG_ADDON", function(prefix, msg, chan, sender)
  if prefix ~= P.PREFIX then return end
  local kind, id, i, total, data = msg:match("^([^\t]+)\t(%d+)\t(%d+)\t(%d+)\t(.*)$")
  if not kind then return end
  i, total = tonumber(i), tonumber(total)
  local key = sender .. ":" .. id
  local p = partial[key] or { n = 0 }
  partial[key] = p
  if not p[i] then p[i] = data; p.n = p.n + 1 end
  if p.n < total then return end
  partial[key] = nil
  local fn = P.comm[kind]
  if fn then safe(fn, table.concat(p, "", 1, total), sender, chan) end
end)

--- Serializa una lista de campos (sin tabuladores ni saltos dentro).
function P.Pack(...)
  local t = {}
  for i = 1, select("#", ...) do t[i] = tostring((select(i, ...)) or ""):gsub("[\t\n|]", " ") end
  return table.concat(t, "\31")
end
function P.Unpack(s)
  local t = {}
  for f in (s .. "\31"):gmatch("(.-)\31") do t[#t + 1] = f end
  return unpack(t)
end

-------------------------------------------------------------------------------
-- Órdenes /prt
-------------------------------------------------------------------------------
P.slash = {}
--- Registra una orden: P:Slash({"botin","loot"}, "descripción", fn(resto))
function P:Slash(words, desc, fn)
  for _, w in ipairs(words) do self.slash[w] = fn end
  self.slashHelp = self.slashHelp or {}
  table.insert(self.slashHelp, { words[1], desc })
end

SLASH_PATHWATCHRT1 = "/prt"
SLASH_PATHWATCHRT2 = "/pathwatch"
SLASH_PATHWATCHRT3 = "/pathwatchrt"
SlashCmdList.PATHWATCHRT = function(msg)
  msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = msg:match("^(%S+)%s*(.*)$")
  cmd = cmd and cmd:lower()
  if not cmd then if P.Hub then P.Hub:Toggle() end return end
  if cmd == "ayuda" or cmd == "help" then
    P:Print("órdenes:")
    for _, h in ipairs(P.slashHelp or {}) do DEFAULT_CHAT_FRAME:AddMessage("  |cff40dcc8/prt " .. h[1] .. "|r  " .. h[2]) end
    return
  end
  local fn = P.slash[cmd]
  if fn then fn(rest) return end
  if P.byKey[cmd] and P.Hub then P.Hub:Open(cmd) return end
  P:Print("orden desconocida: " .. cmd .. ". Escribe /prt ayuda.")
end

BINDING_HEADER_PATHWATCHRT = "Pathwatch Raid Tools"
BINDING_NAME_PATHWATCHRT_TOGGLE = "Abrir o cerrar el Panel de control"
BINDING_NAME_PATHWATCHRT_RAIDMENU = "Mostrar u ocultar el menú de banda"
BINDING_NAME_PATHWATCHRT_WRTNOTE = "Mostrar u ocultar la nota de banda en pantalla"
