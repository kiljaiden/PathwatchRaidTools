--[[ Pathwatch Raid Tools - Modules/Intentos.lua
     Intentos y muertes (ideas de «Raid Log» y «TTK» de Nova Raid Companion, código propio):
     · Cada intento con un jefe: cuándo, cuánto duró, si murió o fue un wipe, con qué vida se quedó y quién murió.
     · Cada muerte de la banda con los últimos golpes recibidos (quién, con qué y cuánto) y el golpe de gracia.
     · Tiempo para matarlo: una ventanita con la vida del jefe y cuánto queda al ritmo de los últimos segundos.
     · Informe de las primeras muertes a la banda y totales por jefe (intentos, muertes y mejor intento). ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local U = P.Util

local I = P:Module({
  key = "intentos", name = "Intentos y muertes", group = "combate", order = 45,
  icon = "Interface\\Icons\\Ability_Rogue_FeignDeath",
  desc = "Intentos por jefe con su duración y resultado, muertes con los últimos golpes y el tiempo estimado para matar al jefe.",
  defaults = { list = {}, keep = 80, hits = 6, ttk = true, ttkWindow = 15, reportChan = "GROUP", reportN = 3 },
})
local function mdb() return P.db.intentos end

-------------------------------------------------------------------------------
-- Últimos golpes de cada uno
-------------------------------------------------------------------------------
local recent = {}   -- [nombre] = { {t, src, spell, amount, overkill, heal}, ... }
local cur          -- intento en marcha
local loose = {}   -- muertes fuera de un intento (para «la última banda»)
local function Push(name, e)
  local r = recent[name]
  if not r then r = {}; recent[name] = r end
  table.insert(r, e)
  while #r > (mdb().hits or 6) do table.remove(r, 1) end
end
local GROUP = 0x7
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, a1, a2, a3, a4, a5)
  if not P:Active("intentos") then return end
  if bit.band(dstFlags or 0, GROUP) == 0 or bit.band(dstFlags or 0, 0x400) == 0 then return end   -- jugadores del grupo
  local t = GetTime()
  if sub == "SWING_DAMAGE" then Push(dstName, { t, srcName or "?", "Cuerpo a cuerpo", a1, a2 })
  elseif sub == "SPELL_DAMAGE" or sub == "SPELL_PERIODIC_DAMAGE" or sub == "RANGE_DAMAGE" then Push(dstName, { t, srcName or "?", a2 or "?", a4, a5, id = a1 })
  elseif sub == "ENVIRONMENTAL_DAMAGE" then Push(dstName, { t, "Entorno", tostring(a1), a2, a3 })
  elseif sub == "SPELL_HEAL" or sub == "SPELL_PERIODIC_HEAL" then Push(dstName, { t, srcName or "?", a2 or "?", a4, 0, heal = true, id = a1 })
  elseif sub == "UNIT_DIED" then
    local u = P:UnitByName(dstName)
    -- fingir muerte no cuenta
    if u and UnitIsFeignDeath and UnitIsFeignDeath(u) then return end
    local d = { name = dstName, class = u and select(2, UnitClass(u)), t = time(), at = cur and (t - cur.t0) or nil, hits = {} }
    for _, h in ipairs(recent[dstName] or {}) do
      d.hits[#d.hits + 1] = { ago = math.floor((t - h[1]) * 10) / 10, src = h[2], spell = h[3], amount = h[4] or 0, over = h[5] or 0, heal = h.heal, id = h.id }
    end
    recent[dstName] = nil
    if cur then table.insert(cur.deaths, d) else table.insert(loose, 1, d); while #loose > 30 do table.remove(loose) end end
    P:Fire("DEATHS")
  end
end)

-------------------------------------------------------------------------------
-- Intentos
-------------------------------------------------------------------------------
local samples = {}
local function BossUnit()
  if not cur then return end
  for _, u in ipairs({ "boss1", "target", "focus", "targettarget", "raid1target", "party1target" }) do
    if UnitExists(u) and not UnitIsPlayer(u) then
      local npc = P.NpcID(UnitGUID(u))
      if (cur.cid and npc == cur.cid) or (not cur.cid and UnitName(u) == cur.boss) or (u == "boss1") then return u end
    end
  end
  -- alguien de la banda lo tiene en el objetivo
  local found
  P:ForGroup(function(unit)
    if found then return end
    local tu = unit .. "target"
    if UnitExists(tu) and ((cur.cid and P.NpcID(UnitGUID(tu)) == cur.cid) or UnitName(tu) == cur.boss) then found = tu end
  end)
  return found
end

local ttkPanel
local function Panel()
  if ttkPanel then return ttkPanel end
  ttkPanel = UI.Floating("ttk", { title = "Tiempo para matarlo", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", width = 200, maxRows = 3,
    point = { "TOP", "TOP", 0, -140 }, tip = { "Vida del jefe y lo que queda al ritmo de los últimos segundos." }, empty = "Sin jefe." })
  return ttkPanel
end

local function Tick()
  if not cur then return end
  local u = BossUnit()
  local el = GetTime() - cur.t0
  local lines = { { "Combate", U.MMSS(el) } }
  if u then
    local hp, max = UnitHealth(u), math.max(1, UnitHealthMax(u))
    cur.hp = hp / max * 100
    table.insert(samples, { GetTime(), hp })
    while #samples > 2 and samples[1][1] < GetTime() - (mdb().ttkWindow or 15) do table.remove(samples, 1) end
    lines[#lines + 1] = { UnitName(u), ("%.1f%%"):format(cur.hp), 1, 0.4, 0.4, value = cur.hp / 100 }
    if #samples >= 3 then
      local dt, dh = samples[#samples][1] - samples[1][1], samples[1][2] - samples[#samples][2]
      if dt > 2 and dh > 0 then lines[#lines + 1] = { "Queda", U.MMSS(hp / (dh / dt)), 0.25, 0.86, 0.78 } end
    end
  end
  if mdb().ttk and ttkPanel and ttkPanel:IsShown() then ttkPanel:SetLines(lines) end
end

P:Listen("BOSS_PULL", function(name, cid)
  if not P:Active("intentos") then return end
  local zone, _, size, heroic = P:InstanceInfo()
  cur = { boss = name or "Jefe", cid = cid, zone = zone, size = size, heroic = heroic, start = time(), t0 = GetTime(), deaths = {} }
  wipe(samples)
  if mdb().ttk then Panel():Open() end
  cur.ticker = P:Every(1, Tick)
end)
local function Finish(result)
  local c = cur; cur = nil
  if not c then return end
  if c.ticker then c.ticker:Cancel() end
  c.ticker, c.t0 = nil, nil
  c.dur = time() - c.start
  c.result = result
  if result == "kill" then c.hp = 0 end
  if c.dur < 5 and #c.deaths == 0 then return end
  table.insert(mdb().list, 1, c)
  while #mdb().list > (mdb().keep or 80) do table.remove(mdb().list) end
  if ttkPanel then P:After(4, function() if not cur and ttkPanel then ttkPanel:Close() end end) end
  local n = #c.deaths
  P:Log("Interface\\Icons\\Ability_Rogue_FeignDeath", ("%s: %s en %s, %d %s"):format(c.boss, result == "kill" and "muerto" or ("wipe al " .. math.floor(c.hp or 100) .. "%"), U.MMSS(c.dur), n, n == 1 and "muerte" or "muertes"))
  P:Fire("ATTEMPTS")
end
P:Listen("BOSS_KILL", function() Finish("kill") end)
P:Listen("BOSS_WIPE", function() Finish("wipe") end)

local function Big(n) n = n or 0; if n >= 1000 then return ("%.1fk"):format(n / 1000) end return tostring(n) end
local function Killer(d)
  for i = #d.hits, 1, -1 do local h = d.hits[i]; if not h.heal then return h end end
end
function I:Report(a)
  a = a or mdb().list[1]
  if not a then P:Print("no hay intentos apuntados.") return end
  local parts = {}
  for i = 1, math.min(mdb().reportN or 3, #a.deaths) do
    local d = a.deaths[i]
    local k = Killer(d)
    parts[#parts + 1] = ("%d. %s (%s%s)"):format(i, d.name, k and (k.spell .. " " .. Big(k.amount)) or "?", d.at and (" a " .. U.MMSS(d.at)) or "")
  end
  if #parts == 0 then P:Say(("%s: sin muertes."):format(a.boss), mdb().reportChan) return end
  P:Say(("%s · primeras muertes: %s"):format(a.boss, table.concat(parts, " ")), mdb().reportChan)
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local page, selA, selD
function I.build(pg)
  page = pg
  local left = UI.Card(pg, "Intentos", "Interface\\Icons\\Ability_Rogue_FeignDeath")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(300)
  pg.sum = left.sub
  pg.att = UI.List(left, 40, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 10, -6); r.t:SetPoint("RIGHT", -60, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 10, 6); r.s:SetPoint("RIGHT", -60, 0)
    r.res = UI.Text(r, 11, C.text); r.res:SetPoint("RIGHT", -10, 0); r.res:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function(self) selA = self.index; selD = 1; I.show(pg) end)
  end, function(r, a, i)
    r.t:SetText(a.boss)
    r.s:SetText(date("%d/%m %H:%M", a.start) .. " · " .. U.MMSS(a.dur) .. " · " .. #a.deaths .. " muertes")
    r.res:SetText(a.result == "kill" and "|cff5cdb75Muerto|r" or ("|cffff6666" .. math.floor(a.hp or 100) .. "%|r"))
    r:SetSelected(i == selA)
  end)
  pg.att:SetPoint("TOPLEFT", 12, -42); pg.att:SetPoint("BOTTOMRIGHT", -16, 50)
  pg.att:SetEmpty("Aún no hay intentos.\nSe apuntan solos en cada jefe.")
  local lb = UI.ButtonRow(left, {
    { "Tiempo", "ghost", function() mdb().ttk = not mdb().ttk; if mdb().ttk then Panel():Open() elseif ttkPanel then ttkPanel:Close() end; I.show(pg) end,
      { "Tiempo para matarlo", "Muestra u oculta la ventanita con la vida del jefe y el tiempo que queda." } },
    { "Borrar", "danger", function() UI.Confirm("¿Borrar todos los intentos?", function() wipe(mdb().list); selA = nil; I.show(pg) end) end },
  }, 24)
  lb[1]:SetPoint("BOTTOMLEFT", 12, 14)
  pg.ttkBtn = lb[1]

  local mid = UI.Card(pg, "Muertes")
  mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0); mid:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 12, 0); mid:SetWidth(240)
  pg.midSub = mid.sub
  pg.deaths = UI.List(mid, 34, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 10, -4); r.t:SetPoint("RIGHT", -10, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 10, 4); r.s:SetPoint("RIGHT", -10, 0)
    r:SetScript("OnClick", function(self) selD = self.index; I.show(pg) end)
  end, function(r, d, i)
    r.t:SetText(("%d. %s"):format(i, P:ColorName(d.name, d.class)))
    local k = Killer(d)
    r.s:SetText((d.at and (U.MMSS(d.at) .. " · ") or "") .. (k and (k.spell .. " de " .. k.src) or "sin golpes apuntados"))
    r:SetSelected(i == selD)
  end)
  pg.deaths:SetPoint("TOPLEFT", 12, -42); pg.deaths:SetPoint("BOTTOMRIGHT", -16, 50)
  pg.deaths:SetEmpty("Nadie murió.")
  local rb = UI.Button(mid, "Informar a la banda", 150, 24, "ghost", function() I:Report(mdb().list[selA or 1]) end)
  rb:SetPoint("BOTTOMLEFT", 12, 14)
  rb.tip = { "Informar", "Manda al grupo las primeras muertes de este intento con lo que las mató." }

  local right = UI.Card(pg, "Últimos golpes")
  right:SetPoint("TOPLEFT", mid, "TOPRIGHT", 12, 0); right:SetPoint("BOTTOMRIGHT")
  pg.hitsSub = right.sub
  pg.hits = UI.List(right, 22, function(r)
    r.a = UI.Text(r, 10, C.faint); r.a:SetPoint("LEFT", 8, 0); r.a:SetWidth(44)
    r.b = UI.Text(r, 11, C.text); r.b:SetPoint("LEFT", 54, 0); r.b:SetPoint("RIGHT", -80, 0)
    r.c = UI.Text(r, 11, C.text); r.c:SetPoint("RIGHT", -8, 0); r.c:SetJustifyH("RIGHT")
  end, function(r, h)
    r.a:SetText("-" .. h.ago .. " s")
    r.b:SetText((h.id and ("|T" .. (select(3, GetSpellInfo(h.id)) or "") .. ":0|t ") or "") .. h.spell .. " |cff8c99a8(" .. h.src .. ")|r")
    if h.heal then r.c:SetText("|cff5cdb75+" .. Big(h.amount) .. "|r")
    else r.c:SetText("|cffff6666-" .. Big(h.amount) .. "|r" .. ((h.over or 0) > 0 and (" |cffffbd42(" .. Big(h.over) .. " de más)|r") or "")) end
  end)
  pg.hits:SetPoint("TOPLEFT", 12, -42); pg.hits:SetPoint("BOTTOMRIGHT", -16, 12)
  pg.hits:SetEmpty("Elige una muerte.")
end
function I.show(pg)
  pg = pg or page
  if not pg then return end
  local list = mdb().list
  if selA and not list[selA] then selA = nil end
  selA = selA or (list[1] and 1)
  pg.att:SetData(list)
  pg.ttkBtn:SetActive(mdb().ttk)
  local kills, wipes = 0, 0
  for _, a in ipairs(list) do if a.result == "kill" then kills = kills + 1 else wipes = wipes + 1 end end
  pg.sum:SetText(("%d muertos · %d wipes"):format(kills, wipes))
  local a = selA and list[selA]
  pg.deaths:SetData(a and a.deaths or {})
  pg.midSub:SetText(a and a.boss or "")
  local d = a and a.deaths[selD or 1]
  pg.hits:SetData(d and d.hits or {})
  pg.hitsSub:SetText(d and d.name or "")
end
P:Listen("ATTEMPTS", function() if page and page:IsVisible() then I.show(page) end end)
P:Slash({ "muertes", "deaths" }, "informa de las primeras muertes del último intento", function() I:Report() end)
function I.status()
  if cur then return "en combate · " .. U.MMSS(GetTime() - (cur.t0 or GetTime())) end
  return #mdb().list .. " intentos"
end
