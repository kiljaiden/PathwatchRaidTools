--[[ Pathwatch Raid Tools - Core/Jefes.lua
     Detección de combates con jefes para todos los módulos:
       P:Fire("BOSS_PULL", nombre, idPNJ)   P:Fire("BOSS_KILL", nombre, encuentro)   P:Fire("BOSS_WIPE", nombre)
     Usa los avisos de DBM si está cargado (funciona en cualquier idioma y con los jefes que mueren por grito)
     y, sin DBM, el registro de combate por id de PNJ. ]]
local _, ns = ...
local P = ns.P
local D = P.Data

local J = { lastKill = 0, lastKillName = nil, inBoss = false, dead = {} }
P.Bosses = J

local function Kill(name, enc)
  local now = GetTime()
  if now - J.lastKill < 45 and (J.lastKillName == name or not name) then return end
  J.lastKill, J.lastKillName = now, name
  J.inBoss = false
  P:Fire("BOSS_KILL", name or "Jefe", enc)
end

-- DBM
local function DBMName(mod)
  if not mod then return end
  local loc = mod.localization and mod.localization.general and mod.localization.general.name
  return loc or mod.combatInfo and mod.combatInfo.name or mod.id
end
P:OnLogin(function()
  if not (DBM and DBM.RegisterCallback) then return end
  J.dbm = true
  DBM:RegisterCallback("DBM_Pull", function(_, mod)
    J.inBoss = true; J.pullName = DBMName(mod)
    local cid = mod and (tonumber(mod.creatureId) or (mod.combatInfo and tonumber(mod.combatInfo.mob)))
    P:Fire("BOSS_PULL", J.pullName, cid)
  end)
  DBM:RegisterCallback("DBM_Kill", function(_, mod) Kill(DBMName(mod)) end)
  DBM:RegisterCallback("DBM_Wipe", function(_, mod) J.inBoss = false; P:Fire("BOSS_WIPE", DBMName(mod)) end)
  -- temporizador de pull de DBM (para «Quién tiró»)
  DBM:RegisterCallback("DBM_TimerStart", function(_, id, msg, timer)
    if type(id) == "string" and (id:lower():find("pull") or (type(msg) == "string" and (msg:lower():find("pull") or msg:find(DBM_CORE_TIMER_PULL or "\1")))) then
      J.pullTimerEnd = GetTime() + (tonumber(timer) or 0)
      P:Fire("PULL_TIMER", tonumber(timer) or 0)
    end
    P:Fire("DBM_TIMER", id, msg, tonumber(timer) or 0)
  end)
end)

-- Registro de combate: muertes de jefes por id (respaldo y encuentros de varios PNJ)
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, _, _, dstGUID, dstName)
  if sub ~= "UNIT_DIED" then return end
  local npc = P.NpcID(dstGUID)
  local enc = npc and D.NPC[npc]
  if not enc then return end
  J.dead[enc.id] = J.dead[enc.id] or {}
  J.dead[enc.id][npc] = true
  local n = 0
  for _ in pairs(J.dead[enc.id]) do n = n + 1 end
  if n >= enc.need then
    J.dead[enc.id] = nil
    -- con DBM se espera un momento: su aviso trae el nombre bueno
    if J.dbm then P:After(2, function() Kill(enc.name or dstName, enc) end) else Kill(enc.name or dstName, enc) end
  end
end)

-- sin DBM: combate con un jefe = alguien de la banda pega o recibe de un PNJ de la lista
local HIT = { SWING_DAMAGE = true, RANGE_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, SPELL_CAST_SUCCESS = true, SPELL_AURA_APPLIED = true, SWING_MISSED = true, SPELL_MISSED = true }
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags)
  if J.dbm or J.inBoss or not HIT[sub] then return end
  local npc, other, uname = P.NpcID(srcGUID), dstFlags, srcName
  if not (npc and D.NPC[npc]) then npc, other, uname = P.NpcID(dstGUID), srcFlags, dstName end
  local enc = npc and D.NPC[npc]
  if not enc or bit.band(other or 0, 0x7) == 0 then return end
  local name = enc.name or (D.RAID_NPC and D.RAID_NPC[npc] and D.RAID_NPC[npc][2]) or uname
  if GetTime() - J.lastKill < 30 and J.lastKillName == name then return end
  J.inBoss = true; J.pullName = name
  P:Fire("BOSS_PULL", name, npc)
end)
P:On("PLAYER_REGEN_ENABLED", function()
  if not J.dbm and J.inBoss then J.inBoss = false; P:Fire("BOSS_WIPE", J.pullName) end
  wipe(J.dead)
end)

--- Información de la instancia actual: nombre, tipo, tamaño y si es heroica.
function P:InstanceInfo()
  local name, kind, diff, _, maxPlayers, dyn, isDyn = GetInstanceInfo()
  local heroic = false
  if kind == "raid" then
    if isDyn then heroic = dyn == 1 else heroic = diff == 3 or diff == 4 end
    maxPlayers = (maxPlayers and maxPlayers > 0) and maxPlayers or ((diff == 2 or diff == 4) and 25 or 10)
  elseif kind == "party" then
    heroic = diff == 2
  else
    -- fuera de instancias GetInstanceInfo da el continente y 0 jugadores
    return GetRealZoneText(), "none", nil, false
  end
  if not maxPlayers or maxPlayers <= 0 then maxPlayers = nil end
  return name, kind, maxPlayers, heroic
end
