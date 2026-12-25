--[[ Pathwatch Raid Tools - Core/Papeles.lua
     Lo que sabemos de cada jugador del grupo (ideas de Nova Raid Companion, código propio):
       · P.Info[nombre] = { talents = {a,b,c}, tree, ilvl, noEnchant = {ranuras}, noGems, dura, resist = {}, weapon,
                            meta, ammo, version, src = "addon" | "inspect", t }
       · los que llevan Pathwatch mandan sus datos solos (durabilidad, resistencias, encantamientos temporales,
         gema meta, munición: lo que no se puede inspeccionar); al resto se les inspecciona en cola, sin molestar
         (nunca en combate ni con tu ventana de inspección abierta);
       · P:Role(nombre, unidad) -> "T" | "H" | "D" (manual, tanque principal, papel de buscar grupo, talentos, aura);
       · /prt versiones: quién lleva Pathwatch y qué versión. ]]
local _, ns = ...
local P = ns.P
local D = P.Data

P.Info = {}
local Info = P.Info
local function info(name) local i = Info[name]; if not i then i = {}; Info[name] = i end; return i end
P.GetInfo = info

P.DEFAULTS.roles = {}       -- papeles puestos a mano: nombre -> "T" | "H" | "D"

-------------------------------------------------------------------------------
-- Equipo: nivel medio, encantamientos y gemas que faltan (sirve para ti y para inspeccionados)
-------------------------------------------------------------------------------
local function linkParts(link)
  local id, ench, g1, g2, g3, g4 = link:match("item:(%d+):(%-?%d*):(%-?%d*):(%-?%d*):(%-?%d*):(%-?%d*)")
  return tonumber(id), tonumber(ench) or 0, { tonumber(g1) or 0, tonumber(g2) or 0, tonumber(g3) or 0, tonumber(g4) or 0 }
end

function P:GearInfo(unit, class)
  local total, n, missing, sockets, gems, ok = 0, 0, {}, 0, 0, true
  local mh = GetInventoryItemLink(unit, 16)
  local mhLoc = mh and select(9, GetItemInfo(mh))
  for slot = 1, 18 do
    if slot ~= 4 then
      local link = GetInventoryItemLink(unit, slot)
      if link then
        local _, _, _, ilvl, _, _, _, _, loc = GetItemInfo(link)
        if not ilvl then ok = false else
          total = total + ilvl; n = n + 1
          if slot == 16 and loc == "INVTYPE_2HWEAPON" and not GetInventoryItemLink(unit, 17) and class ~= "WARRIOR" then total = total + ilvl; n = n + 1 end
        end
        local _, ench, g = linkParts(link)
        local want = false
        for _, s in ipairs(D.ENCHANT_SLOTS) do if s == slot then want = true end end
        if slot == 17 and (loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND" or loc == "INVTYPE_SHIELD") then want = true end
        if slot == 18 and class == "HUNTER" then want = true end
        if want and ench == 0 then missing[#missing + 1] = slot end
        if GetItemStats then
          local st = GetItemStats(link)
          if st then
            local s = 0
            for k, v in pairs(st) do if k:find("EMPTY_SOCKET_") then s = s + v end end
            local filled = 0
            for _, gid in ipairs(g) do if gid ~= 0 then filled = filled + 1 end end
            sockets = sockets + s; gems = gems + math.min(filled, s)
          end
        end
      elseif slot == 16 then missing[#missing + 1] = 16 end
    end
  end
  if mhLoc == "INVTYPE_2HWEAPON" then for i = #missing, 1, -1 do if missing[i] == 17 then table.remove(missing, i) end end end
  return n > 0 and math.floor(total / n + 0.5) or nil, missing, math.max(0, sockets - gems), ok
end

-------------------------------------------------------------------------------
-- Mis datos (lo que solo yo puedo saber)
-------------------------------------------------------------------------------
local scan = CreateFrame("GameTooltip", "PathwatchRTScanTip", UIParent, "GameTooltipTemplate")
local function MetaActive()
  local link = GetInventoryItemLink("player", 1)
  if not link then return true end
  scan:SetOwner(UIParent, "ANCHOR_NONE"); scan:SetInventoryItem("player", 1)
  local meta = false
  for i = 2, scan:NumLines() do
    local fs = _G["PathwatchRTScanTipTextLeft" .. i]
    local t = fs and fs:GetText()
    if t then
      -- la gema meta inactiva se pinta en gris y dice «Requiere...»
      local r, g, b = fs:GetTextColor()
      if t:find("Requiere") or t:find("Requires") then
        local _, _, gems = linkParts(link)
        if gems[1] ~= 0 and r < 0.6 and g < 0.6 and b < 0.6 then scan:Hide(); return false end
      end
    end
  end
  scan:Hide()
  return true
end

function P:MyInfo()
  local _, class = UnitClass("player")
  local i = info(P.player)
  local pts = {}
  local best, bestN = 1, -1
  for t = 1, 3 do
    local _, _, spent = GetTalentTabInfo(t)
    pts[t] = spent or 0
    if pts[t] > bestN then best, bestN = t, pts[t] end
  end
  i.talents, i.tree = pts, best
  i.ilvl, i.noEnchant, i.noGems = P:GearInfo("player", class)
  -- durabilidad: la peor pieza y la media
  local worst, sum, cnt = 1, 0, 0
  for slot = 1, 18 do
    local cur, max = GetInventoryItemDurability(slot)
    if cur and max and max > 0 then local f = cur / max; worst = math.min(worst, f); sum = sum + f; cnt = cnt + 1 end
  end
  i.dura = math.floor(worst * 100 + 0.5); i.duraAvg = cnt > 0 and math.floor(sum / cnt * 100 + 0.5) or 100
  i.resist = {}
  for _, r in ipairs(D.RESIST) do local _, total = UnitResistance("player", r[1]); i.resist[r[1]] = total or 0 end
  local hasMH, _, _, hasOH = GetWeaponEnchantInfo()
  i.weapon = (hasMH and 1 or 0) + (hasOH and 2 or 0)
  i.meta = MetaActive()
  if class == "HUNTER" then
    local ammo = GetInventoryItemCount("player", 0)
    i.ammo = ammo or 0
  else i.ammo = nil end
  i.version, i.src, i.t = P.version, "addon", time()
  i.class = class
  return i
end

local function Pack(i)
  local r = {}
  for _, x in ipairs(D.RESIST) do r[#r + 1] = i.resist and i.resist[x[1]] or 0 end
  return P.Pack(P.version, table.concat(i.talents or {}, "/"), i.tree or 0, i.ilvl or 0, table.concat(i.noEnchant or {}, "/"), i.noGems or 0,
    i.dura or 100, i.duraAvg or 100, table.concat(r, "/"), i.weapon or 0, i.meta and 1 or 0, i.ammo or -1, P:MyRole() or "")
end

local lastSent = 0
function P:ShareInfo(force)
  if not P:InGroup() then return end
  if not force and GetTime() - lastSent < 15 then return end
  lastSent = GetTime()
  P:Send("ST", Pack(P:MyInfo()))
end
P.comm.ST = function(data, sender)
  local ver, tal, tree, ilvl, noEnch, noGems, dura, duraAvg, res, weapon, meta, ammo, role = P.Unpack(data)
  local i = info(sender)
  i.version = ver
  local t = {}
  for v in (tal or ""):gmatch("%d+") do t[#t + 1] = tonumber(v) end
  i.talents = #t == 3 and t or i.talents
  i.tree = tonumber(tree) ~= 0 and tonumber(tree) or i.tree
  i.ilvl = tonumber(ilvl) ~= 0 and tonumber(ilvl) or i.ilvl
  i.noEnchant = {}
  for v in (noEnch or ""):gmatch("%d+") do i.noEnchant[#i.noEnchant + 1] = tonumber(v) end
  i.noGems = tonumber(noGems) or 0
  i.dura, i.duraAvg = tonumber(dura), tonumber(duraAvg)
  i.resist = {}
  local k = 1
  for v in (res or ""):gmatch("%d+") do local x = D.RESIST[k]; if x then i.resist[x[1]] = tonumber(v) end; k = k + 1 end
  i.weapon = tonumber(weapon) or 0
  i.meta = meta == "1"
  i.ammo = tonumber(ammo); if i.ammo and i.ammo < 0 then i.ammo = nil end
  i.selfRole = role ~= "" and role or nil
  i.src, i.t = "addon", time()
  P:Fire("INFO", sender)
end
-- el líder puede pedirlos todos (al abrir el estado de la banda o en el pase de lista)
P.comm.SQ = function(_, sender) if sender ~= P.player then P:After(math.random() * 2, function() P:ShareInfo(true) end) end end
function P:AskInfo() P:Send("SQ", "") end

P:On("READY_CHECK", function() P:ShareInfo(true) end)
P:On("PLAYER_EQUIPMENT_CHANGED", function() P:After(1, function() P:ShareInfo() end) end)
P:On("UPDATE_INVENTORY_DURABILITY", function() P:After(2, function() P:ShareInfo() end) end)
P:On("RAID_ROSTER_UPDATE", function() P:After(4, function() P:ShareInfo() end) end)
P:On("PARTY_MEMBERS_CHANGED", function() P:After(4, function() P:ShareInfo() end) end)
P:OnLogin(function() P:After(6, function() P:MyInfo(); P:ShareInfo(true) end) end)

-------------------------------------------------------------------------------
-- Inspección en cola (para los que no llevan Pathwatch)
-------------------------------------------------------------------------------
local queue, pending = {}, nil
local function wanted(name)
  local i = Info[name]
  if not i then return true end
  if i.src == "addon" and time() - (i.t or 0) < 600 then return false end
  return time() - (i.t or 0) > 300
end
function P:QueueInspect(all)
  wipe(queue)
  P:ForGroup(function(unit, name, _, _, online)
    if online and name ~= P.player and (all or wanted(name)) then queue[#queue + 1] = name end
  end)
end
P:Every(1.6, function()
  if pending and GetTime() - pending.t > 4 then pending = nil end
  if pending or #queue == 0 or InCombatLockdown() then return end
  if InspectFrame and InspectFrame:IsShown() then return end
  local name = table.remove(queue, 1)
  local unit = P:UnitByName(name)
  if not unit or not UnitIsConnected(unit) or not CheckInteractDistance(unit, 1) then return end
  if not CanInspect or CanInspect(unit) then
    pending = { name = name, unit = unit, t = GetTime() }
    NotifyInspect(unit)
  end
end)
P:On("INSPECT_TALENT_READY", function()
  local p = pending
  if not p then return end
  P:After(0.4, function()
    if pending ~= p then return end
    pending = nil
    local unit = P:UnitByName(p.name)
    if not unit or UnitName(unit) ~= p.name then return end
    local _, class = UnitClass(unit)
    local i = info(p.name)
    local pts, best, bestN = {}, 1, -1
    for t = 1, 3 do
      local _, _, spent = GetTalentTabInfo(t, true)
      pts[t] = spent or 0
      if pts[t] > bestN then best, bestN = t, pts[t] end
    end
    if bestN > 0 then i.talents, i.tree = pts, best end
    local ilvl, missing, noGems, complete = P:GearInfo(unit, class)
    if ilvl then i.ilvl, i.noEnchant, i.noGems = ilvl, missing, noGems end
    if i.src ~= "addon" then i.src = "inspect" end
    i.t = time(); i.class = class
    if not complete then table.insert(queue, p.name) end   -- objetos aún sin cargar: otra vuelta luego
    if ClearInspectPlayer and not (InspectFrame and InspectFrame:IsShown()) then ClearInspectPlayer() end
    P:Fire("INFO", p.name)
  end)
end)

-------------------------------------------------------------------------------
-- Papeles
-------------------------------------------------------------------------------
local function HasAny(unit, ids)
  for _, id in ipairs(ids) do
    local n = GetSpellInfo(id)
    if n and UnitAura(unit, n) then return true end
  end
end
function P:Role(name, unit)
  local manual = P.db and P.db.roles[name]
  if manual then return manual end
  unit = unit or P:UnitByName(name)
  if unit then
    if GetPartyAssignment and GetPartyAssignment("MAINTANK", unit) then return "T" end
    if UnitGroupRolesAssigned then
      local tank, heal, dps = UnitGroupRolesAssigned(unit)
      if tank == true then return "T" elseif heal == true then return "H" elseif type(tank) == "string" then
        if tank == "TANK" then return "T" elseif tank == "HEALER" then return "H" end
      end
    end
  end
  local i = Info[name]
  if i and i.selfRole then return i.selfRole end
  local class = (i and i.class) or (unit and select(2, UnitClass(unit)))
  if i and i.tree and class and D.TREE_ROLE[class] then
    local r = D.TREE_ROLE[class][i.tree]
    if r == "D" and (class == "DEATHKNIGHT" or class == "DRUID") and unit and HasAny(unit, D.TANK_AURAS) then return "T" end
    return r
  end
  if unit and HasAny(unit, D.TANK_AURAS) then return "T" end
  return "D"
end
function P:MyRole()
  local manual = P.db and P.db.roles[P.player]
  if manual then return manual end
  local _, class = UnitClass("player")
  local best, bestN = 1, -1
  for t = 1, 3 do local _, _, s = GetTalentTabInfo(t); if (s or 0) > bestN then best, bestN = t, s or 0 end end
  local r = D.TREE_ROLE[class] and D.TREE_ROLE[class][best] or "D"
  if r == "D" and (class == "DEATHKNIGHT" or class == "DRUID") and HasAny("player", D.TANK_AURAS) then r = "T" end
  return r
end

-------------------------------------------------------------------------------
-- Versiones
-------------------------------------------------------------------------------
function P:VersionReport()
  local have, without = {}, {}
  P:ForGroup(function(_, name, class)
    local i = Info[name]
    local v = name == P.player and P.version or (i and i.src == "addon" and i.version)
    if v then have[#have + 1] = P:ColorName(name, class) .. " " .. v else without[#without + 1] = P:ColorName(name, class) end
  end)
  P:Print(("Pathwatch en el grupo (%d): %s"):format(#have, #have > 0 and table.concat(have, ", ") or "nadie"))
  if #without > 0 then P:Print(("Sin Pathwatch (%d): %s"):format(#without, table.concat(without, ", "))) end
end
P:Slash({ "versiones", "versions" }, "quién lleva Pathwatch y qué versión", function()
  P:AskInfo()
  P:Print("preguntando al grupo...")
  P:After(3, function() P:VersionReport() end)
end)
