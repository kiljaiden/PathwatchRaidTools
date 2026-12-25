--[[ Pathwatch Raid Tools - Modules/Utiles.lua
     Útiles de banda (ideas de Nova Raid Companion, código propio):
     · Brujo: mensaje al poner el pozo de almas, al invocar (con el nombre) y al poner la piedra de alma.
     · Líder: anuncia los festines, calderos y robots de reparación que pone la banda.
     · Al liberar el espíritu con el jefe aún vivo, pide confirmación.
     · Avisos propios: durabilidad baja, poca munición y gema meta sin activar (al entrar y en el pase de lista).
     · Registro de combate automático en bandas (y mazmorras si quieres).
     · Aviso grande en el centro cuando alguien saca el tren de juguete en una banda.
     · Ventana de tiradas: quién ha tirado los dados, ordenado, con los empates y los repetidos marcados. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

local UT = P:Module({
  key = "utiles", name = "Útiles de banda", group = "banda", order = 40,
  icon = "Interface\\Icons\\INV_Misc_EngGizmos_30",
  desc = "Mensajes de brujo, festines del líder, aviso al liberar, durabilidad, munición, gema meta, registro de combate, tren de juguete y tiradas.",
  defaults = {
    wellMsg = true, wellText = "Pozo de almas listo: ¡coged piedras de salud!", wellChan = "GROUP",
    summonMsg = true, summonText = "Invocando a {objetivo}: haced clic en el portal, por favor.", summonChan = "GROUP",
    ssMsg = true, ssText = "Piedra de alma en {objetivo}.", ssChan = "GROUP", ssWhisper = true,
    feastLead = false, feastChan = "RAID",
    release = true, dura = true, duraMin = 25, ammo = true, ammoMin = 500, meta = true,
    combatLog = false, combatLogDungeons = false,
    train = true,
    rolls = true, rollsAuto = true, rollsKeep = 60, rollsGap = 15,
  },
})
local function mdb() return P.db.utiles end
P.Utiles = UT
local function Fill(t, target) return (t or ""):gsub("{objetivo}", target or "?"):gsub("{yo}", P.player) end
local function Center(msg, r, g, b)
  RaidNotice_AddMessage(RaidWarningFrame, msg, { r = r or 1, g = g or 0.3, b = b or 0.3 })
  PlaySoundFile("Sound\\Interface\\RaidWarning.wav")
end

-------------------------------------------------------------------------------
-- Brujo y líder
-------------------------------------------------------------------------------
local SS = { [47883] = true, [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true, [27239] = true, [47884] = true }
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, _, srcName, srcFlags, _, dstName, _, spellId, spellName)
  if not P:Active("utiles") then return end
  local d = mdb()
  if srcName == P.player then
    if sub == "SPELL_CAST_SUCCESS" and SS[spellId] and d.ssMsg then
      P:Say(Fill(d.ssText, dstName), d.ssChan)
      if d.ssWhisper and dstName and dstName ~= P.player then SendChatMessage("Pathwatch > Te he puesto la piedra de alma.", "WHISPER", nil, dstName) end
    elseif (sub == "SPELL_CAST_SUCCESS" or sub == "SPELL_CREATE") and D.EVENT_SPELLS[spellId] == "soulwell" and d.wellMsg then
      P:Say(Fill(d.wellText), d.wellChan)
    end
  end
  if sub == "SPELL_CAST_SUCCESS" and bit.band(srcFlags or 0, 0x7) > 0 then
    local cat = D.EVENT_SPELLS[spellId]
    if (cat == "feast" or cat == "repair") and d.feastLead and P:IsPromoted() and srcName ~= P.player then
      P:Say(("%s ha puesto %s."):format(srcName, GetSpellLink(spellId) or spellName), d.feastChan)
    elseif cat == "train" and d.train and select(2, IsInInstance()) == "raid" then
      Center(("¡%s ha sacado el tren de juguete!"):format(srcName or "?"))
    end
  end
end)
-- invocación: el objetivo se sabe al empezar a lanzar
P:On("UNIT_SPELLCAST_SENT", function(unit, spell, _, target)
  if unit ~= "player" or not P:Active("utiles") or not mdb().summonMsg then return end
  if spell == GetSpellInfo(698) then P:Say(Fill(mdb().summonText, (target and target ~= "") and target or UnitName("target")), mdb().summonChan) end
end)

-------------------------------------------------------------------------------
-- Liberar con el jefe vivo
-------------------------------------------------------------------------------
local bossAlive
P:Listen("BOSS_PULL", function(name) bossAlive = name or true end)
P:Listen("BOSS_KILL", function() bossAlive = nil end)
P:Listen("BOSS_WIPE", function() bossAlive = nil end)
P:On("PLAYER_REGEN_ENABLED", function() P:After(5, function()
  local any = UnitAffectingCombat("player")
  P:ForGroup(function(u) if UnitAffectingCombat(u) then any = true end end)
  if not any then bossAlive = nil end
end) end)
P:OnLoad(function()
  local dlg = StaticPopupDialogs and StaticPopupDialogs.DEATH
  if not dlg or dlg.pathwatch then return end
  dlg.pathwatch = true
  local orig = dlg.OnAccept
  dlg.OnAccept = function(self, ...)
    if P:Active("utiles") and mdb().release and bossAlive and IsInInstance() then
      local who = type(bossAlive) == "string" and bossAlive or "el jefe"
      UI.Confirm(("%s sigue vivo y pueden resucitarte. ¿Liberar el espíritu igualmente?"):format(who), function() bossAlive = nil; RepopMe() end)
      return true   -- deja abierta la ventana de muerte
    end
    if orig then return orig(self, ...) end
  end
end)

-------------------------------------------------------------------------------
-- Durabilidad, munición y gema meta
-------------------------------------------------------------------------------
function UT:Check(loud)
  local d = mdb()
  local out = {}
  if d.dura then
    local worst = 1
    for slot = 1, 18 do local c, m = GetInventoryItemDurability(slot); if c and m and m > 0 then worst = math.min(worst, c / m) end end
    if worst * 100 < d.duraMin then out[#out + 1] = ("Durabilidad baja: %d%%. Repara antes de seguir."):format(worst * 100) end
  end
  if d.ammo and select(2, UnitClass("player")) == "HUNTER" then
    local n = GetInventoryItemCount("player", 0) or 0
    if GetInventoryItemLink("player", 0) and n < d.ammoMin then out[#out + 1] = ("Poca munición: %d."):format(n)
    elseif not GetInventoryItemLink("player", 0) then out[#out + 1] = "No llevas munición equipada." end
  end
  if d.meta then
    local i = P:MyInfo()
    if i and i.meta == false then out[#out + 1] = "Tu gema meta no está activa (revisa los colores de las demás gemas)." end
  end
  for _, m in ipairs(out) do P:Print("|cffffbd42" .. m .. "|r"); if loud then Center(m, 1, 0.74, 0.26) end end
  if #out == 0 and loud == "test" then P:Print("todo en orden: durabilidad, munición y gema meta.") end
  return out
end
local lastZoneCheck = 0
P:On("PLAYER_ENTERING_WORLD", function()
  P:After(6, function()
    if not P:Active("utiles") then return end
    local inside, kind = IsInInstance()
    if inside and (kind == "raid" or kind == "party") and GetTime() - lastZoneCheck > 300 then lastZoneCheck = GetTime(); UT:Check(true) end
    UT:CombatLog()
  end)
end)
P:On("ZONE_CHANGED_NEW_AREA", function() P:After(3, function() if P:Active("utiles") then UT:CombatLog() end end) end)
P:On("READY_CHECK", function() if P:Active("utiles") then UT:Check(true) end end)

-------------------------------------------------------------------------------
-- Registro de combate automático
-------------------------------------------------------------------------------
local weStarted
function UT:CombatLog()
  local d = mdb()
  if not d.combatLog then return end
  local inside, kind = IsInInstance()
  local want = inside and (kind == "raid" or (kind == "party" and d.combatLogDungeons))
  if want and not LoggingCombat() then LoggingCombat(true); weStarted = true; P:Print("registro de combate activado (WoWCombatLog.txt).")
  elseif not want and weStarted and LoggingCombat() then LoggingCombat(false); weStarted = nil; P:Print("registro de combate desactivado.") end
end

-------------------------------------------------------------------------------
-- Tiradas
-------------------------------------------------------------------------------
local rolls, panel, rollTimer = {}, nil, nil
local ROLL = RANDOM_ROLL_RESULT and RANDOM_ROLL_RESULT:gsub("([%(%)%-])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
local function Panel()
  if panel then return panel end
  panel = UI.Floating("tiradas", {
    title = "Tiradas", icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", width = 220, maxRows = 15, point = { "CENTER", "CENTER", -300, 100 },
    tip = { "Quién ha tirado los dados.", "Verde: la más alta; naranja: empate; rojo: ha tirado más de una vez o fuera de 1-100." },
    menu = function(_, items)
      items[#items + 1] = { text = "Vaciar", func = function() wipe(rolls); UT:DrawRolls() end }
      items[#items + 1] = { text = "Anunciar el ganador", func = function() UT:AnnounceRoll() end }
    end,
    empty = "Nadie ha tirado todavía.",
  })
  function panel:Refresh() UT:DrawRolls() end
  return panel
end
local function Sorted()
  local list, seen, count = {}, {}, {}
  for _, r in ipairs(rolls) do count[r.name] = (count[r.name] or 0) + 1 end
  for _, r in ipairs(rolls) do if not seen[r.name] then seen[r.name] = true; list[#list + 1] = r end end
  table.sort(list, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.t < b.t end)
  return list, count
end
function UT:DrawRolls()
  local p = Panel()
  local list, count = Sorted()
  local lines = {}
  local top = list[1] and list[1].value
  local ties = 0
  for _, r in ipairs(list) do if r.value == top then ties = ties + 1 end end
  for i, r in ipairs(list) do
    local bad = count[r.name] > 1 or r.min ~= 1 or r.max ~= 100
    local col = bad and { 1, 0.4, 0.4 } or (r.value == top and (ties > 1 and { 1, 0.74, 0.26 } or { 0.36, 0.86, 0.46 }) or { 0.85, 0.88, 0.92 })
    local u = P:UnitByName(r.name)
    lines[#lines + 1] = { P:ColorName(r.name, u and select(2, UnitClass(u))) .. (bad and " |cffff6666*|r" or ""), tostring(r.value), col[1], col[2], col[3],
      tip = { r.name, ("%d (%d-%d)"):format(r.value, r.min, r.max), count[r.name] > 1 and ("Ha tirado %d veces: vale la primera."):format(count[r.name]) or nil } }
  end
  p:SetLines(lines)
  p.head.right:SetText(#list > 0 and tostring(#list) or "")
end
function UT:AnnounceRoll()
  local list = Sorted()
  if not list[1] then return end
  local ties = {}
  for _, r in ipairs(list) do if r.value == list[1].value then ties[#ties + 1] = r.name end end
  if #ties > 1 then P:Say(("Empate a %d: %s. ¡Volved a tirar!"):format(list[1].value, table.concat(ties, ", ")), "GROUP")
  else P:Say(("Gana %s con %d."):format(list[1].name, list[1].value), "GROUP") end
end
-- (3.0.1) Ronda nueva: se vacían las tiradas de la anterior (antes se quedaban hasta 60 s sin tiradas y, como vale
-- la primera de cada uno, en el objeto siguiente seguía saliendo la tirada vieja)
local lastRoll, roundAt = 0, 0
function UT:NewRound()
  roundAt = GetTime()
  if #rolls == 0 then return end
  wipe(rolls)
  if rollTimer then rollTimer:Cancel(); rollTimer = nil end
  if panel then UT:DrawRolls() end
end
-- botín nuevo: ventana de botín, tirada del juego o un objeto anunciado por el líder, un ayudante o el maestro despojador
local lastLoot
P:On("LOOT_OPENED", function()
  local t = {}
  for s = 1, GetNumLootItems() do t[#t + 1] = GetLootSlotLink(s) or "" end
  local sig = table.concat(t, ";")
  if GetNumLootItems() > 0 and sig ~= lastLoot then UT:NewRound() end   -- el mismo cadáver reabierto no cuenta
  lastLoot = sig
end)
P:On("START_LOOT_ROLL", function() if GetTime() - roundAt > 2 then UT:NewRound() end end)
local function Announcer(sender)
  if not sender or sender == "" then return false end
  local method, mlParty, mlRaid = GetLootMethod()
  if method == "master" then
    local ml = (mlRaid and UnitName("raid" .. mlRaid)) or (mlParty == 0 and P.player) or (mlParty and UnitName("party" .. mlParty))
    if ml == sender then return true end
  end
  for i = 1, GetNumRaidMembers() do
    local n, rank = GetRaidRosterInfo(i)
    if n == sender then return rank and rank > 0 end
  end
  return false
end
for _, ev in ipairs({ "CHAT_MSG_RAID_WARNING", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_PARTY" }) do
  P:On(ev, function(msg, sender)
    if not msg or not msg:find("|Hitem:", 1, true) then return end
    if ev == "CHAT_MSG_RAID_WARNING" or ev:find("_LEADER$") or Announcer(sender) then UT:NewRound() end
  end)
end
P:On("CHAT_MSG_SYSTEM", function(msg)
  if not ROLL or not P:Active("utiles") or not mdb().rolls then return end
  local name, value, min, max = msg:match(ROLL)
  if not name then return end
  -- una pausa larga entre tiradas también abre ronda nueva
  if #rolls > 0 and GetTime() - lastRoll > (mdb().rollsGap or 15) then wipe(rolls) end
  lastRoll = GetTime()
  table.insert(rolls, { name = name, value = tonumber(value), min = tonumber(min), max = tonumber(max), t = GetTime() })
  if mdb().rollsAuto and P:InGroup() then Panel():Open() end
  UT:DrawRolls()
  -- se vacía sola tras un rato sin tiradas
  if rollTimer then rollTimer:Cancel() end
  rollTimer = P:After(mdb().rollsKeep or 60, function() wipe(rolls); if panel then UT:DrawRolls() end end)
end)
P:Slash({ "tiradas", "rolls" }, "abre la ventana de tiradas", function() Panel():Toggle(); UT:DrawRolls() end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local CHANS = { { "SELF", "Solo en mi chat" }, { "SAY", "Decir" }, { "GROUP", "Grupo o banda" }, { "RAID", "Banda" }, { "RAID_WARNING", "Aviso de banda" } }
function UT.build(page)
  page.ctl = {}
  local sf = UI.Scroll(page); sf:SetPoint("TOPLEFT"); sf:SetPoint("BOTTOMRIGHT", -10, 0)
  local body = sf.child
  local y = 0
  local function card(title, icon, h)
    local c = UI.Card(body, title, icon); c:SetPoint("TOPLEFT", 0, -y); c:SetPoint("RIGHT"); c:SetHeight(h)
    y = y + h + 12
    return c
  end
  local function toggle(c, x, yy, key, label, w)
    local t = UI.Toggle(c, label, nil, function() return mdb()[key] end, function(v) mdb()[key] = v end)
    t:SetPoint("TOPLEFT", x, yy); t:SetWidth(w or 280); page.ctl[#page.ctl + 1] = t
  end
  local function choice(c, x, yy, key, w)
    local ch = UI.Choice(c, w or 150, CHANS, function() return mdb()[key] end, function(v) mdb()[key] = v end)
    ch:SetPoint("TOPLEFT", x, yy); page.ctl[#page.ctl + 1] = ch
  end
  local function text(c, x, yy, key, w)
    local e = UI.Edit(c, w or 330, 24); e:SetPoint("TOPLEFT", x, yy)
    e.onCommit = function(ed) mdb()[key] = ed:GetText() end
    e.key = key; page.edits = page.edits or {}; page.edits[#page.edits + 1] = e
  end
  local w = card("Mensajes de brujo", "Interface\\Icons\\Spell_Shadow_Shadesofdarkness", 150)
  for k, row in ipairs({ { "wellMsg", "Pozo de almas", "wellText", "wellChan" }, { "summonMsg", "Ritual de invocación", "summonText", "summonChan" }, { "ssMsg", "Piedra de alma", "ssText", "ssChan" } }) do
    local yy = -42 - (k - 1) * 32
    toggle(w, 16, yy, row[1], row[2], 190); text(w, 210, yy, row[3]); choice(w, 550, yy, row[4])
  end
  toggle(w, 710, -106, "ssWhisper", "Susurrar", 110)
  local l = card("Líder y banda", "Interface\\Icons\\INV_Misc_Food_95_Gumbo", 100)
  toggle(l, 16, -44, "feastLead", "Anunciar festines, calderos y robots (si eres líder o ayudante)", 470); choice(l, 550, -44, "feastChan")
  toggle(l, 16, -70, "train", "Aviso grande con el tren de juguete en bandas", 470)
  local a = card("Avisos para ti", "Interface\\Icons\\Trade_BlackSmithing", 180)
  toggle(a, 16, -44, "release", "Confirmar antes de liberar con el jefe vivo", 380)
  toggle(a, 16, -72, "dura", "Durabilidad baja", 200)
  local s1 = UI.Slider(a, 160, 5, 75, 5, mdb().duraMin, function(v) mdb().duraMin = v end, function(v) return v .. "%" end); s1:SetPoint("TOPLEFT", 230, -76)
  toggle(a, 16, -102, "ammo", "Poca munición (cazadores)", 200)
  local s2 = UI.Slider(a, 160, 100, 2000, 100, mdb().ammoMin, function(v) mdb().ammoMin = v end); s2:SetPoint("TOPLEFT", 230, -106)
  toggle(a, 16, -132, "meta", "Gema meta sin activar", 200)
  local cb = UI.Button(a, "Comprobar ahora", 130, 24, "ghost", function() UT:Check("test") end); cb:SetPoint("TOPRIGHT", -14, -10)
  local cl = card("Registro de combate", "Interface\\Icons\\INV_Misc_Note_02", 100)
  toggle(cl, 16, -44, "combatLog", "Activarlo solo al entrar en una banda", 330)
  toggle(cl, 370, -44, "combatLogDungeons", "También en mazmorras", 250)
  local hint = UI.Text(cl, 10, C.dim); hint:SetPoint("TOPLEFT", 16, -74); hint:SetText("Guarda Logs\\WoWCombatLog.txt para subirlo a webs de análisis. Se apaga al salir si lo encendimos nosotros.")
  local r = card("Tiradas", "Interface\\Buttons\\UI-GroupLoot-Dice-Up", 110)
  toggle(r, 16, -44, "rolls", "Apuntar las tiradas de dados", 260)
  toggle(r, 300, -44, "rollsAuto", "Abrir la ventana al tirar alguien", 300)
  local ob = UI.Button(r, "Abrir", 80, 24, "ghost", function() Panel():Toggle(); UT:DrawRolls() end); ob:SetPoint("TOPRIGHT", -14, -10)
  local lk = UI.Label(r, "Vaciar tras (segundos)"); lk:SetPoint("TOPLEFT", 16, -76)
  local s3 = UI.Slider(r, 160, 15, 300, 15, mdb().rollsKeep, function(v) mdb().rollsKeep = v end); s3:SetPoint("TOPLEFT", 200, -78)
  local lg = UI.Label(r, "Ronda nueva tras una pausa de"); lg:SetPoint("TOPLEFT", 400, -76)
  local s4 = UI.Slider(r, 140, 5, 60, 5, mdb().rollsGap or 15, function(v) mdb().rollsGap = v end); s4:SetPoint("TOPLEFT", 620, -78)
  sf:SetContentHeight(y)
end
function UT.show(page)
  for _, c in ipairs(page.ctl) do c:Refresh() end
  for _, e in ipairs(page.edits or {}) do e:SetText(mdb()[e.key] or "") end
end
function UT.status() return mdb().release and "aviso al liberar activo" or "activo" end
