--[[ Pathwatch Raid Tools - Modules/Planes.lua
     Planes de jefe (ideas de PhenomRaidTools, código propio): por cada jefe, qué jugador ve qué mensaje y cuándo.
     El líder manda los planes a la banda en cada pase de lista (o con /prt sync) y cada cliente los ejecuta solo;
     en el resumen se ve quién los tiene.

     En 3.3.5 sí hay registro de combate, así que además del tiempo vuelven los disparadores que Phenom tuvo que
     quitar en Midnight: vida y energía del jefe, hechizos del registro de combate (con recuento), gritos del jefe
     y temporizadores de DBM, rotaciones (cada vez el siguiente mensaje), aviso de banda, susurro a quien no lleva
     Pathwatch y marcas de banda. Los enfriamientos salen unos segundos antes con cuenta atrás hasta el momento de
     pulsarlos. Plantillas, demo desde el cursor, ensayo a cuatro veces la velocidad, «ver como» un papel o un
     jugador, importar y exportar (también como nota de texto) y registro del último combate. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data
local U = P.Util

local PL = P:Module({
  key = "planes", name = "Planes de jefe", group = "planes", order = 10,
  icon = "Interface\\Icons\\INV_Misc_Book_11",
  desc = "Plan por jefe: quién ve qué mensaje y cuándo. Se manda a la banda en el pase de lista y cada uno lo ve en sus pantallas.",
  defaults = { plans = {}, order = {}, templates = {}, received = {}, useReceived = true, syncOnReady = true, lead = nil,
               log = {}, logPlan = "", acks = {}, sent = {}, viewAs = "", leadOverlay = true, nextOverlay = true },
})
local function mdb() return P.db.planes end

local TRIGGERS = {
  { "time", "En estos segundos" }, { "repeat", "Cada X segundos" }, { "hp", "Vida del jefe al %" }, { "power", "Energía del jefe al %" },
  { "spell", "Hechizo del registro de combate" }, { "yell", "Grito del jefe" }, { "dbm", "Temporizador de DBM" },
}
local EVENTS = {
  { "SPELL_CAST_START", "Empieza a lanzar" }, { "SPELL_CAST_SUCCESS", "Lanzado" }, { "SPELL_AURA_APPLIED", "Aura aplicada" },
  { "SPELL_AURA_REMOVED", "Aura quitada" }, { "SPELL_DAMAGE", "Daño del hechizo" }, { "SPELL_SUMMON", "Invoca" }, { "UNIT_DIED", "Muere un PNJ (id)" },
}
local MSGKINDS = { { "text", "Texto" }, { "cd", "Enfriamiento" }, { "tpl", "Plantilla" } }
local DESTS = { { "auto", "Automático" }, { "msg", "Mensajes" }, { "heal", "CD de sanación" }, { "util", "CD de utilidad" } }
local DIFFS = { "10N", "25N", "10H", "25H" }

-------------------------------------------------------------------------------
-- Utilidades del plan
-------------------------------------------------------------------------------
local function NewId() return P.player .. "-" .. time() .. "-" .. math.random(1000, 9999) end
local function Plan(id) return mdb().plans[id] end
local function DiffKey()
  local _, kind, size, heroic = P:InstanceInfo()
  if kind ~= "raid" then return nil end
  return (size or 10) .. (heroic and "H" or "N")
end
local function DiffOK(item)
  if not item.diffs then return true end
  local k = DiffKey()
  if not k then return true end
  return item.diffs[k] and true or false
end
local function Template(name) for _, t in ipairs(mdb().templates) do if t.name == name then return t.text end end end

--- Momentos (segundos tras el pull) de un disparador de tiempo
local function Times(tr)
  if tr.kind == "time" then return U.ParseTimes(tr.times)
  elseif tr.kind == "repeat" then
    local t, every, from, to = {}, math.max(3, tonumber(tr.every) or 30), U.ParseTime(tr.from) or 0, U.ParseTime(tr.to) or 900
    local x = from
    while x <= to and #t < 200 do t[#t + 1] = x; x = x + every end
    return t
  end
  return {}
end
PL.Times = Times

--- ¿Este mensaje es para este jugador?
local function IsFor(msg, name, unit, class, group, role)
  local tg = msg.targets or { all = true }
  if tg.all then return true end
  if tg.players and tg.players[name] then return true end
  if tg.roles and role and tg.roles[role] then return true end
  if tg.classes and class and tg.classes[class] then return true end
  if tg.groups and group and tg.groups[group] then return true end
  return false
end
local function Me()
  local name, class, group, role = P.player, select(2, UnitClass("player")), 1, P:MyRole()
  P:ForGroup(function(_, n, _, sub) if n == P.player then group = sub end end)
  -- «Ver como»: la vista previa enseña lo que recibe un papel o un jugador
  local va = mdb().viewAs or ""
  if PL.previewing and va ~= "" then
    if va:find("^role:") then role = va:sub(6); name = "?" ; class = nil; group = nil
    elseif va:find("^class:") then class = va:sub(7); name = "?"; role = nil; group = nil
    else name = va; local u = P:UnitByName(va); class = u and select(2, UnitClass(u)); role = P:Role(va, u)
      P:ForGroup(function(_, n, _, sub) if n == va then group = sub end end) end
  end
  return name, class, group, role
end
local function TargetNames(msg)
  local list = {}
  P:ForGroup(function(unit, name, class, sub) if IsFor(msg, name, unit, class, sub, P:Role(name, unit)) then list[#list + 1] = name end end)
  return list
end
local function TargetsText(msg)
  local tg = msg.targets or { all = true }
  if tg.all then return "todos" end
  local t = {}
  for r in pairs(tg.roles or {}) do t[#t + 1] = D.ROLE_NAMES[r] end
  for c in pairs(tg.classes or {}) do t[#t + 1] = LOCALIZED_CLASS_NAMES_MALE[c] or c end
  for g in pairs(tg.groups or {}) do t[#t + 1] = "grupo " .. g end
  for n in pairs(tg.players or {}) do t[#t + 1] = n end
  return #t > 0 and table.concat(t, ", ") or "nadie"
end
PL.TargetsText = TargetsText

local function MsgText(msg)
  if msg.kind == "tpl" then return Template(msg.tpl) or ("(plantilla " .. tostring(msg.tpl) .. ")") end
  if msg.kind == "cd" then
    if msg.text and msg.text ~= "" then return msg.text end
    return (msg.spell and GetSpellInfo(msg.spell)) or "Enfriamiento"
  end
  return msg.text or ""
end
local function MsgIcon(msg)
  if msg.spell then local _, _, ic = GetSpellInfo(msg.spell); if ic then return ic end end
  if msg.kind == "cd" then return "Interface\\Icons\\INV_Misc_PocketWatch_01" end
end
local function MsgDest(msg)
  if msg.dest and msg.dest ~= "auto" then return msg.dest end
  if msg.kind == "cd" and msg.spell then
    local info = D.CD[D.CD_ALIAS[msg.spell] or msg.spell]
    return info and D.CD_OVERLAY[info[4]] or "util"
  end
  return "msg"
end

-------------------------------------------------------------------------------
-- Motor
-------------------------------------------------------------------------------
local run          -- combate en marcha: { plans, t0, fired, counts, rot, demo, speed, from, mute, npcs }
local ticker
PL.log = {}

local function Elapsed()
  if not run then return 0 end
  return (GetTime() - run.t0) * (run.speed or 1) + (run.from or 0)
end
PL.Elapsed = Elapsed

local function Runnable()
  local list = {}
  for _, id in ipairs(mdb().order) do local p = Plan(id); if p and p.enabled then list[#list + 1] = p end end
  if mdb().useReceived then
    for id, p in pairs(mdb().received) do if p.enabled ~= false and not Plan(id) then list[#list + 1] = p end end
  end
  return list
end

local function Log(t, text) table.insert(PL.log, { U.MMSS(t), text }) end

--- Dispara una asignación. at: hora (GetTime) en que hay que actuar; ctx: { target, source }
local function Fire(plan, item, at, ctx)
  ctx = ctx or {}
  local msgs = item.msgs or {}
  if #msgs == 0 then return end
  local pick = msgs
  if item.rotate then
    run.rot[item.id] = ((run.rot[item.id] or 0) % #msgs) + 1
    pick = { msgs[run.rot[item.id]] }
  end
  local name, class, group, role = Me()
  local me = UnitName("player")
  for _, msg in ipairs(pick) do
    local text = MsgText(msg):gsub("{nombre}", me):gsub("{objetivo}", ctx.target or ""):gsub("{origen}", ctx.source or "")
      :gsub("{tiempo}", U.MMSS(Elapsed()))
    local summary = TargetsText(msg)
    Log(Elapsed(), ("%s · %s » %s"):format(item.label ~= "" and item.label or "", P.Plain(text), summary))
    if IsFor(msg, name, nil, class, group, role) then
      local dest = MsgDest(msg)
      local it = { text = text, icon = MsgIcon(msg), duration = (tonumber(msg.duration) or 5) / (run.speed or 1), color = msg.color,
                   sound = (run.mute and false) or (msg.sound ~= nil and msg.sound ~= "" and msg.sound) or nil }
      if msg.kind == "cd" then it.at = at; it.pre = tonumber(msg.pre) or P.db.pantallas.preEarly or 5 end
      P.Overlay:Push(dest, it)
    end
    -- lo que hace el líder (solo en combate de verdad y con su propio plan)
    if not run.demo and P:IsPromoted() and plan.owner == P.player then
      local names = TargetNames(msg)
      if item.rw and #names > 0 then
        local who = (msg.targets or {}).all and "" or (" (" .. table.concat(names, ", ") .. ")")
        P:Say(P.Plain(text) .. who, "RAID_WARNING")
      end
      if item.whisper then
        for _, n in ipairs(names) do
          local i = P.Info[n]
          if n ~= P.player and not (i and i.src == "addon") then SendChatMessage("Pathwatch > " .. P.Plain(text), "WHISPER", nil, n) end
        end
      end
      if item.mark and tonumber(item.mark) and #names > 0 then
        local u = P:UnitByName(names[1]); if u then SetRaidTarget(u, tonumber(item.mark)) end
      end
    end
  end
end

-- Lista «lo próximo»: asignaciones de tiempo que aún no han salido
local function Upcoming(forMe, max)
  local out = {}
  if not run then return out end
  local el = Elapsed()
  local name, class, group, role = Me()
  for _, plan in ipairs(run.plans) do
    for _, item in ipairs(plan.items or {}) do
      if DiffOK(item) and (item.trigger.kind == "time" or item.trigger.kind == "repeat") then
        for _, t in ipairs(Times(item.trigger)) do
          if t >= el then
            for _, msg in ipairs(item.msgs or {}) do
              if not forMe or IsFor(msg, name, nil, class, group, role) then
                out[#out + 1] = { t = t, text = MsgText(msg), icon = MsgIcon(msg), who = TargetsText(msg) }
              end
            end
            break
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.t < b.t end)
  while #out > (max or 4) do table.remove(out) end
  return out
end
PL.Upcoming = Upcoming

local function Overlays()
  if not run then return end
  local el = Elapsed()
  if mdb().nextOverlay then
    local lines = {}
    for _, u in ipairs(Upcoming(true, 4)) do lines[#lines + 1] = { P.Overlay.Format(u.text), UI.Clock(u.t - el), icon = u.icon } end
    P.Overlay:SetList("next", lines)
  end
  if mdb().leadOverlay and (P:IsPromoted() or run.demo or mdb().lead) then
    local names = {}
    for _, p in ipairs(run.plans) do names[#names + 1] = p.name end
    local lines = { { "|cff40dcc8" .. table.concat(names, " · ") .. "|r", U.MMSS(el) } }
    for _, u in ipairs(Upcoming(false, 4)) do lines[#lines + 1] = { P.Overlay.Format(u.text) .. " |cff8c99a8(" .. u.who .. ")|r", UI.Clock(u.t - el), icon = u.icon } end
    P.Overlay:SetList("lead", lines)
  end
end

local function Tick()
  if not run then return end
  local el = Elapsed()
  for _, plan in ipairs(run.plans) do
    for _, item in ipairs(plan.items or {}) do
      local tr = item.trigger or {}
      if DiffOK(item) and (tr.kind == "time" or tr.kind == "repeat") then
        local lead = 0
        for _, msg in ipairs(item.msgs or {}) do if msg.kind == "cd" then lead = math.max(lead, tonumber(msg.pre) or P.db.pantallas.preEarly or 5) end end
        for k, t in ipairs(Times(tr)) do
          local key = item.id .. "@" .. k
          if not run.fired[key] and el >= t - lead and el < t + 3 then
            run.fired[key] = true
            Fire(plan, item, run.t0 + (t - (run.from or 0)) / (run.speed or 1))
          elseif not run.fired[key] and el >= t + 3 then run.fired[key] = true end
        end
      elseif DiffOK(item) and (tr.kind == "hp" or tr.kind == "power") and not run.demo and not run.fired[item.id] then
        local want = tonumber(tr.value) or 50
        for _, u in ipairs({ "boss1", "boss2", "boss3", "boss4", "target", "focus", "targettarget" }) do
          if UnitExists(u) then
            local npc = P.NpcID(UnitGUID(u))
            local match = npc and ((tonumber(tr.npc) and npc == tonumber(tr.npc)) or (not tonumber(tr.npc) and run.npcs[npc]))
            if match then
              local pct
              if tr.kind == "hp" then pct = UnitHealth(u) / math.max(1, UnitHealthMax(u)) * 100 else pct = UnitPower(u) / math.max(1, UnitPowerMax(u)) * 100 end
              if (tr.kind == "hp" and pct <= want) or (tr.kind == "power" and pct >= want) then
                run.fired[item.id] = true
                local delay = tonumber(tr.delay) or 0
                if delay > 0 then P:After(delay, function() if run then Fire(plan, item, GetTime()) end end) else Fire(plan, item, GetTime()) end
                break
              end
            end
          end
        end
      end
    end
  end
  Overlays()
  if run.demo and el > (run.stopAt or 600) then PL:Stop() end
end

function PL:Start(plans, opts)
  opts = opts or {}
  if run then self:Stop(true) end
  if #plans == 0 then return end
  run = { plans = plans, t0 = GetTime() - (opts.offset or 0), fired = {}, counts = {}, rot = {}, demo = opts.demo, speed = opts.speed or 1,
          from = opts.from or 0, mute = opts.mute, npcs = {}, stopAt = opts.untilT }
  for _, p in ipairs(plans) do for _, n in ipairs(p.npcs or {}) do run.npcs[n] = true end end
  wipe(PL.log)
  local names = {}
  for _, p in ipairs(plans) do names[#names + 1] = p.name end
  if not opts.demo then P:Log("Interface\\Icons\\INV_Misc_Book_11", "Plan en marcha: " .. table.concat(names, ", ")) end
  ticker = ticker or P:Every(0.1, Tick)
  P:Fire("PLAN_START")
end
function PL:Stop(quiet)
  if not run then return end
  if not run.demo then
    local names = {}
    for _, p in ipairs(run.plans) do names[#names + 1] = p.name end
    mdb().log = U.Copy(PL.log); mdb().logPlan = table.concat(names, ", ") .. " · " .. date("%d/%m %H:%M")
  end
  if not run.demo then PL.lastStop = GetTime() end
  run = nil
  PL.previewing = nil
  P.Overlay:Clear("next"); P.Overlay:Clear("lead")
  P:Fire("PLAN_STOP")
end
function PL:Running() return run end

-- ¿Qué planes tocan para este PNJ?
local function PlansFor(npc, name)
  local out = {}
  for _, p in ipairs(Runnable()) do
    local ok = false
    for _, n in ipairs(p.npcs or {}) do if n == npc then ok = true end end
    if not ok and name and p.boss == name then ok = true end
    if ok then out[#out + 1] = p end
  end
  return out
end

P:Listen("BOSS_PULL", function(name, cid)
  if not P:Active("planes") then return end
  if run and not run.demo and GetTime() - run.t0 < 5 then return end
  local plans = PlansFor(cid, name)
  if #plans > 0 then PL:Start(plans) end
end)
P:Listen("BOSS_KILL", function() if run and not run.demo then PL:Stop() end end)
P:Listen("BOSS_WIPE", function() if run and not run.demo then PL:Stop() end end)
P:On("PLAYER_REGEN_ENABLED", function()
  if not run or run.demo then return end
  P:After(3, function()
    if not run or run.demo then return end
    local any = UnitAffectingCombat("player")
    P:ForGroup(function(u) if UnitAffectingCombat(u) then any = true end end)
    if not any then PL:Stop() end
  end)
end)

-- registro de combate: arranque sin DBM y disparadores de hechizo
local function CountOK(spec, n)
  spec = tostring(spec or ""):lower()
  if spec == "" or spec == "todas" or spec == "todos" then return true end
  local every = spec:match("cada%s*(%d+)")
  if every then return n % tonumber(every) == 0 end
  local from = spec:match("^(%d+)%+$")
  if from then return n >= tonumber(from) end
  for x in spec:gmatch("%d+") do if tonumber(x) == n then return true end end
  return false
end
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, _, spellId)
  if not P:Active("planes") then return end
  if not run then
    if not InCombatLockdown() or GetTime() - (PL.lastStop or 0) < 20 then return end
    local npc = P.NpcID(srcGUID) or P.NpcID(dstGUID)
    if not npc then return end
    local plans = PlansFor(npc)
    if #plans > 0 then PL:Start(plans) end
    return
  end
  if run.demo then return end
  for _, plan in ipairs(run.plans) do
    for _, item in ipairs(plan.items or {}) do
      local tr = item.trigger or {}
      if tr.kind == "spell" and DiffOK(item) and tr.event == sub then
        local ok
        if sub == "UNIT_DIED" then ok = P.NpcID(dstGUID) == tonumber(tr.spell)
        else ok = spellId == tonumber(tr.spell) end
        if ok then
          run.counts[item.id] = (run.counts[item.id] or 0) + 1
          if CountOK(tr.count, run.counts[item.id]) then
            local ctx = { target = dstName, source = srcName }
            local delay = tonumber(tr.delay) or 0
            if delay > 0 then P:After(delay, function() if run then Fire(plan, item, GetTime(), ctx) end end) else Fire(plan, item, GetTime(), ctx) end
          end
        end
      end
    end
  end
end)
P:On("CHAT_MSG_MONSTER_YELL", function(msg)
  if not run or run.demo then return end
  for _, plan in ipairs(run.plans) do
    for _, item in ipairs(plan.items or {}) do
      local tr = item.trigger or {}
      if tr.kind == "yell" and DiffOK(item) and tr.text and tr.text ~= "" and msg:lower():find(tr.text:lower(), 1, true) then
        local delay = tonumber(tr.delay) or 0
        P:After(delay, function() if run then Fire(plan, item, GetTime()) end end)
      end
    end
  end
end)
P:Listen("DBM_TIMER", function(_, msg, timer)
  if not run or run.demo or type(msg) ~= "string" then return end
  for _, plan in ipairs(run.plans) do
    for _, item in ipairs(plan.items or {}) do
      local tr = item.trigger or {}
      if tr.kind == "dbm" and DiffOK(item) and tr.text and tr.text ~= "" and msg:lower():find(tr.text:lower(), 1, true) then
        local before = tonumber(tr.before) or 5
        local wait = math.max(0, (timer or 0) - before)
        local at = GetTime() + (timer or 0)
        P:After(wait, function() if run then Fire(plan, item, at) end end)
      end
    end
  end
end)

--- Demo desde el cursor (ensayo: 4 veces más rápido y sin sonidos)
function PL:Demo(plan, from, rehearsal)
  if run and not run.demo then P:Print("hay un plan en marcha: la demo puede empezar después del combate.") return end
  PL.previewing = true
  local last = 0
  for _, item in ipairs(plan.items or {}) do for _, t in ipairs(Times(item.trigger or {})) do last = math.max(last, t) end end
  self:Start({ plan }, { demo = true, from = from or 0, speed = rehearsal and 4 or 1, mute = rehearsal, untilT = last + 6 })
  P:Print(rehearsal and "ensayo del plan (x4, sin sonidos)." or "demo del plan desde " .. U.MMSS(from or 0) .. ".")
end

-------------------------------------------------------------------------------
-- Envío a la banda
-------------------------------------------------------------------------------
local function Shareable()
  local out = {}
  for _, id in ipairs(mdb().order) do local p = Plan(id); if p and p.enabled and p.share ~= false then out[#out + 1] = p end end
  return out
end
local function PlanHash(p) return U.Hash(U.Serialize({ p.items, p.npcs, p.name })) end
PL.PlanHash = PlanHash

function PL:Sync(force)
  if not P:InGroup() then P:Print("no estás en grupo.") return end
  if not P:IsPromoted() then P:Print("solo el líder o los ayudantes mandan planes.") return end
  local list = Shareable()
  if #list == 0 then P:Print("no hay planes activos y compartidos para mandar.") return end
  local send = {}
  for _, p in ipairs(list) do
    local h = PlanHash(p)
    local acked = mdb().acks[p.id] and mdb().acks[p.id].hash == h and U.Count(mdb().acks[p.id].who) >= P:GroupSize() - 1
    if force or not acked then send[#send + 1] = p end
  end
  if #send == 0 then P:Print("todos tienen ya los planes al día.") return end
  for _, p in ipairs(send) do
    p.owner = P.player
    local h = PlanHash(p)
    mdb().sent[p.id] = { hash = h, t = time() }
    mdb().acks[p.id] = (mdb().acks[p.id] and mdb().acks[p.id].hash == h) and mdb().acks[p.id] or { hash = h, who = {} }
    P:Send("PL", U.B64(U.Serialize(p)))
  end
  P:Print(("planes mandados a la banda: %d."):format(#send))
end
P.comm.PL = function(data, sender)
  if sender == P.player then return end
  -- solo del líder o de un ayudante
  local ok = false
  P:ForGroup(function(_, name, _, _, _, rank) if name == sender and (rank or 0) >= 1 then ok = true end end)
  if not ok then return end
  local p = U.Deserialize(U.UnB64(data))
  if type(p) ~= "table" or not p.id then return end
  p.owner = sender
  local old = mdb().received[p.id]
  if old and old.enabled == false then p.enabled = false end
  mdb().received[p.id] = p
  P:Send("PK", p.id .. "\31" .. PlanHash(p))
  if not old then P:Print(("plan recibido de %s: %s."):format(sender, p.name or "?")) end
  P:Fire("PLANS")
end
P.comm.PK = function(data, sender)
  local id, h = data:match("^(.-)\31(.*)$")
  local a = id and mdb().acks[id]
  if a and a.hash == h then a.who[sender] = true; P:Fire("PLANS") end
end
P:On("READY_CHECK", function()
  if P:Active("planes") and mdb().syncOnReady and P:IsPromoted() and #Shareable() > 0 then PL:Sync() end
end)
P:Slash({ "sync" }, "manda tus planes de jefe a la banda", function() PL:Sync(true) end)

-------------------------------------------------------------------------------
-- Importar y exportar
-------------------------------------------------------------------------------
function PL:Export(p) return U.Export("plan", p) end
function PL:ExportAll() local t = {}; for _, id in ipairs(mdb().order) do t[#t + 1] = Plan(id) end; return U.Export("planes", { plans = t, templates = mdb().templates }) end
function PL:Import(text)
  local t, kind = U.Import(text)
  if not t then P:Print(kind) return end
  local function add(p)
    if type(p) ~= "table" then return end
    if not p.id or Plan(p.id) then p.id = NewId() end
    p.owner = P.player
    mdb().plans[p.id] = p
    table.insert(mdb().order, p.id)
    return p
  end
  if kind == "plan" then local p = add(t); if p then P:Print("importado: " .. (p.name or "?")) end
  elseif kind == "planes" then
    for _, p in ipairs(t.plans or {}) do add(p) end
    for _, tp in ipairs(t.templates or {}) do if not Template(tp.name) then table.insert(mdb().templates, tp) end end
    P:Print(("importados %d planes."):format(#(t.plans or {})))
  else P:Print("no es un plan.") end
  P:Fire("PLANS")
end
--- Nota de texto (idea de la exportación a nota de Phenom): una línea por asignación
function PL:Note(p)
  local lines = { p.name }
  local rows = {}
  for _, item in ipairs(p.items or {}) do
    local tr = item.trigger or {}
    local when
    if tr.kind == "time" or tr.kind == "repeat" then
      local ts = {}
      for _, t in ipairs(Times(tr)) do ts[#ts + 1] = U.MMSS(t) end
      when = table.concat(ts, ", "); rows[#rows + 1] = { (Times(tr)[1] or 0), item, when }
    else
      local k = tr.kind
      when = (k == "hp" and ("vida " .. (tr.value or "?") .. "%")) or (k == "power" and ("energía " .. (tr.value or "?") .. "%"))
        or (k == "spell" and ((GetSpellInfo(tonumber(tr.spell) or 0) or tr.spell or "?") .. " " .. (tr.count or ""))) or (k == "yell" and ("grito «" .. (tr.text or "") .. "»"))
        or (k == "dbm" and ("DBM «" .. (tr.text or "") .. "»")) or k
      rows[#rows + 1] = { 99999, item, when }
    end
  end
  table.sort(rows, function(a, b) return a[1] < b[1] end)
  for _, r in ipairs(rows) do
    for _, msg in ipairs(r[2].msgs or {}) do
      lines[#lines + 1] = ("%s - %s: %s"):format(r[3], TargetsText(msg), P.Plain(MsgText(msg)))
    end
  end
  return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Crear planes y asignaciones
-------------------------------------------------------------------------------
function PL:NewPlan(name, npcs, raid)
  local p = { id = NewId(), name = name, boss = name, raid = raid or "", npcs = npcs or {}, enabled = true, share = true, items = {}, owner = P.player, made = time() }
  mdb().plans[p.id] = p
  table.insert(mdb().order, p.id)
  P:Fire("PLANS")
  return p
end
function PL:NewItem(p, t, kind)
  local item = { id = NewId(), label = "", trigger = { kind = "time", times = U.MMSS(t or 30) },
                 msgs = { { kind = kind or "text", text = kind == "cd" and "" or "Nuevo mensaje", targets = { all = true }, dest = "auto", duration = 5 } } }
  p.items = p.items or {}
  table.insert(p.items, item)
  return item
end
function PL:Delete(id)
  mdb().plans[id] = nil
  for i, x in ipairs(mdb().order) do if x == id then table.remove(mdb().order, i) break end end
  P:Fire("PLANS")
end

-------------------------------------------------------------------------------
-- Página: Plan · Plantillas · Resumen
-------------------------------------------------------------------------------
local page, selPlan, selItem, view
local tl -- línea de tiempo

local function cur() return selPlan and Plan(selPlan) end
local function curItem()
  local p = cur()
  if not p or not selItem then return end
  for _, it in ipairs(p.items or {}) do if it.id == selItem then return it end end
end

-- menú de destinatarios (se vuelve a abrir tras cada clic para marcar varios)
local function TargetsMenu(msg, onDone)
  msg.targets = msg.targets or { all = true }
  local tg = msg.targets
  local open
  local function toggle(field, key, cat)
    tg.all = nil
    tg[field] = tg[field] or {}
    tg[field][key] = not tg[field][key] or nil
    if not next(tg[field]) then tg[field] = nil end
    if not next(tg) then tg.all = true end
    if onDone then onDone() end
    P:After(0, function() open(cat) end)
  end
  local function count(field) local n = 0; for _ in pairs(tg[field] or {}) do n = n + 1 end; return n > 0 and (" |cff40dcc8(" .. n .. ")|r") or "" end
  open = function(cat)
    local items
    if cat == "roles" then
      items = { { text = "Papeles", title = true } }
      for _, r in ipairs({ "T", "H", "D" }) do items[#items + 1] = { text = D.ROLE_NAMES[r], checked = tg.roles and tg.roles[r], func = function() toggle("roles", r, cat) end } end
    elseif cat == "groups" then
      items = { { text = "Grupos", title = true } }
      for g = 1, 8 do items[#items + 1] = { text = "Grupo " .. g, checked = tg.groups and tg.groups[g], func = function() toggle("groups", g, cat) end } end
    elseif cat == "classes" then
      items = { { text = "Clases", title = true } }
      for _, c in ipairs(CLASS_SORT_ORDER or { "WARRIOR", "DEATHKNIGHT", "PALADIN", "PRIEST", "SHAMAN", "DRUID", "ROGUE", "MAGE", "WARLOCK", "HUNTER" }) do
        items[#items + 1] = { text = P:ClassHex(c) .. (LOCALIZED_CLASS_NAMES_MALE[c] or c) .. "|r", checked = tg.classes and tg.classes[c], func = function() toggle("classes", c, cat) end }
      end
    elseif cat == "players" then
      items = { { text = "Jugadores", title = true } }
      local seen = {}
      P:ForGroup(function(_, name, class) seen[name] = true; items[#items + 1] = { text = P:ColorName(name, class), checked = tg.players and tg.players[name], func = function() toggle("players", name, cat) end } end)
      for n in pairs(tg.players or {}) do
        if not seen[n] then items[#items + 1] = { text = n .. " |cff8c99a8(fuera)|r", checked = true, func = function() toggle("players", n, cat) end } end
      end
      if #items > 26 then
        -- en 25 no cabe todo: dos columnas en dos menús
        local half = { { text = "Jugadores (2)", title = true } }
        for i = 27, #items do half[#half + 1] = items[i]; items[i] = nil end
        items[#items + 1] = { text = "Más jugadores »", func = function() P:After(0, function() UI.Menu():Open(nil, half) end) end }
      end
      items[#items + 1] = { text = "Otro jugador...", func = function() UI.Prompt("Nombre del jugador (aunque no esté en tu grupo)", "", function(n)
        if n and n ~= "" then tg.all = nil; tg.players = tg.players or {}; tg.players[n] = true; if onDone then onDone() end end end) end }
    else
      items = { { text = "Para quién", title = true },
        { text = "Todos", checked = tg.all, func = function() wipe(tg); tg.all = true; if onDone then onDone() end end },
        { text = "Papeles" .. count("roles") .. " »", func = function() P:After(0, function() open("roles") end) end },
        { text = "Grupos" .. count("groups") .. " »", func = function() P:After(0, function() open("groups") end) end },
        { text = "Clases" .. count("classes") .. " »", func = function() P:After(0, function() open("classes") end) end },
        { text = "Jugadores" .. count("players") .. " »", func = function() P:After(0, function() open("players") end) end } }
      return UI.Menu():Open(nil, items)
    end
    items[#items + 1] = { text = "« Volver", func = function() P:After(0, function() open() end) end }
    UI.Menu():Open(nil, items)
  end
  open()
end

-- Línea de tiempo -------------------------------------------------------------
local LANES = { { "msg", "Mensajes", C.accent }, { "heal", "Sanación", C.good }, { "util", "Utilidad", C.warn } }
local function BuildTimeline(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(118)
  f.bg = UI.Tex(f, "BACKGROUND", C.input, 1); f.bg:SetAllPoints()
  f.edge = UI.Border(f, C.line)
  f.start, f.span = 0, 360
  f.markers, f.ticks, f.lanes = {}, {}, {}
  for i, l in ipairs(LANES) do
    local t = UI.Text(f, 9, C.faint); t:SetPoint("TOPLEFT", 4, -18 - (i - 1) * 30); t:SetText(l[2])
    local line = UI.Tex(f, "BORDER", C.line, 0.6); line:SetHeight(1); line:SetPoint("TOPLEFT", 0, -16 - i * 30); line:SetPoint("TOPRIGHT", 0, -16 - i * 30)
  end
  f.play = UI.Tex(f, "OVERLAY", C.bad, 0.9); f.play:SetWidth(2); f.play:SetPoint("TOP"); f.play:SetPoint("BOTTOM")
  f.playT = 0
  f.cursor = UI.Tex(f, "OVERLAY", C.accent, 0.35); f.cursor:SetWidth(1); f.cursor:SetPoint("TOP"); f.cursor:SetPoint("BOTTOM"); f.cursor:Hide()
  f.cursorT = UI.Text(f, 9, C.accent); f.cursorT:Hide()
  f:EnableMouse(true); f:EnableMouseWheel(true)
  local function TAt(x) return f.start + (x / math.max(1, f:GetWidth())) * f.span end
  local function XAt(t) return (t - f.start) / f.span * f:GetWidth() end
  f.TAt, f.XAt = TAt, XAt
  local function cx() local x = GetCursorPosition(); return x / f:GetEffectiveScale() - f:GetLeft() end
  f:SetScript("OnMouseWheel", function(self, d)
    local x = cx()
    if IsShiftKeyDown() then self.start = math.max(0, self.start - d * self.span * 0.15)
    else
      local t = TAt(x)
      self.span = math.max(30, math.min(1200, self.span * (d > 0 and 0.8 or 1.25)))
      self.start = math.max(0, t - x / self:GetWidth() * self.span)
    end
    self:Refresh()
  end)
  f:SetScript("OnMouseDown", function(self, btn) self.down = { x = cx(), start = self.start, btn = btn } end)
  f:SetScript("OnMouseUp", function(self, btn)
    local d = self.down; self.down = nil
    if not d then return end
    if d.moved then return end
    local t = math.max(0, math.floor(TAt(cx()) + 0.5))
    if btn == "RightButton" then self.playT = t; self:Refresh() return end
    local p = cur(); if not p then return end
    local lane = math.max(1, math.min(3, math.floor((select(2, GetCursorPosition()) / self:GetEffectiveScale() - (self:GetTop() - 16)) / -30) + 1))
    local item = PL:NewItem(p, t, lane > 1 and "cd" or "text")
    if lane > 1 then item.msgs[1].dest = LANES[lane][1] end
    selItem = item.id
    PL.show(page)
  end)
  f:SetScript("OnUpdate", function(self)
    if self.down and not self.drag then
      local dx = cx() - self.down.x
      if math.abs(dx) > 4 then self.down.moved = true; self.start = math.max(0, self.down.start - dx / self:GetWidth() * self.span); self:Refresh() end
    end
    if self:IsMouseOver() then
      local x = cx()
      self.cursor:ClearAllPoints(); self.cursor:SetPoint("TOPLEFT", x, 0); self.cursor:SetPoint("BOTTOMLEFT", x, 0); self.cursor:Show()
      self.cursorT:ClearAllPoints(); self.cursorT:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", x + 3, 3); self.cursorT:SetText(U.MMSS(TAt(x))); self.cursorT:Show()
    else self.cursor:Hide(); self.cursorT:Hide() end
    if run and run.demo then self.playT = Elapsed() end
    local px = XAt(self.playT)
    UI.Shown(self.play, px >= 0 and px <= self:GetWidth())
    self.play:ClearAllPoints(); self.play:SetPoint("TOPLEFT", px, 0); self.play:SetPoint("BOTTOMLEFT", px, 0)
  end)
  UI.Tip(f, "Línea de tiempo",
    "Clic: nueva asignación en ese momento (en la fila de Sanación o Utilidad, un enfriamiento).",
    "Arrastra una marca para moverla; con Alt la copias. Clic central en una marca: la borra.",
    "Rueda: zoom (hasta 20:00). Mayús + rueda o arrastrar un hueco: desplazar.",
    "Clic derecho: pone ahí el cursor de la demo.")

  local function Marker(i)
    local m = f.markers[i]
    if m then return m end
    m = CreateFrame("Button", nil, f)
    m:SetSize(12, 24)
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    m.t = m:CreateTexture(nil, "ARTWORK"); m.t:SetAllPoints(); m.t:SetTexture(UI.WHITE)
    m.icon = m:CreateTexture(nil, "OVERLAY"); m.icon:SetSize(10, 10); m.icon:SetPoint("TOP", 0, -1); m.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    m.sel = UI.Border(m, { 1, 1, 1 }, 1, -1, "OVERLAY")
    m:SetScript("OnMouseDown", function(self, btn)
      if btn ~= "LeftButton" then return end
      self.drag = { x = cx(), alt = IsAltKeyDown() }; f.drag = true
    end)
    m:SetScript("OnMouseUp", function(self, btn)
      local p, item = cur(), self.item
      f.drag = nil
      if btn == "MiddleButton" and item then
        local tr = item.trigger
        local ts = Times(tr)
        if tr.kind == "time" and #ts > 1 then table.remove(ts, self.k); local s = {}; for _, x in ipairs(ts) do s[#s + 1] = U.MMSS(x) end; tr.times = table.concat(s, ", ")
        else for i2, it in ipairs(p.items) do if it == item then table.remove(p.items, i2) break end end; if selItem == item.id then selItem = nil end end
        PL.show(page) return
      end
      local dg = self.drag; self.drag = nil
      if not dg then return end
      local dx = cx() - dg.x
      if math.abs(dx) < 3 then selItem = item.id; PL.show(page) return end
      local newT = math.max(0, math.floor(self.time + dx / f:GetWidth() * f.span + 0.5))
      local tr = item.trigger
      if dg.alt then
        local copy = U.Copy(item); copy.id = NewId(); copy.trigger = { kind = "time", times = U.MMSS(newT) }
        table.insert(p.items, copy); selItem = copy.id
      elseif tr.kind == "time" then
        local ts = Times(tr); ts[self.k] = newT; table.sort(ts)
        local s = {}; for _, x in ipairs(ts) do s[#s + 1] = U.MMSS(x) end; tr.times = table.concat(s, ", ")
        selItem = item.id
      elseif tr.kind == "repeat" then
        local shift = newT - self.time
        tr.from = U.MMSS(math.max(0, (U.ParseTime(tr.from) or 0) + shift)); if tr.to then tr.to = U.MMSS(math.max(0, (U.ParseTime(tr.to) or 900) + shift)) end
        selItem = item.id
      end
      PL.show(page)
    end)
    m:SetScript("OnUpdate", function(self)
      if self.drag then
        local dx = cx() - self.drag.x
        self:ClearAllPoints(); self:SetPoint("TOPLEFT", f, "TOPLEFT", XAt(self.time) + dx - 6, self.y)
      end
    end)
    m:SetScript("OnEnter", function(self)
      local item = self.item
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine((item.label ~= "" and item.label or "Asignación") .. "  " .. U.MMSS(self.time), C.accent[1], C.accent[2], C.accent[3])
      for _, msg in ipairs(item.msgs or {}) do GameTooltip:AddLine(P.Overlay.Format(MsgText(msg)) .. " |cff8c99a8» " .. TargetsText(msg) .. "|r", 1, 1, 1, true) end
      GameTooltip:AddLine("Clic: editar · arrastra: mover (Alt: copiar) · clic central: borrar", 0.55, 0.6, 0.66, true)
      GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.markers[i] = m
    return m
  end

  function f:Refresh()
    local w = self:GetWidth()
    -- marcas de tiempo
    local step = self.span <= 90 and 10 or self.span <= 240 and 30 or self.span <= 600 and 60 or 120
    local n = 0
    local first = math.ceil(self.start / step) * step
    for t = first, self.start + self.span, step do
      n = n + 1
      local tk = self.ticks[n]
      if not tk then tk = { l = UI.Tex(self, "BORDER", C.line, 0.8), t = UI.Text(self, 9, C.faint) }; tk.l:SetWidth(1); self.ticks[n] = tk end
      local x = XAt(t)
      tk.l:ClearAllPoints(); tk.l:SetPoint("TOPLEFT", x, 0); tk.l:SetHeight(12); tk.l:Show()
      tk.t:ClearAllPoints(); tk.t:SetPoint("TOPLEFT", self, "TOPLEFT", x + 2, -2); tk.t:SetText(U.MMSS(t)); tk.t:Show()
    end
    for i = n + 1, #self.ticks do self.ticks[i].l:Hide(); self.ticks[i].t:Hide() end
    -- asignaciones
    local p = cur()
    local k = 0
    local name, class, group, role
    local va = mdb().viewAs or ""
    if va ~= "" then PL.previewing = true; name, class, group, role = Me(); PL.previewing = nil end
    for _, item in ipairs(p and p.items or {}) do
      local ts = Times(item.trigger or {})
      local msg = item.msgs and item.msgs[1] or {}
      local dest = MsgDest(msg)
      local lane = dest == "heal" and 2 or dest == "util" and 3 or 1
      local col = LANES[lane][3]
      local dim = false
      if va ~= "" then
        dim = true
        for _, m2 in ipairs(item.msgs or {}) do if IsFor(m2, name, nil, class, group, role) then dim = false end end
      end
      if not DiffOK(item) then dim = true end
      for idx, t in ipairs(ts) do
        local x = XAt(t)
        if x >= -6 and x <= w + 6 then
          k = k + 1
          local m = Marker(k)
          m.item, m.time, m.k, m.y = item, t, idx, -18 - (lane - 1) * 30
          m:ClearAllPoints(); m:SetPoint("TOPLEFT", self, "TOPLEFT", x - 6, m.y)
          m.t:SetVertexColor(col[1], col[2], col[3], dim and 0.25 or 0.9)
          local ic = MsgIcon(msg)
          if ic then m.icon:SetTexture(ic); m.icon:Show() else m.icon:Hide() end
          if item.id == selItem then m.sel:Show() else m.sel:Hide() end
          m:Show()
        end
      end
    end
    for i = k + 1, #self.markers do self.markers[i]:Hide() end
    if self.onRefresh then self.onRefresh() end
  end
  f:SetScript("OnSizeChanged", function(self) self:Refresh() end)
  return f
end

-- Formulario de la asignación ---------------------------------------------------
local function BuildForm(parent)
  local f = CreateFrame("Frame", nil, parent)
  f.label = UI.Field(f, "Nombre (opcional)", 180); f.label:SetPoint("TOPLEFT", 0, -16)
  f.label.onCommit = function(e) local it = curItem(); if it then it.label = e:GetText(); tl:Refresh() end end
  f.kind = UI.Choice(f, 210, TRIGGERS, function() local it = curItem(); return it and it.trigger.kind end, function(v)
    local it = curItem(); if not it then return end
    it.trigger.kind = v
    if v == "spell" then it.trigger.event = it.trigger.event or "SPELL_CAST_START" end
    PL.show(page)
  end)
  f.kind:SetPoint("TOPLEFT", 196, -16)
  local lk = UI.Label(f, "Disparador"); lk:SetPoint("BOTTOMLEFT", f.kind, "TOPLEFT", 1, 4)
  -- campos del disparador (se muestran según el tipo)
  f.tf = {}
  local function tfield(key, label, w, hint, x)
    local e = UI.Field(f, label, w, hint); e:SetPoint("TOPLEFT", x, -62)
    e.onCommit = function(ed) local it = curItem(); if it then it.trigger[key] = ed:GetText(); tl:Refresh() end end
    e.key = key
    f.tf[#f.tf + 1] = e
    return e
  end
  f.times = tfield("times", "Momentos tras el pull", 300, "0:30, 1:15, 90", 0)
  f.every = tfield("every", "Cada (s)", 60, "30", 0)
  f.from = tfield("from", "Desde", 60, "0:00", 70)
  f.to = tfield("to", "Hasta", 60, "15:00", 140)
  f.value = tfield("value", "%", 50, "35", 0)
  f.npc = tfield("npc", "Id del PNJ (vacío: el jefe)", 150, "", 60)
  f.spell = tfield("spell", "Id del hechizo o PNJ", 100, "69762", 0)
  f.count = tfield("count", "Veces", 150, "todas · 1,3 · 2+ · cada 2", 272)
  f.text = tfield("text", "Texto que contiene", 240, "", 0)
  f.delay = tfield("delay", "Retraso (s)", 70, "0", 220)
  f.before = tfield("before", "Antes del final (s)", 100, "5", 250)
  f.event = UI.Choice(f, 160, EVENTS, function() local it = curItem(); return it and it.trigger.event end, function(v) local it = curItem(); if it then it.trigger.event = v end end)
  f.event:SetPoint("TOPLEFT", 106, -62)
  f.spellName = UI.Text(f, 10, C.dim); f.spellName:SetPoint("TOPLEFT", f.spell, "BOTTOMLEFT", 0, -3)

  -- mensajes
  local lm = UI.Label(f, "Mensajes"); lm:SetPoint("TOPLEFT", 0, -104)
  f.rows = {}
  for i = 1, 4 do
    local r = CreateFrame("Frame", nil, f); r:SetHeight(26)
    r:SetPoint("TOPLEFT", 0, -120 - (i - 1) * 30); r:SetPoint("RIGHT")
    r.kind = UI.Choice(r, 100, MSGKINDS, function() local it = curItem(); local m = it and it.msgs[i]; return m and m.kind end, function(v)
      local it = curItem(); local m = it and it.msgs[i]; if m then m.kind = v; PL.show(page) end end)
    r.kind:SetPoint("LEFT")
    r.text = UI.Edit(r, 210, 24, "Texto ({rt8}, {spell:id}, %.0f, {objetivo})"); r.text:SetPoint("LEFT", r.kind, "RIGHT", 4, 0)
    r.text.onCommit = function(e) local it = curItem(); local m = it and it.msgs[i]; if m then if m.kind == "tpl" then m.tpl = e:GetText() else m.text = e:GetText() end; tl:Refresh() end end
    r.spell = UI.Edit(r, 60, 24, "id"); r.spell:SetPoint("LEFT", r.text, "RIGHT", 4, 0)
    r.spell.onCommit = function(e) local it = curItem(); local m = it and it.msgs[i]; if m then m.spell = tonumber(e:GetText()); PL.show(page) end end
    UI.Tip(r.spell, "Hechizo", "Id del hechizo: pone su icono y, en los enfriamientos, su nombre y la pantalla que le toca.")
    r.who = UI.Button(r, "todos", 120, 24, "ghost", function()
      local it = curItem(); local m = it and it.msgs[i]; if not m then return end
      TargetsMenu(m, function() PL.show(page) end)
    end)
    r.who:SetPoint("LEFT", r.spell, "RIGHT", 4, 0)
    r.dur = UI.Edit(r, 40, 24, "5"); r.dur:SetPoint("LEFT", r.who, "RIGHT", 4, 0)
    r.dur.onCommit = function(e) local it = curItem(); local m = it and it.msgs[i]; if m then if m.kind == "cd" then m.pre = tonumber(e:GetText()) else m.duration = tonumber(e:GetText()) end end end
    UI.Tip(r.dur, "Segundos", "Mensajes: cuánto se ven. Enfriamientos: cuántos segundos antes salen (cuenta atrás hasta pulsar).")
    -- pantalla y sonido en un menú, para que la fila quepa
    r.more = UI.Button(r, "···", 28, 24, "ghost", function()
      local it = curItem(); local m = it and it.msgs[i]; if not m then return end
      local items = { { text = "Pantalla", title = true } }
      for _, d in ipairs(DESTS) do items[#items + 1] = { text = d[2], checked = (m.dest or "auto") == d[1], func = function() m.dest = d[1]; PL.show(page) end } end
      items[#items + 1] = { text = "Sonido", title = true }
      for _, sd in ipairs(D.SOUNDS) do items[#items + 1] = { text = sd[2], checked = (m.sound or "") == sd[1], func = function() m.sound = sd[1]; D.PlaySound(sd[1]) end } end
      UI.Menu():Open(nil, items)
    end)
    r.more.tip = { "Más", "Pantalla donde sale y sonido." }
    r.more:SetPoint("LEFT", r.dur, "RIGHT", 4, 0)
    r.del = UI.Button(r, "x", 24, 24, "flat", function()
      local it = curItem(); if it and it.msgs[i] then table.remove(it.msgs, i); PL.show(page) end end)
    r.del:SetPoint("LEFT", r.more, "RIGHT", 2, 0)
    f.rows[i] = r
  end
  f.add = UI.Button(f, "+ Mensaje", 100, 24, "ghost", function()
    local it = curItem(); if not it or #it.msgs >= 4 then return end
    table.insert(it.msgs, { kind = "text", text = "", targets = { all = true }, dest = "auto", duration = 5 }); PL.show(page)
  end)

  -- opciones
  f.opts = {}
  local function opt(key, label, tip)
    local t = UI.Toggle(f, label, nil, function() local it = curItem(); return it and it[key] end, function(v) local it = curItem(); if it then it[key] = v or nil end end)
    t:SetWidth(190)
    if tip then UI.Tip(t, label, tip) end
    f.opts[#f.opts + 1] = t
    return t
  end
  f.rotate = opt("rotate", "Rotación", "Cada vez que salta, solo el siguiente mensaje de la lista (y vuelta a empezar).")
  f.rw = opt("rw", "Aviso de banda (líder)", "El líder lo manda también como aviso de banda con los nombres.")
  f.whisper = opt("whisper", "Susurrar sin Pathwatch", "El líder susurra el mensaje a quien no lleva Pathwatch.")
  f.mark = UI.Choice(f, 150, { { 0, "Sin marca" }, { 8, "Calavera" }, { 7, "Cruz" }, { 6, "Cuadrado" }, { 5, "Luna" }, { 4, "Triángulo" }, { 3, "Diamante" }, { 2, "Círculo" }, { 1, "Estrella" } },
    function() local it = curItem(); return it and (it.mark or 0) end, function(v) local it = curItem(); if it then it.mark = v ~= 0 and v or nil end end)
  UI.Tip(f.mark, "Marca de banda", "El líder pone esta marca al primer destinatario cuando salta.")
  f.diffs = {}
  for k, d in ipairs(DIFFS) do
    local b = UI.Button(f, d, 46, 22, "ghost", function()
      local it = curItem(); if not it then return end
      it.diffs = it.diffs or { ["10N"] = true, ["25N"] = true, ["10H"] = true, ["25H"] = true }
      it.diffs[d] = not it.diffs[d] or nil
      local all = true; for _, x in ipairs(DIFFS) do if not it.diffs[x] then all = false end end
      if all then it.diffs = nil end
      PL.show(page)
    end)
    b.d = d
    f.diffs[k] = b
  end
  f.test = UI.Button(f, "Probar", 80, 24, "primary", function()
    local p, it = cur(), curItem(); if not (p and it) then return end
    local was = run
    if not run then run = { plans = { p }, t0 = GetTime(), fired = {}, counts = {}, rot = {}, demo = true, npcs = {} } end
    PL.previewing = true
    Fire(p, it, GetTime() + (P.db.pantallas.preEarly or 5), { target = UnitName("target") or "Objetivo", source = "Jefe" })
    PL.previewing = nil
    if not was then run = nil end
  end)
  f.del = UI.Button(f, "Borrar asignación", 130, 24, "danger", function()
    local p, it = cur(), curItem(); if not (p and it) then return end
    for i, x in ipairs(p.items) do if x == it then table.remove(p.items, i) break end end
    selItem = nil; PL.show(page)
  end)
  f.empty = UI.Text(f, 11, C.faint); f.empty:SetPoint("TOPLEFT", 0, -20)
  f.empty:SetText("Haz clic en la línea de tiempo para añadir una asignación, o elige una marca para editarla.\nPara disparadores que no son de tiempo (vida, hechizos, gritos...), usa «+ Sin tiempo».")
  return f
end

local function LayoutForm(f, it)
  local show = it ~= nil
  for _, child in ipairs({ f.label, f.label.label, f.kind, f.add, f.mark, f.test, f.del, f.event, f.spellName }) do UI.Shown(child, show) end
  for _, t in ipairs(f.opts) do UI.Shown(t, show) end
  for _, b in ipairs(f.diffs) do UI.Shown(b, show) end
  for _, r in ipairs(f.rows) do r:Hide() end
  for _, e in ipairs(f.tf) do e:Hide(); e.label:Hide() end
  UI.Shown(f.empty, not show)
  if not it then return end
  f.label:SetText(it.label or "")
  f.kind:Refresh()
  local tr = it.trigger
  local vis = { time = { "times" }, ["repeat"] = { "every", "from", "to" }, hp = { "value", "npc", "delay" }, power = { "value", "npc", "delay" },
                spell = { "spell", "count", "delay" }, yell = { "text", "delay" }, dbm = { "text", "before" } }
  for _, key in ipairs(vis[tr.kind] or {}) do
    for _, e in ipairs(f.tf) do if e.key == key then e:Show(); e.label:Show(); e:SetText(tr[key] or "") end end
  end
  UI.Shown(f.event, tr.kind == "spell"); f.event:Refresh()
  local DX = { spell = 428, hp = 220, power = 220, yell = 250 }
  f.delay:ClearAllPoints(); f.delay:SetPoint("TOPLEFT", DX[tr.kind] or 220, -62)
  if tr.kind == "spell" then
    local sp = tonumber(tr.spell)
    f.spellName:SetText(sp and (tr.event == "UNIT_DIED" and ("PNJ " .. sp) or (GetSpellInfo(sp) or "?")) or "")
  else f.spellName:SetText("") end
  for i, r in ipairs(f.rows) do
    local m = it.msgs[i]
    if m then
      r:Show()
      r.kind:Refresh()
      r.text:SetText(m.kind == "tpl" and (m.tpl or "") or (m.text or ""))
      r.text.hint:SetText(m.kind == "tpl" and "Nombre de la plantilla" or m.kind == "cd" and "Texto (vacío: nombre del hechizo)" or "Texto ({rt8}, {spell:id}, %.0f, {objetivo})")
      r.spell:SetText(m.spell and tostring(m.spell) or "")
      r.who.text:SetText(TargetsText(m))
      r.dur:SetText(tostring(m.kind == "cd" and (m.pre or "") or (m.duration or 5)))
    end
  end
  local y = -120 - #it.msgs * 30
  f.add:ClearAllPoints(); f.add:SetPoint("TOPLEFT", 0, y); UI.Shown(f.add, #it.msgs < 4)
  y = y - 34
  f.rotate:ClearAllPoints(); f.rotate:SetPoint("TOPLEFT", 0, y)
  f.rw:ClearAllPoints(); f.rw:SetPoint("TOPLEFT", 205, y)
  f.whisper:ClearAllPoints(); f.whisper:SetPoint("TOPLEFT", 410, y)
  for _, t in ipairs(f.opts) do t:Refresh() end
  f.mark:Refresh()
  y = y - 34
  for k, b in ipairs(f.diffs) do
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", (k - 1) * 50, y)
    b:SetActive(not it.diffs or it.diffs[b.d])
  end
  f.mark:ClearAllPoints(); f.mark:SetPoint("TOPLEFT", 210, y)
  f.test:ClearAllPoints(); f.test:SetPoint("LEFT", f.mark, "RIGHT", 10, 0)
  f.del:ClearAllPoints(); f.del:SetPoint("LEFT", f.test, "RIGHT", 8, 0)
end

-- Página principal --------------------------------------------------------------
local function NewPlanMenu()
  local items = { { text = "Nuevo plan", title = true } }
  local inst = GetInstanceInfo and GetInstanceInfo()
  for _, r in ipairs(D.RAIDS) do
    items[#items + 1] = { text = r[1] .. (inst == r[1] and " |cff40dcc8(aquí)|r" or "") .. " »", func = function()
      local sub = { { text = r[1], title = true } }
      for _, b in ipairs(r[2]) do
        sub[#sub + 1] = { text = b[2], func = function()
          local npcs = { b[1] }
          for _, x in ipairs(b[3] or {}) do npcs[#npcs + 1] = x end
          local p = PL:NewPlan(b[2], npcs, r[1]); selPlan = p.id; selItem = nil; PL.show(page)
        end }
      end
      P:After(0, function() UI.Menu():Open(nil, sub) end)
    end }
  end
  items[#items + 1] = { text = "Otro jefe (por id de PNJ)...", func = function()
    UI.Prompt("Id del PNJ del jefe (y nombre tras una coma: 36612, Lord Tuétano)", "", function(t)
      local id, name = (t or ""):match("^%s*(%d+)%s*,?%s*(.*)$")
      if not id then return end
      if name == "" then name = (D.RAID_NPC[tonumber(id)] and D.RAID_NPC[tonumber(id)][2]) or ("Jefe " .. id) end
      local p = PL:NewPlan(name, { tonumber(id) }, ""); selPlan = p.id; selItem = nil; PL.show(page)
    end)
  end }
  if UnitExists("target") and not UnitIsPlayer("target") and P.NpcID(UnitGUID("target")) then
    items[#items + 1] = { text = "Mi objetivo: " .. UnitName("target"), func = function()
      local p = PL:NewPlan(UnitName("target"), { P.NpcID(UnitGUID("target")) }, GetInstanceInfo() or ""); selPlan = p.id; selItem = nil; PL.show(page)
    end }
  end
  items[#items + 1] = { text = "Importar...", func = function() UI.CopyBox("Importar planes", "", function(t) PL:Import(t); PL.show(page) end, "Importar") end }
  UI.Menu():Open(nil, items)
end

local function ViewAsMenu()
  local items = { { text = "Ver como", title = true }, { text = "Todo el plan", checked = (mdb().viewAs or "") == "", func = function() mdb().viewAs = ""; PL.show(page) end } }
  for _, r in ipairs({ "T", "H", "D" }) do items[#items + 1] = { text = D.ROLE_NAMES[r], checked = mdb().viewAs == "role:" .. r, func = function() mdb().viewAs = "role:" .. r; PL.show(page) end } end
  P:ForGroup(function(_, name, class) items[#items + 1] = { text = P:ColorName(name, class), checked = mdb().viewAs == name, func = function() mdb().viewAs = name; PL.show(page) end } end)
  UI.Menu():Open(nil, items)
end

function PL.build(pg)
  page = pg
  -- pestañas
  local tabs = {}
  local prev
  for _, t in ipairs({ { "plan", "Planes" }, { "tpl", "Plantillas" }, { "sum", "Resumen" } }) do
    local b = UI.Button(pg, t[2], 100, 26, "ghost", function() view = t[1]; PL.show(pg) end)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT") end
    tabs[t[1]] = b; prev = b
  end
  pg.tabs = tabs
  pg.sync = UI.Button(pg, "Mandar a la banda", 150, 26, "primary", function() PL:Sync(true); PL.show(pg) end)
  pg.sync:SetPoint("TOPRIGHT")
  pg.sync.tip = { "Mandar a la banda", "Manda tus planes activos y compartidos. Pasa solo en cada pase de lista con los que han cambiado. También /prt sync." }

  -- vista Planes
  local vPlan = CreateFrame("Frame", nil, pg); vPlan:SetPoint("TOPLEFT", 0, -34); vPlan:SetPoint("BOTTOMRIGHT")
  pg.vPlan = vPlan
  local left = UI.Card(vPlan, "Jefes")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(230)
  local nb = UI.Button(left, "+ Nuevo", 70, 22, "primary", NewPlanMenu); nb:SetPoint("TOPRIGHT", -10, -9)
  pg.plans = UI.List(left, 40, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 10, -6); r.t:SetPoint("RIGHT", -46, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 10, 6); r.s:SetPoint("RIGHT", -46, 0)
    r.sw = UI.Switch(r, true, function(on) local p = r.data; if p then p.enabled = on end end); r.sw:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnClick", function(self, btn)
      selPlan = self.data.id; selItem = nil
      if btn == "RightButton" then
        local p = self.data
        UI.Menu():Open(nil, {
          { text = p.name, title = true },
          { text = "Cambiar nombre", func = function() UI.Prompt("Nombre del plan", p.name, function(n) if n and n ~= "" then p.name = n; PL.show(page) end end) end },
          { text = "Compartir con la banda", checked = p.share ~= false, func = function() p.share = p.share == false and true or false; PL.show(page) end },
          { text = "Duplicar", func = function() local c = U.Copy(p); c.id = NewId(); c.name = p.name .. " (copia)"; mdb().plans[c.id] = c; table.insert(mdb().order, c.id); PL.show(page) end },
          { text = "Exportar", func = function() UI.CopyBox("Exportar " .. p.name, PL:Export(p)) end },
          { text = "Nota de texto", func = function() UI.CopyBox("Nota de " .. p.name, PL:Note(p)) end },
          { text = "Ids de PNJ: " .. table.concat(p.npcs or {}, ", "), func = function()
            UI.Prompt("Ids de PNJ que arrancan el plan (separados por comas)", table.concat(p.npcs or {}, ", "), function(t)
              local ids = {}; for x in (t or ""):gmatch("%d+") do ids[#ids + 1] = tonumber(x) end; p.npcs = ids; PL.show(page) end) end },
          { text = "Borrar", color = C.bad, func = function() UI.Confirm("¿Borrar " .. p.name .. " con sus asignaciones?", function() PL:Delete(p.id); selPlan = nil; PL.show(page) end) end },
        })
      end
      PL.show(page)
    end)
  end, function(r, p)
    r.t:SetText(p.name)
    local n = #(p.items or {})
    r.s:SetText((p.raid ~= "" and p.raid or "Jefe") .. " · " .. n .. (n == 1 and " asignación" or " asignaciones") .. (p.share == false and " · solo para ti" or ""))
    r.sw:SetChecked(p.enabled); r:SetSelected(p.id == selPlan)
  end)
  pg.plans:SetPoint("TOPLEFT", 12, -42); pg.plans:SetPoint("BOTTOMRIGHT", -16, 12)
  pg.plans:SetEmpty("Aún no hay planes.\nPulsa «+ Nuevo».")

  local right = UI.Card(vPlan)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0); right:SetPoint("BOTTOMRIGHT")
  pg.right = right
  pg.pname = UI.Text(right, 15, C.text); pg.pname:SetPoint("TOPLEFT", 14, -12)
  pg.pinfo = UI.Text(right, 10, C.dim); pg.pinfo:SetPoint("TOPLEFT", pg.pname, "BOTTOMLEFT", 0, -3)
  local bar = UI.ButtonRow(right, {
    { "Demo", "ghost", function() local p = cur(); if p then if run and run.demo then PL:Stop() else PL:Demo(p, tl.playT) end end end,
      { "Demo", "Reproduce el plan desde el cursor rojo (clic derecho en la línea de tiempo para moverlo) en tus pantallas." } },
    { "Ensayo x4", "ghost", function() local p = cur(); if p then PL:Demo(p, tl.playT, true) end end, { "Ensayo", "Cuatro veces más rápido y sin sonidos." } },
    { "Ver como", "ghost", ViewAsMenu, { "Ver como", "Atenúa lo que no recibe un papel o un jugador; la demo enseña solo lo suyo." } },
    { "+ Sin tiempo", "ghost", function()
      local p = cur(); if not p then return end
      local it = PL:NewItem(p, 0); it.trigger = { kind = "spell", event = "SPELL_CAST_START", spell = "", count = "" }; selItem = it.id; PL.show(page)
    end },
  }, 24)
  bar[1]:SetPoint("TOPRIGHT", right, "TOPRIGHT", -14 - (bar[2]:GetWidth() + bar[3]:GetWidth() + bar[4]:GetWidth() + 18), -12)
  pg.demoBtn, pg.viewBtn = bar[1], bar[3]
  tl = BuildTimeline(right)
  tl:SetPoint("TOPLEFT", 14, -50); tl:SetPoint("TOPRIGHT", -14, -50)
  -- asignaciones sin tiempo, como fichas
  pg.chips = CreateFrame("Frame", nil, right); pg.chips:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, -6); pg.chips:SetPoint("RIGHT", -14, 0); pg.chips:SetHeight(24)
  pg.chips.list = {}
  pg.form = BuildForm(right)
  pg.form:SetPoint("TOPLEFT", pg.chips, "BOTTOMLEFT", 0, -10); pg.form:SetPoint("BOTTOMRIGHT", -14, 12)

  -- vista Plantillas
  local vTpl = CreateFrame("Frame", nil, pg); vTpl:SetPoint("TOPLEFT", 0, -34); vTpl:SetPoint("BOTTOMRIGHT")
  pg.vTpl = vTpl
  local tl2 = UI.Card(vTpl, "Plantillas", "Interface\\Icons\\INV_Scroll_03")
  tl2:SetPoint("TOPLEFT"); tl2:SetPoint("BOTTOMLEFT"); tl2:SetWidth(260)
  local addT = UI.Button(tl2, "+ Nueva", 70, 22, "primary", function()
    UI.Prompt("Nombre de la plantilla", "", function(n) if n and n ~= "" and not Template(n) then table.insert(mdb().templates, { name = n, text = "" }); pg.selTpl = #mdb().templates; PL.show(pg) end end)
  end)
  addT:SetPoint("TOPRIGHT", -10, -9)
  pg.tplList = UI.List(tl2, 30, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("LEFT", 10, 0); r.t:SetPoint("RIGHT", -10, 0)
    r:SetScript("OnClick", function(self) pg.selTpl = self.index; PL.show(pg) end)
  end, function(r, t, i) r.t:SetText(t.name); r:SetSelected(i == pg.selTpl) end)
  pg.tplList:SetPoint("TOPLEFT", 12, -42); pg.tplList:SetPoint("BOTTOMRIGHT", -16, 12)
  pg.tplList:SetEmpty("Mensajes que usas una y otra vez.")
  local te = UI.Card(vTpl, "Texto")
  te:SetPoint("TOPLEFT", tl2, "TOPRIGHT", 12, 0); te:SetPoint("BOTTOMRIGHT")
  pg.tplHelp = UI.Text(te, 10, C.dim); pg.tplHelp:SetPoint("TOPLEFT", 14, -40); pg.tplHelp:SetPoint("RIGHT", -14, 0)
  pg.tplHelp:SetText("En un mensaje elige «Plantilla» y escribe su nombre. Admite {rt1}-{rt8}, {spell:id}, %.0f, {nombre}, {objetivo} y {tiempo}.")
  pg.tplEdit = UI.MultiEdit(te); pg.tplEdit:SetPoint("TOPLEFT", 14, -64); pg.tplEdit:SetPoint("BOTTOMRIGHT", -14, 50)
  pg.tplEdit.onCommit = function(t) local x = mdb().templates[pg.selTpl or 0]; if x then x.text = t end end
  pg.tplDel = UI.Button(te, "Borrar plantilla", 130, 24, "danger", function()
    if mdb().templates[pg.selTpl or 0] then table.remove(mdb().templates, pg.selTpl); pg.selTpl = nil; PL.show(pg) end
  end)
  pg.tplDel:SetPoint("BOTTOMRIGHT", -14, 14)

  -- vista Resumen
  local vSum = CreateFrame("Frame", nil, pg); vSum:SetPoint("TOPLEFT", 0, -34); vSum:SetPoint("BOTTOMRIGHT")
  pg.vSum = vSum
  local guide = UI.Card(vSum, "Primera vez", "Interface\\Icons\\INV_Misc_QuestionMark")
  guide:SetPoint("TOPLEFT"); guide:SetPoint("TOPRIGHT"); guide:SetHeight(100)
  pg.guide = guide
  local gt = UI.Text(guide, 11, C.text); gt:SetPoint("TOPLEFT", 16, -42); gt:SetPoint("RIGHT", -16, 0)
  gt:SetText("1 · ¿Qué haces en la banda?   2 · Coloca tus pantallas (Pantallas de mensajes)   3 · El líder prepara los planes y los manda en el pase de lista.")
  local gb = UI.ButtonRow(guide, {
    { "Llevo la banda", "primary", function() mdb().lead = true; PL.show(pg) end },
    { "Juego en la banda", "ghost", function() mdb().lead = false; PL.show(pg) end },
    { "Colocar pantallas", "ghost", function() P.Hub:Open("pantallas") end },
  }, 26)
  gb[1]:SetPoint("BOTTOMLEFT", 16, 12)
  pg.gb = gb
  local opts = UI.Card(vSum, "Ajustes", "Interface\\Icons\\INV_Misc_Gear_01")
  opts:SetPoint("TOPLEFT", guide, "BOTTOMLEFT", 0, -12); opts:SetWidth(360); opts:SetPoint("BOTTOM")
  local y = -46
  pg.sumToggles = {}
  for _, o in ipairs({
    { "syncOnReady", "Mandar los planes en cada pase de lista", "Solo si eres líder o ayudante; manda los que han cambiado o no tiene todo el mundo." },
    { "useReceived", "Usar los planes que me manda el líder" },
    { "nextOverlay", "Lo próximo para ti", "Tus próximas asignaciones con cuenta atrás durante el combate." },
    { "leadOverlay", "Vista del líder", "Tiempo de combate y lo siguiente del plan (si eres líder o ayudante)." },
  }) do
    local t = UI.Toggle(opts, o[2], o[3], function() return mdb()[o[1]] end, function(v) mdb()[o[1]] = v end)
    t:SetPoint("TOPLEFT", 16, y); t:SetPoint("RIGHT", -16, 0)
    y = y - t:GetHeight() - 10
    pg.sumToggles[#pg.sumToggles + 1] = t
  end
  local eb = UI.ButtonRow(opts, {
    { "Exportar todo", "ghost", function() UI.CopyBox("Todos los planes y plantillas", PL:ExportAll()) end },
    { "Importar", "ghost", function() UI.CopyBox("Importar planes", "", function(t) PL:Import(t); PL.show(pg) end, "Importar") end },
    { "Versiones", "ghost", function() P.slash.versiones() end },
  }, 24)
  eb[1]:SetPoint("BOTTOMLEFT", 16, 14)
  local who = UI.Card(vSum, "Quién tiene los planes")
  who:SetPoint("TOPLEFT", opts, "TOPRIGHT", 12, 0); who:SetPoint("RIGHT"); who:SetHeight(200)
  pg.whoList = UI.List(who, 34, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 10, -4); r.t:SetPoint("RIGHT", -10, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 10, 4); r.s:SetPoint("RIGHT", -10, 0)
  end, function(r, e) r.t:SetText(e[1]); r.s:SetText(e[2]) end)
  pg.whoList:SetPoint("TOPLEFT", 12, -42); pg.whoList:SetPoint("BOTTOMRIGHT", -16, 10)
  pg.whoList:SetEmpty("Nada mandado todavía.")
  local lg = UI.Card(vSum, "Registro del último combate")
  lg:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -12); lg:SetPoint("BOTTOMRIGHT")
  pg.logSub = lg.sub
  pg.logList = UI.List(lg, 20, function(r)
    r.a = UI.Text(r, 10, C.accent); r.a:SetPoint("LEFT", 8, 0); r.a:SetWidth(40)
    r.b = UI.Text(r, 11, C.text); r.b:SetPoint("LEFT", 52, 0); r.b:SetPoint("RIGHT", -8, 0)
  end, function(r, e) r.a:SetText(e[1]); r.b:SetText(e[2]) end)
  pg.logList:SetPoint("TOPLEFT", 12, -42); pg.logList:SetPoint("BOTTOMRIGHT", -16, 10)
  pg.logList:SetEmpty("Aún no ha corrido ningún plan.")
  view = view or "plan"
end

local function ShowChips(pg, p)
  local c = pg.chips
  for _, b in ipairs(c.list) do b:Hide() end
  local x, n = 0, 0
  for _, it in ipairs(p and p.items or {}) do
    local k = it.trigger and it.trigger.kind
    if k and k ~= "time" and k ~= "repeat" then
      n = n + 1
      local b = c.list[n]
      if not b then b = UI.Button(c, "", 80, 22, "ghost"); c.list[n] = b end
      local tr = it.trigger
      local lbl = (k == "hp" and ("Vida " .. (tr.value or "?") .. "%")) or (k == "power" and ("Energía " .. (tr.value or "?") .. "%"))
        or (k == "spell" and ((GetSpellInfo(tonumber(tr.spell) or 0)) or ("Hechizo " .. (tr.spell or "?")))) or (k == "yell" and "Grito") or (k == "dbm" and "DBM") or k
      b.text:SetText((it.label ~= "" and it.label .. ": " or "") .. lbl); UI.Fit(b, 20, 60)
      b:SetActive(it.id == selItem)
      b:SetScript("OnClick", function() selItem = it.id; PL.show(pg) end)
      b:ClearAllPoints(); b:SetPoint("LEFT", x, 0); b:Show()
      x = x + b:GetWidth() + 4
    end
  end
  if n == 0 then
    c.none = c.none or UI.Text(c, 10, C.faint)
    c.none:SetPoint("LEFT"); c.none:SetText("Sin asignaciones por vida, energía, hechizo, grito o DBM."); c.none:Show()
  elseif c.none then c.none:Hide() end
end

function PL.show(pg)
  pg = pg or page
  if not pg then return end
  for k, b in pairs(pg.tabs) do b:SetActive(k == view) end
  UI.Shown(pg.vPlan, view == "plan"); UI.Shown(pg.vTpl, view == "tpl"); UI.Shown(pg.vSum, view == "sum")
  if view == "plan" then
    local list = {}
    for _, id in ipairs(mdb().order) do if Plan(id) then list[#list + 1] = Plan(id) end end
    if not cur() then selPlan = list[1] and list[1].id end
    pg.plans:SetData(list)
    local p = cur()
    UI.Shown(pg.right, p ~= nil)
    if not p then return end
    pg.pname:SetText(p.name)
    local h = PlanHash(p)
    local a = mdb().acks[p.id]
    local st = (a and a.hash == h) and ("mandado · " .. U.Count(a.who) .. " lo tienen") or (mdb().sent[p.id] and "|cffffbd42cambiado desde el envío|r" or "sin mandar")
    pg.pinfo:SetText((p.raid ~= "" and p.raid .. " · " or "") .. "PNJ " .. table.concat(p.npcs or {}, ", ") .. " · " .. st
      .. ((mdb().viewAs or "") ~= "" and (" · |cff40dcc8viendo como " .. (mdb().viewAs:gsub("^role:", ""):gsub("^T$", "Tanque"):gsub("^H$", "Sanador"):gsub("^D$", "Daño")) .. "|r") or ""))
    pg.demoBtn.text:SetText(run and run.demo and "Parar" or "Demo")
    tl:Refresh()
    ShowChips(pg, p)
    LayoutForm(pg.form, curItem())
  elseif view == "tpl" then
    pg.tplList:SetData(mdb().templates)
    local t = mdb().templates[pg.selTpl or 0]
    UI.Shown(pg.tplEdit, t ~= nil); UI.Shown(pg.tplDel, t ~= nil)
    if t then pg.tplEdit.edit:SetText(t.text or "") end
  else
    pg.guide:SetHeight(mdb().lead == nil and 100 or 100)
    pg.gb[1]:SetActive(mdb().lead == true); pg.gb[2]:SetActive(mdb().lead == false)
    for _, t in ipairs(pg.sumToggles) do t:Refresh() end
    local rows = {}
    for _, id in ipairs(mdb().order) do
      local p = Plan(id)
      if p and p.enabled and p.share ~= false then
        local a = mdb().acks[id]
        local h = PlanHash(p)
        local have, missing = 0, {}
        P:ForGroup(function(_, name)
          if name ~= P.player then
            if a and a.hash == h and a.who[name] then have = have + 1 else missing[#missing + 1] = name end
          end
        end)
        local total = P:GroupSize() - 1
        rows[#rows + 1] = { p.name .. ("  |cff40dcc8%d/%d confirmados|r"):format(have, math.max(0, total)),
          (a and a.hash ~= h and "|cffffbd42cambiado desde el envío|r · " or "") .. (#missing > 0 and ("Faltan: " .. table.concat(missing, ", ")) or "Lo tiene todo el mundo") }
      end
    end
    for id, p in pairs(mdb().received) do rows[#rows + 1] = { "Recibido: " .. (p.name or "?"), "De " .. (p.owner or "?") .. (mdb().useReceived and "" or " · no se usa") } end
    pg.whoList:SetData(rows)
    pg.logSub:SetText(mdb().logPlan or "")
    pg.logList:SetData(mdb().log or {})
  end
end
P:Listen("PLANS", function() if page and page:IsVisible() then PL.show(page) end end)
P:Listen("PLAN_STOP", function() if page and page:IsVisible() then PL.show(page) end end)

function PL.status()
  local n, on = 0, 0
  for _, id in ipairs(mdb().order) do if Plan(id) then n = n + 1; if Plan(id).enabled then on = on + 1 end end end
  return run and ("en marcha · " .. U.MMSS(Elapsed())) or (on .. "/" .. n .. " planes activos")
end
