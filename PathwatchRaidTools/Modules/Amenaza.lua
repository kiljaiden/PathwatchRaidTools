--[[ Pathwatch Raid Tools - Modules/Amenaza.lua
     Amenaza pasada y anuncios de combate (ideas de Nova Raid Companion, código propio):
     · Redirección y Secretos del oficio: avisa al lanzarlo y, al acabar, cuánta amenaza ha pasado (el daño hecho
       mientras dura); a quién se lo has puesto por susurro, a tu grupo o solo en tu chat; también los de otros.
     · Infusión de poder: el daño que ha hecho el objetivo mientras la tenía (al sacerdote y, si quieres, al objetivo).
     · Tus interrupciones, disipaciones (o solo Disparo tranquilizante) y Disparo de distracción, al canal que elijas. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

local A = P:Module({
  key = "amenaza", name = "Redirecciones y anuncios", group = "amenaza", order = 20,
  icon = "Interface\\Icons\\Ability_Hunter_Misdirection",
  desc = "Cuánta amenaza pasan Redirección y Secretos del oficio, el daño con Infusión de poder y tus interrupciones y disipaciones.",
  defaults = {
    myCast = "GROUP", myThreat = "GROUP", whisperTarget = true, othersCast = false, othersThreat = true, onlyDamage = true, selfPrint = true,
    piPrint = true, piWhisper = true, piToMe = true,
    interrupt = "NONE", interruptFail = false, dispel = "NONE", tranqOnly = false, distract = "NONE", where = "instance",
  },
})
local function mdb() return P.db.amenaza end
local function Big(n)
  if n >= 1000000 then return ("%.2f mill."):format(n / 1000000) end
  if n >= 1000 then return ("%.1f mil"):format(n / 1000) end
  return tostring(math.floor(n))
end
local function WhereOK()
  local w = mdb().where
  if w == "always" then return true end
  local inside, kind = IsInInstance()
  return inside and (kind == "party" or kind == "raid")
end
local function Out(chan, msg)
  if not chan or chan == "NONE" then return end
  if chan == "SELF" then P:Print(msg) return end
  P:Say(msg, chan)
end

-------------------------------------------------------------------------------
-- Ventanas de amenaza y de Infusión
-------------------------------------------------------------------------------
local win = {}   -- [GUID de origen] = { kind, name, target, dmg, t }
local pi = {}    -- [GUID del objetivo] = { priest, target, dmg }
local CAST = { [D.MD_CAST] = "md", [D.TRICKS_CAST] = "tricks" }
local AURA = { [D.MD_AURA] = "md", [D.TRICKS_AURA] = "tricks" }
local NAMES = { md = "Redirección", tricks = "Secretos del oficio" }
local castTarget = {}   -- [GUID de origen] = objetivo elegido al lanzar

local function Finish(guid)
  local w = win[guid]; win[guid] = nil
  if not w then return end
  local d = mdb()
  local mine = w.name == P.player
  if d.onlyDamage and w.dmg <= 0 then return end
  local msg = ("%s » %s: %s de amenaza"):format(NAMES[w.kind], w.target or "?", Big(w.dmg))
  local icon = select(3, GetSpellInfo(w.kind == "md" and D.MD_CAST or D.TRICKS_CAST))
  P:Fire("THREAT_TRANSFER", ("%s%s|r %s"):format(P:ClassHex(w.kind == "md" and "HUNTER" or "ROGUE"), w.name, msg), icon)
  if mine then
    Out(d.myThreat, msg)
    if d.whisperTarget and w.target and w.target ~= P.player and P:UnitByName(w.target) then
      SendChatMessage(("Pathwatch > %s: te he pasado %s de amenaza."):format(NAMES[w.kind], Big(w.dmg)), "WHISPER", nil, w.target)
    end
    if d.selfPrint and d.myThreat ~= "SELF" then P:Print(msg) end
  elseif d.othersThreat and WhereOK() then
    P:Print(("%s: %s"):format(w.name, msg))
  end
end

P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, _, spellId, spellName, _, a1, a2, a3)
  if not P:Active("amenaza") then return end
  local d = mdb()
  local inGroup = bit.band(srcFlags or 0, 0x7) > 0
  -- lanzamientos
  if sub == "SPELL_CAST_SUCCESS" and CAST[spellId] and inGroup then
    castTarget[srcGUID] = dstName
    if srcName == P.player then
      Out(d.myCast, ("%s en %s"):format(GetSpellLink(spellId) or spellName, dstName or "?"))
    elseif d.othersCast and WhereOK() then P:Print(("%s: %s » %s"):format(srcName, spellName, dstName or "?")) end
    return
  end
  -- empieza y acaba el traspaso
  if sub == "SPELL_AURA_APPLIED" and AURA[spellId] and inGroup then
    win[srcGUID] = { kind = AURA[spellId], name = srcName, target = castTarget[srcGUID], dmg = 0, t = GetTime() }
    P:After(AURA[spellId] == "md" and 31 or 7, function() if win[srcGUID] then Finish(srcGUID) end end)
    return
  end
  if sub == "SPELL_AURA_REMOVED" and AURA[spellId] and win[srcGUID] then Finish(srcGUID) return end
  -- Infusión de poder
  if spellId == D.PI and (sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_REFRESH") and inGroup then
    pi[dstGUID] = { priest = srcName, target = dstName, dmg = 0 }
    return
  end
  if spellId == D.PI and sub == "SPELL_AURA_REMOVED" and pi[dstGUID] then
    local x = pi[dstGUID]; pi[dstGUID] = nil
    local txt = ("Infusión de poder en %s: %s de daño"):format(x.target or "?", Big(x.dmg))
    if x.priest == P.player then
      if d.piPrint then P:Print(txt) end
      if d.piWhisper and x.target ~= P.player then SendChatMessage(("Pathwatch > Con mi Infusión de poder has hecho %s de daño."):format(Big(x.dmg)), "WHISPER", nil, x.target) end
    elseif x.target == P.player and d.piToMe then
      P:Print(("La Infusión de poder de %s: has hecho %s de daño."):format(x.priest or "?", Big(x.dmg)))
    end
    return
  end
  -- daño
  local amount
  if sub == "SWING_DAMAGE" then amount = spellId   -- en golpes cuerpo a cuerpo el primer argumento es el daño
  elseif sub == "SPELL_DAMAGE" or sub == "RANGE_DAMAGE" or sub == "SPELL_PERIODIC_DAMAGE" then amount = a1 end
  if amount and type(amount) == "number" then
    if win[srcGUID] then win[srcGUID].dmg = win[srcGUID].dmg + amount end
    if pi[srcGUID] then pi[srcGUID].dmg = pi[srcGUID].dmg + amount end
    return
  end
  -- mis interrupciones, disipaciones y Disparo de distracción
  if srcName ~= P.player or not WhereOK() then return end
  if sub == "SPELL_INTERRUPT" then
    Out(d.interrupt, ("Interrumpido: %s de %s"):format(GetSpellLink(a1) or a2 or "?", dstName or "?"))
  elseif sub == "SPELL_MISSED" and d.interruptFail and D.INTERRUPTS and D.INTERRUPTS[spellId] then
    Out(d.interrupt, ("¡Interrupción fallida en %s!"):format(dstName or "?"))
  elseif sub == "SPELL_DISPEL" or sub == "SPELL_STOLEN" then
    if d.tranqOnly and spellId ~= 19801 then return end
    Out(d.dispel, ("%s: %s de %s"):format(GetSpellLink(spellId) or spellName, GetSpellLink(a1) or a2 or "?", dstName or "?"))
  elseif sub == "SPELL_CAST_SUCCESS" and spellId == 20736 then
    Out(d.distract, ("Disparo de distracción en %s"):format(dstName or "?"))
  end
end)

function A:Test()
  local me = P.player
  P:Fire("THREAT_TRANSFER", ("|cffabd473%s|r Redirección » Tanque: 18,4 mil de amenaza"):format(me), select(3, GetSpellInfo(D.MD_CAST)))
  P:Print("Redirección » Tanque: 18,4 mil de amenaza")
  P:Print("Infusión de poder en Mago: 152,3 mil de daño")
end

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local CHANS = { { "NONE", "No anunciar" }, { "SELF", "Solo en mi chat" }, { "SAY", "Decir" }, { "GROUP", "Grupo o banda" }, { "RAID", "Banda" }, { "YELL", "Gritar" } }
function A.build(page)
  page.ctl = {}
  local function choice(card, x, y, key, label)
    local l = UI.Label(card, label); l:SetPoint("TOPLEFT", x, y)
    local c = UI.Choice(card, 170, CHANS, function() return mdb()[key] end, function(v) mdb()[key] = v end)
    c:SetPoint("TOPLEFT", x, y - 14)
    page.ctl[#page.ctl + 1] = c
  end
  local function toggle(card, x, y, key, label, w)
    local t = UI.Toggle(card, label, nil, function() return mdb()[key] end, function(v) mdb()[key] = v end)
    t:SetPoint("TOPLEFT", x, y); t:SetWidth(w or 280)
    page.ctl[#page.ctl + 1] = t
  end
  local md = UI.Card(page, "Redirección y Secretos del oficio", "Interface\\Icons\\Ability_Hunter_Misdirection")
  md:SetPoint("TOPLEFT"); md:SetPoint("TOPRIGHT"); md:SetHeight(190)
  choice(md, 16, -42, "myCast", "Al lanzar el mío")
  choice(md, 200, -42, "myThreat", "Amenaza que he pasado")
  local tb = UI.Button(md, "Probar", 80, 24, "ghost", function() A:Test() end); tb:SetPoint("TOPRIGHT", -14, -10)
  toggle(md, 16, -92, "whisperTarget", "Susurrar la amenaza a quien la recibe")
  toggle(md, 310, -92, "onlyDamage", "Solo si ha pasado algo de amenaza")
  toggle(md, 16, -122, "othersThreat", "La amenaza de los demás en mi chat")
  toggle(md, 310, -122, "othersCast", "Cuando los demás la lanzan")
  toggle(md, 16, -152, "selfPrint", "Copia en mi chat aunque lo anuncie")
  local p = UI.Card(page, "Infusión de poder", "Interface\\Icons\\Spell_Holy_PowerInfusion")
  p:SetPoint("TOPLEFT", md, "BOTTOMLEFT", 0, -12); p:SetPoint("TOPRIGHT", md, "BOTTOMRIGHT", 0, -12); p:SetHeight(100)
  toggle(p, 16, -44, "piPrint", "El daño hecho con mi Infusión, en mi chat")
  toggle(p, 310, -44, "piWhisper", "Susurrarlo al que la recibió")
  toggle(p, 16, -70, "piToMe", "Cuando me la ponen a mí, el daño que hice")
  local o = UI.Card(page, "Mis interrupciones y disipaciones", "Interface\\Icons\\Ability_Kick")
  o:SetPoint("TOPLEFT", p, "BOTTOMLEFT", 0, -12); o:SetPoint("BOTTOMRIGHT")
  choice(o, 16, -42, "interrupt", "Interrupciones")
  choice(o, 200, -42, "dispel", "Disipaciones y robos")
  choice(o, 384, -42, "distract", "Disparo de distracción")
  local lw = UI.Label(o, "Dónde"); lw:SetPoint("TOPLEFT", 568, -42)
  local cw = UI.Choice(o, 170, { { "instance", "Mazmorras y bandas" }, { "always", "En todas partes" } }, function() return mdb().where end, function(v) mdb().where = v end)
  cw:SetPoint("TOPLEFT", 568, -56); page.ctl[#page.ctl + 1] = cw
  toggle(o, 16, -92, "interruptFail", "Avisar también si la interrupción falla")
  toggle(o, 310, -92, "tranqOnly", "Disipaciones: solo Disparo tranquilizante")
end
function A.show(page) for _, c in ipairs(page.ctl) do c:Refresh() end end
function A.status() return mdb().myThreat ~= "NONE" and "anunciando" or "solo en pantalla" end
