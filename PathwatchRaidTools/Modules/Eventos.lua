--[[ Pathwatch Raid Tools - Modules/Eventos.lua
     Eventos en pantalla (idea de «Scrolling Raid Events» de Nova Raid Companion, código propio): una columna de
     texto que se desliza con lo que pasa en la banda: enfriamientos usados, interrupciones, disipaciones ofensivas,
     festines y calderos, robots de reparación, piedras de alma usadas, pociones (maná, salud, daño, protección),
     portales de mago, resurrecciones, Redirección y Secretos del oficio con la amenaza pasada, pozo de almas,
     invocaciones, tren de juguete, quién se conecta o desconecta y tus propios hechizos por id.
     Dónde (siempre, bandas y mazmorras, JcJ), de quién (tú, tu grupo, todos, PNJ), dirección, alineado,
     velocidad, transparencia y tamaño. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data

local EV = P:Module({
  key = "eventos", name = "Eventos en pantalla", group = "combate", order = 60,
  icon = "Interface\\Icons\\Spell_Holy_BorrowedTime",
  desc = "Una columna de texto con los enfriamientos, interrupciones, pociones, festines, resurrecciones y más de la banda.",
  defaults = { where = "instance", self = true, group = true, all = false, npcs = false, npcsRaidOnly = true, showName = true,
               cats = { cd = true, interrupt = true, dispel = true, feast = true, repair = true, soulstone = true, rez = true, threat = true,
                        soulwell = true, summon = true, portal = true, train = true, online = true, custom = true,
                        manapot = false, healthpot = false, dpspot = false, protpot = true },
               custom = {}, dir = "UP", align = "LEFT", speed = 1, alpha = 1, size = 12, lines = 12, life = 12,
               point = { "LEFT", "CENTER", 260, -40 }, width = 340, locked = true },
})
local function mdb() return P.db.eventos end

-------------------------------------------------------------------------------
-- Marco que se desliza
-------------------------------------------------------------------------------
local frame
local lines = {}
local function Frame()
  if frame then return frame end
  frame = CreateFrame("Frame", "PathwatchRT_Eventos", UIParent)
  frame:SetFrameStrata("MEDIUM"); frame:SetMovable(true); frame:SetClampedToScreen(true)
  frame.mover = CreateFrame("Frame", nil, frame); frame.mover:SetAllPoints(); frame.mover:EnableMouse(true); frame.mover:RegisterForDrag("LeftButton")
  frame.mover.bg = UI.Tex(frame.mover, "BACKGROUND", C.accent, 0.15); frame.mover.bg:SetAllPoints()
  frame.mover.t = UI.Text(frame.mover, 11, C.text, "OUTLINE"); frame.mover.t:SetPoint("CENTER"); frame.mover.t:SetText("Eventos en pantalla\n|cff8c99a8arrastra para mover|r")
  frame.mover:SetScript("OnDragStart", function() frame:StartMoving() end)
  frame.mover:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); local p, _, rp, x, y = frame:GetPoint(); mdb().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) } end)
  frame.pool = {}
  frame:SetScript("OnUpdate", function(_, el) EV:Animate(el) end)
  EV:Apply()
  return frame
end

function EV:Apply()
  local f = Frame()
  local d = mdb()
  f:ClearAllPoints(); f:SetPoint(d.point[1], UIParent, d.point[2], d.point[3], d.point[4])
  f:SetSize(d.width, d.lines * (d.size + 6))
  f:SetAlpha(d.alpha)
  UI.Shown(f.mover, not d.locked)
  f:Show()
end

function EV:Add(text, icon)
  if not P:Active("eventos") then return end
  local f = Frame()
  local d = mdb()
  local l = table.remove(f.pool) or { fs = f:CreateFontString(nil, "OVERLAY") }
  UI.SetFont(l.fs, d.size, "OUTLINE", nil, true); l.fs:SetShadowOffset(1, -1)   -- tamaño propio; fuente del Panel
  l.fs:SetJustifyH(d.align); l.fs:SetWidth(d.width)
  l.fs:SetText((icon and ("|T%s:0|t "):format(icon) or "") .. text)
  l.age, l.y = 0, 0
  l.fs:Show()
  table.insert(lines, 1, l)
  while #lines > d.lines do local old = table.remove(lines); old.fs:Hide(); table.insert(f.pool, old) end
end

function EV:Animate(el)
  local d = mdb()
  local step = d.size + 6
  for i, l in ipairs(lines) do
    l.age = l.age + el
    local target = (i - 1) * step
    l.y = l.y + (target - l.y) * math.min(1, el * 8 * (d.speed or 1))
    local a = 1
    if l.age > d.life - 1 then a = math.max(0, d.life - l.age) end
    l.fs:SetAlpha(a)
    l.fs:ClearAllPoints()
    if d.dir == "UP" then l.fs:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, l.y) else l.fs:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -l.y) end
  end
  for i = #lines, 1, -1 do
    if lines[i].age > d.life then local old = table.remove(lines, i); old.fs:Hide(); table.insert(frame.pool, old) end
  end
end

function EV:Test()
  local list = {
    { "|cffc79c6eMarcos|r: Muro de escudo", 871 }, { "|cff0070deAna|r: Heroísmo", 32182 }, { "|cfffff569Lucas|r interrumpe |cffff6666Rayo de sombras|r", 1766 },
    { "|cff69ccf0Eva|r: Portal: Dalaran", 53142 }, { "|cffff7d0aNoa|r resucita a |cffc41f3bIván|r", 48477 }, { "|cffabd473Leo|r: Redirección » Marcos (12,3 mil amenaza)", 34477 },
    { "|cff9482c9Sara|r: Pozo de almas: ¡coged piedras!", 58887 }, { "|cffffffffPablo|r: Festín de pescado", 57426 },
  }
  for k, x in ipairs(list) do P:After(k * 0.6, function() EV:Add(x[1], select(3, GetSpellInfo(x[2]))) end) end
end

-------------------------------------------------------------------------------
-- Filtros
-------------------------------------------------------------------------------
local MINE, PARTY, RAID = 0x1, 0x2, 0x4
local function WhereOK()
  local w = mdb().where
  if w == "always" then return true end
  local _, kind = IsInInstance()
  if w == "pvp" then return kind == "pvp" or kind == "arena" end
  if w == "instance" then return kind == "party" or kind == "raid" end
  return true
end
local function SourceOK(flags)
  local d = mdb()
  flags = flags or 0
  if bit.band(flags, MINE) > 0 then return d.self end
  if bit.band(flags, PARTY + RAID) > 0 then return d.group end
  if bit.band(flags, 0x400) > 0 then return d.all end   -- jugador
  return d.npcs and (not d.npcsRaidOnly or select(2, IsInInstance()) == "raid")
end
local function Name(name, guid)
  if not name then return "?" end
  local u = P:UnitByName(name)
  local class = u and select(2, UnitClass(u))
  if not class and guid then local _, cl = GetPlayerInfoByGUID and GetPlayerInfoByGUID(guid); class = cl end
  return P:ClassHex(class) .. name .. "|r"
end
local function On(cat) return mdb().cats[cat] end
local function SpellText(id, name) return mdb().showName and (name or GetSpellInfo(id) or "") or "" end

-------------------------------------------------------------------------------
-- Registro de combate
-------------------------------------------------------------------------------
local ssDead = {}   -- quién murió con piedra de alma puesta
local SOULSTONE = { [47883] = true, [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true, [27239] = true, [47884] = true }
P:On("COMBAT_LOG_EVENT_UNFILTERED", function(_, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName, _, extraId, extraName)
  if not P:Active("eventos") or not WhereOK() then return end
  if sub == "SPELL_INTERRUPT" then
    if On("interrupt") and SourceOK(srcFlags) then EV:Add(("%s interrumpe |cffff6666%s|r de %s"):format(Name(srcName, srcGUID), extraName or "?", dstName or "?"), select(3, GetSpellInfo(spellId))) end
    return
  end
  if sub == "SPELL_DISPEL" or sub == "SPELL_STOLEN" then
    if On("dispel") and SourceOK(srcFlags) and bit.band(dstFlags or 0, 0x40) > 0 then   -- objetivo hostil
      EV:Add(("%s %s |cff40dcc8%s|r de %s"):format(Name(srcName, srcGUID), sub == "SPELL_STOLEN" and "roba" or "disipa", extraName or "?", dstName or "?"), select(3, GetSpellInfo(spellId)))
    end
    return
  end
  if sub == "SPELL_AURA_REMOVED" and SOULSTONE[spellId] and dstName and On("soulstone") then
    local u = P:UnitByName(dstName)
    if u and UnitIsDeadOrGhost(u) then ssDead[dstName] = GetTime() end
    return
  end
  if sub == "SPELL_RESURRECT" then
    if On("rez") and SourceOK(srcFlags) then EV:Add(("%s resucita a %s"):format(Name(srcName, srcGUID), Name(dstName, dstGUID)), select(3, GetSpellInfo(spellId))) end
    return
  end
  if sub ~= "SPELL_CAST_SUCCESS" and sub ~= "SPELL_CREATE" and sub ~= "SPELL_SUMMON" and sub ~= "SPELL_CAST_START" then return end
  if not SourceOK(srcFlags) then return end
  local icon = select(3, GetSpellInfo(spellId))
  -- propios por id
  if On("custom") and mdb().custom[spellId] and sub ~= "SPELL_CAST_START" then EV:Add(("%s: %s"):format(Name(srcName, srcGUID), SpellText(spellId, spellName)), icon) return end
  local cat = D.EVENT_SPELLS[spellId]
  if cat == "summon" and sub == "SPELL_CAST_START" then
    if On("summon") then EV:Add(("%s invoca a %s"):format(Name(srcName, srcGUID), dstName and dstName ~= "" and dstName or "alguien"), icon) end
    return
  end
  if sub == "SPELL_CAST_START" then return end
  if cat then
    if On(cat) then
      local suffix = ""
      if cat == "soulwell" then suffix = ": ¡coged piedras!" elseif cat == "feast" then suffix = ": ¡a comer!" end
      EV:Add(("%s: %s%s"):format(Name(srcName, srcGUID), SpellText(spellId, spellName), suffix), icon)
    end
    return
  end
  local id = D.CD_ALIAS[spellId] or spellId
  if D.CD[id] and On("cd") and sub == "SPELL_CAST_SUCCESS" then
    local to = (dstName and dstName ~= srcName) and (" » " .. Name(dstName, dstGUID)) or ""
    EV:Add(("%s: %s%s"):format(Name(srcName, srcGUID), SpellText(id, spellName), to), icon)
  end
end)

-- piedra de alma usada: el que murió con ella puesta vuelve a la vida
P:Every(1, function()
  for name, t in pairs(ssDead) do
    local u = P:UnitByName(name)
    if not u or GetTime() - t > 120 then ssDead[name] = nil
    elseif not UnitIsDeadOrGhost(u) then
      ssDead[name] = nil
      EV:Add(("%s usa su piedra de alma"):format(Name(name)), select(3, GetSpellInfo(47883)))
    end
  end
end)

-- amenaza pasada (la calcula Amenaza.lua)
P:Listen("THREAT_TRANSFER", function(text, icon) if On("threat") and WhereOK() then EV:Add(text, icon) end end)

-- conectados y desconectados
local online = {}
local function Roster()
  local now = {}
  P:ForGroup(function(_, name, _, _, on) now[name] = on and true or false end)
  if P:Active("eventos") and On("online") then
    for name, on in pairs(now) do
      if online[name] ~= nil and online[name] ~= on then EV:Add(("%s se ha %s"):format(Name(name), on and "|cff5cdb75conectado|r" or "|cffff6666desconectado|r")) end
    end
  end
  online = now
end
P:On("RAID_ROSTER_UPDATE", Roster)
P:On("PARTY_MEMBERS_CHANGED", Roster)

function EV.enable() Frame(); EV:Apply() end
function EV.disable() if frame then frame:Hide() end end
P:Slash({ "eventos" }, "prueba los eventos en pantalla", function() EV:Test() end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
function EV.build(page)
  local top = UI.Card(page, "Dónde y cómo", "Interface\\Icons\\Spell_Holy_BorrowedTime")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(270)
  local b = UI.ButtonRow(top, {
    { "Mover", "primary", function() mdb().locked = not mdb().locked; EV:Apply() end },
    { "Probar", "ghost", function() EV:Test() end },
  }, 26)
  b[1]:SetPoint("TOPLEFT", 16, -44)
  local lw = UI.Label(top, "Dónde"); lw:SetPoint("TOPLEFT", 200, -38)
  local cw = UI.Choice(top, 180, { { "always", "En todas partes" }, { "instance", "Bandas y mazmorras" }, { "pvp", "Zonas JcJ" } }, function() return mdb().where end, function(v) mdb().where = v end)
  cw:SetPoint("TOPLEFT", 200, -52)
  local ld = UI.Label(top, "Dirección"); ld:SetPoint("TOPLEFT", 400, -38)
  local cd = UI.Choice(top, 150, { { "UP", "Sube" }, { "DOWN", "Baja" } }, function() return mdb().dir end, function(v) mdb().dir = v end)
  cd:SetPoint("TOPLEFT", 400, -52)
  page.choices = { cw, cd }
  page.toggles = {}
  local y = -90
  for k, o in ipairs({ { "self", "Mis hechizos" }, { "group", "Los de mi grupo" }, { "all", "Todos los jugadores" }, { "npcs", "PNJ" },
                       { "npcsRaidOnly", "PNJ solo en bandas" }, { "showName", "Nombre del hechizo" } }) do
    local t = UI.Toggle(top, o[2], nil, function() return mdb()[o[1]] end, function(v) mdb()[o[1]] = v end)
    t:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 200, y - math.floor((k - 1) / 3) * 28); t:SetWidth(186)
    page.toggles[#page.toggles + 1] = t
  end
  local sliders = { { "size", "Tamaño de letra", 8, 24, 1 }, { "lines", "Líneas", 3, 30, 1 }, { "life", "Segundos en pantalla", 3, 40, 1 },
                    { "speed", "Velocidad", 0.3, 3, 0.1 }, { "alpha", "Opacidad", 0.2, 1, 0.05 }, { "width", "Ancho", 160, 700, 10 } }
  for k, s in ipairs(sliders) do
    local l = UI.Label(top, s[2]); l:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 200, -160 - math.floor((k - 1) / 3) * 46)
    local sl = UI.Slider(top, 140, s[3], s[4], s[5], mdb()[s[1]], function(v) mdb()[s[1]] = v; EV:Apply() end)
    sl:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 200, -176 - math.floor((k - 1) / 3) * 46)
  end

  local cats = UI.Card(page, "Qué se ve", "Interface\\Icons\\INV_Misc_Note_01")
  cats:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12); cats:SetPoint("BOTTOMRIGHT")
  for k, c in ipairs(D.EVENT_CATS) do
    local t = UI.Toggle(cats, c[2], nil, function() return mdb().cats[c[1]] end, function(v) mdb().cats[c[1]] = v end)
    t:SetPoint("TOPLEFT", 16 + ((k - 1) % 3) * 200, -44 - math.floor((k - 1) / 3) * 28); t:SetWidth(186)
    page.toggles[#page.toggles + 1] = t
  end
  local ce = UI.Field(cats, "Hechizos propios (ids separados por comas)", 400, "Ej.: 64843, 31821")
  ce:SetPoint("BOTTOMLEFT", 16, 16)
  ce.onCommit = function(e) wipe(mdb().custom); for id in e:GetText():gmatch("%d+") do mdb().custom[tonumber(id)] = true end end
  page.custom = ce
end
function EV.show(page)
  for _, t in ipairs(page.toggles) do t:Refresh() end
  for _, c in ipairs(page.choices) do c:Refresh() end
  local ids = {}; for id in pairs(mdb().custom) do ids[#ids + 1] = id end; table.sort(ids)
  page.custom:SetText(table.concat(ids, ", "))
end
function EV.status() return mdb().locked and "activo" or "sin fijar" end
