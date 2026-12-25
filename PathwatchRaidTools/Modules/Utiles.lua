--[[ Pathwatch Raid Tools - Modules/Utiles.lua
     Útiles de banda (ideas de Nova Raid Companion, código propio):
     · Brujo: mensaje al poner el pozo de almas, al invocar (con el nombre) y al poner la piedra de alma.
     · Líder: anuncia los festines, calderos y robots de reparación que pone la banda.
     · Al liberar el espíritu con el jefe aún vivo, pide confirmación.
     · Avisos propios: durabilidad baja, poca munición y gema meta sin activar (al entrar y en el pase de lista).
     · Registro de combate automático en bandas (y mazmorras si quieres).
     · Aviso grande en el centro cuando alguien saca el tren de juguete en una banda.
     · Ventana de dados: qué objeto se tira, quién va ganando, la lista por puesto y los botones de tirar. ]]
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
-- Tiradas (3.1.0): qué objeto se tira, quién va ganando dicho con palabras, la lista por puesto y los botones de tirar.
--   Principal 1-100, Secundaria 1-99, Codicia 1-98 (como Raid Roll Remix): manda la categoría y luego el número.
--   Vale la primera tirada de cada uno; con otros números no cuenta y se dice por qué.
-------------------------------------------------------------------------------
local rolls, panel, rollTimer, item, auto = {}, nil, nil, nil, nil
local ROLL = RANDOM_ROLL_RESULT and RANDOM_ROLL_RESULT:gsub("([%(%)%-])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
local CAT = { [100] = { 1, "Principal" }, [99] = { 2, "Secundaria" }, [98] = { 3, "Codicia" } }
local function Cat(r) return r.min == 1 and CAT[r.max] or nil end

-- Desempate: quien empata arriba vuelve a tirar y sus tiradas nuevas se guardan aparte (e.des) para comparar en orden.
local function Cmp(a, b)                       -- > 0 si a va delante
  local x, y = a.cat and a.cat[1] or 9, b.cat and b.cat[1] or 9
  if x ~= y then return y - x end
  if a.value ~= b.value then return a.value - b.value end
  for i = 1, math.max(#a.des, #b.des) do
    local u, v = a.des[i] or 0, b.des[i] or 0
    if u ~= v then return u - v end
  end
  return 0
end
--- ¿Le toca tirar el desempate? Sí, si está empatado arriba o si otro con su mismo número ya lo ha tirado.
local function Breaks(e, list)
  if not e.cat then return false end
  local more, rival = false, false
  for _, o in ipairs(list) do if o ~= e and o.cat then
    if o.cat[1] < e.cat[1] or (o.cat == e.cat and o.value > e.value) then return false end
    if o.cat == e.cat and o.value == e.value then rival = true; if #o.des > #e.des or Cmp(o, e) == 0 then more = true end end
  end end
  return rival and more
end

--- Lista ordenada (una entrada por jugador), quién va primero (varios si empatan) y si hay más de una categoría.
local function Sorted()
  local list, by, cats, mixed = {}, {}, nil, false
  for _, r in ipairs(rolls) do
    local e = by[r.name]
    -- si la primera no valía (otros números), cuenta la primera que sí valga
    if not e then e = { name = r.name, value = r.value, min = r.min, max = r.max, t = r.t, cat = Cat(r), n = 1, des = {} }; by[r.name] = e; list[#list + 1] = e
    elseif Cat(r) and Breaks(e, list) then e.des[#e.des + 1] = r.value
    else
      e.n = e.n + 1
      if not e.cat and Cat(r) then e.value, e.min, e.max, e.t, e.cat, e.n = r.value, r.min, r.max, r.t, Cat(r), 1 end
    end
  end
  table.sort(list, function(a, b)
    local c = Cmp(a, b)
    if c ~= 0 then return c > 0 end
    return a.t < b.t
  end)
  local top, first = {}, list[1]
  for _, e in ipairs(list) do
    if e.cat then if cats and cats ~= e.cat then mixed = true end; cats = cats or e.cat end
    if first.cat and e.cat and Cmp(e, first) == 0 then top[#top + 1] = e end
  end
  return list, top, mixed, by
end

local function Named(name)
  local u = P:UnitByName(name)
  return P:ColorName(name, u and select(2, UnitClass(u)))
end

local BODY, ROWH = 102, 21
local function Row(p, i)
  local r = p.filas[i]
  if r then return r end
  r = CreateFrame("Frame", nil, p); r:SetHeight(ROWH - 1)
  r:SetPoint("TOPLEFT", 6, -BODY - (i - 1) * ROWH); r:SetPoint("RIGHT", -6, 0)
  r.bg = UI.Tex(r, "BACKGROUND", C.card, 0.7); r.bg:SetAllPoints()
  r.pos = UI.Text(r, 11, C.dim); r.pos:SetPoint("LEFT", 4, 0); r.pos:SetWidth(18); r.pos:SetJustifyH("RIGHT")
  r.v = UI.Text(r, 15, C.text, nil, nil, UI.NUM); r.v:SetPoint("RIGHT", -8, 0); r.v:SetWidth(34); r.v:SetJustifyH("RIGHT")
  r.note = UI.Text(r, 10, C.dim); r.note:SetPoint("RIGHT", r.v, "LEFT", -4, 0); r.note:SetJustifyH("RIGHT")
  r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 28, 0); r.n:SetPoint("RIGHT", r.note, "LEFT", -4, 0); r.n:SetHeight(14); r.n:SetJustifyH("LEFT")
  p.filas[i] = r
  return r
end

local function Panel()
  if panel then return panel end
  panel = UI.Floating("tiradas", {
    title = "Dados", icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", width = 290, maxRows = 10, point = { "CENTER", "CENTER", -300, 100 },
    menu = function(_, items)
      items[#items + 1] = { text = "Empezar de nuevo", func = function() UT:NewRound() end }
      items[#items + 1] = { text = "Decir quién gana", func = function() UT:AnnounceRoll() end }
    end,
  })
  local p = panel
  if p.d.width < 290 then p.d.width = 290; p:SetWidth(290) end      -- la de antes era más estrecha
  p.empty:SetText(""); p.filas = {}
  -- qué se tira
  p.obj = CreateFrame("Button", nil, p); p.obj:SetPoint("TOPLEFT", 6, -25); p.obj:SetPoint("RIGHT", -6, 0); p.obj:SetHeight(32)
  p.obj.icon = p.obj:CreateTexture(nil, "ARTWORK"); p.obj.icon:SetSize(30, 30); p.obj.icon:SetPoint("LEFT"); p.obj.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  p.obj.t = UI.Text(p.obj, 12, C.text); p.obj.t:SetPoint("TOPLEFT", p.obj.icon, "TOPRIGHT", 7, -2); p.obj.t:SetPoint("RIGHT"); p.obj.t:SetHeight(14); p.obj.t:SetJustifyH("LEFT")
  p.obj.s = UI.Text(p.obj, 10, C.dim); p.obj.s:SetPoint("BOTTOMLEFT", p.obj.icon, "BOTTOMRIGHT", 7, 2)
  p.obj:SetScript("OnEnter", function(s) if item then GameTooltip:SetOwner(s, "ANCHOR_LEFT"); GameTooltip:SetHyperlink(item); GameTooltip:Show() end end)
  p.obj:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- quién va ganando
  p.res = CreateFrame("Frame", nil, p); p.res:SetPoint("TOPLEFT", 6, -61); p.res:SetPoint("RIGHT", -6, 0); p.res:SetHeight(37)
  p.res.bg = UI.Tex(p.res, "BACKGROUND", C.card, 1); p.res.bg:SetAllPoints()
  p.res.bar = UI.Tex(p.res, "BORDER", C.good, 1); p.res.bar:SetPoint("TOPLEFT"); p.res.bar:SetPoint("BOTTOMLEFT"); p.res.bar:SetWidth(3)
  p.res.l = UI.Text(p.res, 10, C.dim); p.res.l:SetPoint("TOPLEFT", 10, -5)
  p.res.t = UI.Text(p.res, 14, C.text); p.res.t:SetPoint("BOTTOMLEFT", 10, 5); p.res.t:SetPoint("RIGHT", -6, 0); p.res.t:SetHeight(16); p.res.t:SetJustifyH("LEFT")
  p.more = UI.Text(p, 10, C.dim)
  -- botones
  p.main = UI.Button(p, "Principal (1-100)", 100, 24, "primary", function() RandomRoll(1, 100) end)
  p.off = UI.Button(p, "Secundaria (1-99)", 100, 24, "ghost", function() RandomRoll(1, 99) end)
  p.say = UI.Button(p, "Decir quién gana", 100, 22, "ghost", function() UT:AnnounceRoll() end)
  p.new = UI.Button(p, "Empezar de nuevo", 100, 22, "ghost", function() UT:NewRound() end)
  p.main.tip = { "Lo quiero para mi especialización", "Tira un dado de 1 a 100. Gana a cualquier Secundaria." }
  p.off.tip = { "Lo quiero para la segunda especialización", "Tira un dado de 1 a 99. Solo gana si nadie tira por Principal." }
  p.say.tip = { "Decir quién gana", "Lo escribe en el chat del grupo o la banda. Si hay empate, pide que vuelvan a tirar." }
  p.new.tip = { "Empezar de nuevo", "Borra la lista para el siguiente objeto. Solo cambia tu ventana." }
  function p:Refresh() UT:DrawRolls() end
  return p
end

function UT:DrawRolls()
  local p = Panel()
  local list, top, mixed, by = Sorted()
  -- objeto
  local name, _, q, _, _, _, _, _, _, tex = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  if item then name, _, q, _, _, _, _, _, _, tex = GetItemInfo(item) end
  p.obj.icon:SetTexture(tex or (item and GetItemIcon and GetItemIcon(tonumber(item:match("item:(%d+)")) or 0)) or "Interface\\Buttons\\UI-GroupLoot-Dice-Up")
  p.obj.t:SetText(item and (item:match("|c%x+|Hitem:.-|h(%[.-%])|h|r") and item) or "Tirada de dados")
  local size = math.max(1, GetNumRaidMembers() > 0 and GetNumRaidMembers() or GetNumPartyMembers() + 1)
  p.obj.s:SetText(size > 1 and ("Han tirado %d de %d"):format(#list, size) or (#list == 1 and "Ha tirado 1" or ("Han tirado %d"):format(#list)))
  -- resultado
  local col, l, t = C.dim, "", ""
  if #list == 0 then l, t = "NADIE HA TIRADO TODAVÍA", "Pulsa un botón de abajo para tirar"
  elseif #top == 0 then l, t = "NINGUNA TIRADA CUENTA", "Hay que tirar de 1 a 100 o de 1 a 99"
  elseif #top == 1 then col, l, t = C.good, "VA GANANDO", ("%s con un |cffffffff%d|r"):format(Named(top[1].name), top[1].value)
  else
    local n = {}; for i, e in ipairs(top) do n[i] = Named(e.name) end
    col, l, t = C.warn, ("EMPATE A %d: TIENEN QUE VOLVER A TIRAR"):format(top[1].value), table.concat(n, " y ")
  end
  p.res.bar:SetVertexColor(col[1], col[2], col[3]); p.res.l:SetTextColor(col[1], col[2], col[3]); p.res.l:SetText(l); p.res.t:SetText(t)
  UI.SetFont(p.res.t, #list == 0 and 12 or 14, "")
  -- lista
  local shown = math.min(#list, p.d.maxRows)
  for i = 1, shown do
    local e, r = list[i], Row(p, i)
    local win = false; for _, x in ipairs(top) do if x == e then win = true end end
    r.pos:SetText(e.cat and (i .. ".") or "-"); r.n:SetText(Named(e.name)); r.v:SetText(e.value)
    local notes = {}
    if not e.cat then notes[1] = ("no cuenta: tiró %d-%d"):format(e.min, e.max)
    else
      if mixed or e.cat[1] > 1 then notes[1] = e.cat[2] end
      if #e.des > 0 then notes[#notes + 1] = "desempate: " .. table.concat(e.des, ", ") elseif Breaks(e, list) then notes[#notes + 1] = "falta su desempate" end
      if e.n > 1 then notes[#notes + 1] = "vale la primera" end
    end
    r.note:SetText(table.concat(notes, " · "))
    local c = win and col or C.text; r.v:SetTextColor(c[1], c[2], c[3])
    r.bg:SetVertexColor(win and col[1] * 0.35 or C.card[1], win and col[2] * 0.35 or C.card[2], win and col[3] * 0.35 or C.card[3], 0.7)
    r:SetAlpha(e.cat and 1 or 0.55); r:Show()
  end
  for i = shown + 1, #p.filas do p.filas[i]:Hide() end
  local y = BODY + shown * ROWH
  UI.Shown(p.more, #list > shown)
  if #list > shown then p.more:ClearAllPoints(); p.more:SetPoint("TOP", 0, -y - 1); p.more:SetText(("y %d más"):format(#list - shown)); y = y + 14 end
  -- botones
  local w = math.floor((p.d.width - 17) / 2)
  local mine = by[P.player]
  if mine and not mine.cat then mine = nil end
  local again = mine and Breaks(mine, list)
  p.main:SetText(again and "Desempatar (1-100)" or mine and ("Ya tiraste: " .. mine.value) or "Principal (1-100)")
  UI.Enabled(p.main, not mine or again); UI.Enabled(p.off, not mine); UI.Enabled(p.say, #top > 0); UI.Enabled(p.new, #list > 0)
  for i, b in ipairs({ p.main, p.off, p.say, p.new }) do
    b:SetWidth(w); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 6 + ((i - 1) % 2) * (w + 5), -y - 4 - (i > 2 and 28 or 0))
  end
  p.head.right:SetText("")
  p:SetHeight(y + 60)
end
function UT:AnnounceRoll()
  local list, top, mixed = Sorted()
  if not top[1] then return end
  local que = item and (" " .. item) or ""
  if #top > 1 then
    local n = {}; for i, e in ipairs(top) do n[i] = e.name end
    P:Say(("Empate a %d%s: %s. ¡Volved a tirar!"):format(top[1].value, que, table.concat(n, ", ")), "GROUP")
  else P:Say(("Gana%s: %s con %d%s."):format(que, top[1].name, top[1].value, (mixed or top[1].cat[1] > 1) and " (" .. top[1].cat[2] .. ")" or ""), "GROUP") end
end
-- (3.0.1) Ronda nueva: se vacían las tiradas de la anterior (antes se quedaban hasta 60 s sin tiradas y, como vale
-- la primera de cada uno, en el objeto siguiente seguía saliendo la tirada vieja)
local lastRoll, roundAt = 0, 0
function UT:NewRound(link)
  roundAt = GetTime()
  item = link
  if #rolls > 0 then
    wipe(rolls)
    if rollTimer then rollTimer:Cancel(); rollTimer = nil end
  end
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
P:On("START_LOOT_ROLL", function(id) if GetTime() - roundAt > 2 then UT:NewRound(GetLootRollItemLink and GetLootRollItemLink(id) or nil) end end)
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
    if ev == "CHAT_MSG_RAID_WARNING" or ev:find("_LEADER$") or Announcer(sender) then UT:NewRound(msg:match("|c%x+|Hitem:.-|h.-|h|r")) end
  end)
end
P:On("CHAT_MSG_SYSTEM", function(msg)
  if not ROLL or not P:Active("utiles") or not mdb().rolls then return end
  local name, value, min, max = msg:match(ROLL)
  if not name then return end
  -- una pausa larga entre tiradas también abre ronda nueva
  if #rolls > 0 and GetTime() - lastRoll > (mdb().rollsGap or 15) then wipe(rolls); if lastRoll > roundAt then item = nil end end
  lastRoll = GetTime()
  table.insert(rolls, { name = name, value = tonumber(value), min = tonumber(min), max = tonumber(max), t = GetTime() })
  if mdb().rollsAuto and P:InGroup() and not Panel():IsShown() then auto = true; Panel():Open() end
  UT:DrawRolls()
  -- se vacía sola tras un rato sin tiradas
  if rollTimer then rollTimer:Cancel() end
  rollTimer = P:After(mdb().rollsKeep or 60, function()
    wipe(rolls); item = nil
    if panel then UT:DrawRolls(); if auto then panel:Close() end end      -- si se abrió sola, se cierra sola
    auto = nil
  end)
end)
P:Slash({ "tiradas", "rolls" }, "abre la ventana de tiradas", function() auto = nil; Panel():Toggle(); UT:DrawRolls() end)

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
  local r = card("Dados", "Interface\\Buttons\\UI-GroupLoot-Dice-Up", 110)
  toggle(r, 16, -44, "rolls", "Apuntar las tiradas de dados", 260)
  toggle(r, 300, -44, "rollsAuto", "Abrir la ventana cuando alguien tira", 300)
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
