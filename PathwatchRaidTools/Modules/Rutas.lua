--[[ Pathwatch Raid Tools - Modules/Rutas.lua
     Rutas de mazmorra (ideas de Mythic Dungeon Tools, código propio, hecho para 3.3.5): planificador de pulls
     sobre el mapa de cada mazmorra y banda de Clásico, Burning Crusade y Wrath of the Lich King.
       · Mapas: los de Rasganorte son los del propio juego (con sus plantas); los de Clásico y Burning Crusade
         vienen en el complemento «PathwatchRaidTools_Mapas» (mapas de Atlas, GPL), que se carga al abrir.
       · Pulls numerados sobre el mapa (clic para poner, arrastrar para mover), con nota, cantidad de bichos o %,
         control y marcas, y color. Línea de ruta entre pulls. Flechas, líneas, textos y marcas de banda.
       · Zoom con la rueda del ratón y mover el mapa con el botón derecho.
       · Dentro de la instancia: tu flecha y los puntos de tu grupo en el mapa (mapas del juego), «pull aquí».
       · Modo en vivo: ventanita «Siguiente pull» que avanza sola al salir de combate y puede avisar al grupo.
       · Varias rutas por instancia, una activa, compartir con el grupo e importar o exportar en texto. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local U = P.Util

local R = P:Module({
  key = "rutas", name = "Rutas de mazmorra", group = "planes", order = 30,
  icon = "Interface\\Icons\\INV_Misc_Map_01",
  desc = "Planifica los pulls sobre el mapa de cada mazmorra y banda (Clásico, TBC y WotLK) y síguelos en vivo.",
  defaults = { routes = { __noMerge = true }, active = {}, scale = 0.9, point = { "CENTER", "CENTER", 0, 20 },
               live = true, autoNext = true, announce = "NONE", floating = true, dots = true, path = true, lastInst = nil },
})
local function mdb() return P.db.rutas end
local MAPAS = "PathwatchRaidTools_Mapas"
local MAPDIR = "Interface\\AddOns\\" .. MAPAS .. "\\Mapas\\"

-------------------------------------------------------------------------------
-- Instancias: { id, nombre, expansión (0 clásico, 1 TBC, 2 WotLK), "m" mazmorra / "b" banda, área del juego, mapas Atlas..., inglés }
-------------------------------------------------------------------------------
local LIST = {
  { 389, "Sima Ígnea", 0, "m", nil, { "RagefireChasm" }, "Ragefire Chasm" },
  { 43, "Cuevas de los Lamentos", 0, "m", nil, { "WailingCaverns" }, "Wailing Caverns" },
  { 36, "Minas de la Muerte", 0, "m", nil, { "TheDeadmines" }, "The Deadmines" },
  { 33, "Castillo de Colmillo Oscuro", 0, "m", nil, { "ShadowfangKeep" }, "Shadowfang Keep" },
  { 48, "Cavernas de Brazanegra", 0, "m", nil, { "BlackfathomDeeps" }, "Blackfathom Deeps" },
  { 34, "Mazmorras de Ventormenta", 0, "m", nil, { "TheStockade" }, "The Stockade" },
  { 90, "Gnomeregan", 0, "m", nil, { "Gnomeregan" }, "Gnomeregan" },
  { 47, "Horado Rajacieno", 0, "m", nil, { "RazorfenKraul" }, "Razorfen Kraul" },
  { 18901, "Monasterio Escarlata: Cementerio", 0, "m", nil, { "SMGraveyard" }, "Scarlet Monastery" },
  { 18902, "Monasterio Escarlata: Biblioteca", 0, "m", nil, { "SMLibrary" }, "Scarlet Monastery" },
  { 18903, "Monasterio Escarlata: Arsenal", 0, "m", nil, { "SMArmory" }, "Scarlet Monastery" },
  { 18904, "Monasterio Escarlata: Catedral", 0, "m", nil, { "SMCathedral" }, "Scarlet Monastery" },
  { 129, "Zahúrda Rajacieno", 0, "m", nil, { "RazorfenDowns" }, "Razorfen Downs" },
  { 70, "Uldaman", 0, "m", nil, { "Uldaman" }, "Uldaman" },
  { 209, "Zul'Farrak", 0, "m", nil, { "ZulFarrak" }, "Zul'Farrak" },
  { 349, "Maraudon", 0, "m", nil, { "Maraudon" }, "Maraudon" },
  { 109, "Templo Sumergido", 0, "m", nil, { "TheSunkenTemple" }, "Sunken Temple" },
  { 230, "Profundidades de Roca Negra", 0, "m", nil, { "BlackrockDepths" }, "Blackrock Depths" },
  { 22901, "Cumbre de Roca Negra inferior", 0, "m", nil, { "BlackrockSpireLower" }, "Blackrock Spire" },
  { 22902, "Cumbre de Roca Negra superior", 0, "m", nil, { "BlackrockSpireUpper" }, "Blackrock Spire" },
  { 42901, "La Masacre: Este", 0, "m", nil, { "DireMaulEast" }, "Dire Maul" },
  { 42902, "La Masacre: Oeste", 0, "m", nil, { "DireMaulWest" }, "Dire Maul" },
  { 42903, "La Masacre: Norte", 0, "m", nil, { "DireMaulNorth" }, "Dire Maul" },
  { 329, "Stratholme", 0, "m", nil, { "Stratholme" }, "Stratholme" },
  { 289, "Scholomance", 0, "m", nil, { "Scholomance" }, "Scholomance" },
  { 409, "Núcleo de Magma", 0, "b", nil, { "MoltenCore" }, "Molten Core" },
  { 469, "Guarida de Alanegra", 0, "b", nil, { "BlackwingLair" }, "Blackwing Lair" },
  { 309, "Zul'Gurub", 0, "b", nil, { "ZulGurub" }, "Zul'Gurub" },
  { 509, "Ruinas de Ahn'Qiraj", 0, "b", nil, { "TheRuinsofAhnQiraj" }, "Ruins of Ahn'Qiraj" },
  { 531, "Templo de Ahn'Qiraj", 0, "b", nil, { "TheTempleofAhnQiraj" }, "Ahn'Qiraj Temple" },
  { 543, "Murallas del Fuego Infernal", 1, "m", nil, { "HCHellfireRamparts" }, "Hellfire Ramparts" },
  { 542, "El Horno de Sangre", 1, "m", nil, { "HCBloodFurnace" }, "The Blood Furnace" },
  { 540, "Las Salas Arrasadas", 1, "m", nil, { "HCTheShatteredHalls" }, "The Shattered Halls" },
  { 547, "Recinto de los Esclavos", 1, "m", nil, { "CFRTheSlavePens" }, "The Slave Pens" },
  { 546, "La Sotiénaga", 1, "m", nil, { "CFRTheUnderbog" }, "The Underbog" },
  { 545, "La Cámara de Vapor", 1, "m", nil, { "CFRTheSteamvault" }, "The Steamvault" },
  { 557, "Tumbas de Maná", 1, "m", nil, { "AuchManaTombs" }, "Mana-Tombs" },
  { 558, "Criptas Auchenai", 1, "m", nil, { "AuchAuchenaiCrypts" }, "Auchenai Crypts" },
  { 556, "Salas Sethekk", 1, "m", nil, { "AuchSethekkHalls" }, "Sethekk Halls" },
  { 555, "Laberinto de las Sombras", 1, "m", nil, { "AuchShadowLabyrinth" }, "Shadow Labyrinth" },
  { 560, "Antiguas Laderas de Trabalomas", 1, "m", nil, { "CoTOldHillsbrad" }, "Old Hillsbrad Foothills" },
  { 269, "La Ciénaga Negra", 1, "m", nil, { "CoTBlackMorass" }, "The Black Morass" },
  { 554, "El Mechanar", 1, "m", nil, { "TempestKeepMechanar" }, "The Mechanar" },
  { 553, "El Invernáculo", 1, "m", nil, { "TempestKeepBotanica" }, "The Botanica" },
  { 552, "El Arcatraz", 1, "m", nil, { "TempestKeepArcatraz" }, "The Arcatraz" },
  { 585, "Bancal del Magister", 1, "m", nil, { "MagistersTerrace" }, "Magisters' Terrace" },
  { 532, "Karazhan", 1, "b", nil, { "KarazhanStart", "KarazhanEnd" }, "Karazhan" },
  { 565, "Guarida de Gruul", 1, "b", nil, { "GruulsLair" }, "Gruul's Lair" },
  { 544, "Guarida de Magtheridon", 1, "b", nil, { "HCMagtheridonsLair" }, "Magtheridon's Lair" },
  { 548, "Caverna Santuario Serpiente", 1, "b", nil, { "CFRSerpentshrineCavern" }, "Serpentshrine Cavern" },
  { 550, "El Castillo de la Tempestad: El Ojo", 1, "b", nil, { "TempestKeepTheEye" }, "Tempest Keep" },
  { 534, "La Cima Hyjal", 1, "b", nil, { "CoTHyjal" }, "Hyjal Summit" },
  { 564, "El Templo Oscuro", 1, "b", nil, { "BlackTempleStart", "BlackTempleBasement", "BlackTempleTop" }, "Black Temple" },
  { 568, "Zul'Aman", 1, "b", nil, { "ZulAman" }, "Zul'Aman" },
  { 580, "La Meseta de La Fuente del Sol", 1, "b", nil, { "SunwellPlateau" }, "Sunwell Plateau" },
  { 574, "Fortaleza de Utgarde", 2, "m", 523, nil, "Utgarde Keep" },
  { 576, "El Nexo", 2, "m", 520, nil, "The Nexus" },
  { 601, "Azjol-Nerub", 2, "m", 533, nil, "Azjol-Nerub" },
  { 619, "Ahn'kahet: El Antiguo Reino", 2, "m", 522, nil, "Ahn'kahet: The Old Kingdom" },
  { 600, "Fortaleza de Drak'Tharon", 2, "m", 534, nil, "Drak'Tharon Keep" },
  { 608, "El Bastión Violeta", 2, "m", 536, nil, "The Violet Hold" },
  { 604, "Gundrak", 2, "m", 530, nil, "Gundrak" },
  { 599, "Cámaras de Piedra", 2, "m", 526, nil, "Halls of Stone" },
  { 602, "Cámaras de Relámpagos", 2, "m", 525, nil, "Halls of Lightning" },
  { 578, "El Oculus", 2, "m", 528, nil, "The Oculus" },
  { 595, "La Matanza de Stratholme", 2, "m", 521, nil, "The Culling of Stratholme" },
  { 575, "Pináculo de Utgarde", 2, "m", 524, nil, "Utgarde Pinnacle" },
  { 650, "Prueba del Campeón", 2, "m", 542, nil, "Trial of the Champion" },
  { 632, "La Forja de Almas", 2, "m", 601, nil, "The Forge of Souls" },
  { 658, "Foso de Saron", 2, "m", 602, { "FHPitOfSaron" }, "Pit of Saron" },
  { 668, "Cámaras de Reflexión", 2, "m", 603, nil, "Halls of Reflection" },
  { 533, "Naxxramas", 2, "b", 535, nil, "Naxxramas" },
  { 615, "El Sagrario Obsidiana", 2, "b", 531, { "ObsidianSanctum" }, "The Obsidian Sanctum" },
  { 616, "El Ojo de la Eternidad", 2, "b", 527, nil, "The Eye of Eternity" },
  { 624, "La Cámara de Archavon", 2, "b", 532, nil, "Vault of Archavon" },
  { 603, "Ulduar", 2, "b", 529, nil, "Ulduar" },
  { 649, "Prueba del Cruzado", 2, "b", 543, nil, "Trial of the Crusader" },
  { 249, "Guarida de Onyxia", 2, "b", 718, { "OnyxiasLair" }, "Onyxia's Lair" },
  { 631, "Ciudadela de la Corona de Hielo", 2, "b", 604, nil, "Icecrown Citadel" },
  { 724, "El Sagrario Rubí", 2, "b", 609, { "RubySanctum" }, "The Ruby Sanctum" },
}
local INST, BYID = {}, {}
for i, x in ipairs(LIST) do
  local e = { id = x[1], name = x[2], exp = x[3], kind = x[4], area = x[5], atlas = x[6], en = x[7], order = i }
  INST[i] = e; BYID[e.id] = e
end
R.INST, R.BYID = INST, BYID
local EXP = { [0] = "Clásico", [1] = "Burning Crusade", [2] = "Wrath of the Lich King" }

-------------------------------------------------------------------------------
-- Plantas de cada instancia
-------------------------------------------------------------------------------
local probe = {}
local function Probe(area)
  if probe[area] ~= nil then return probe[area] end
  if WorldMapFrame and WorldMapFrame:IsShown() then return nil end   -- no tocar el mapa del jugador
  local res = false
  if SetMapByID then
    SetMapByID(area)
    local cur = GetCurrentMapAreaID and GetCurrentMapAreaID()
    local file = GetMapInfo()
    if file and (cur == area or cur == area + 1) then
      res = {}
      local n = GetNumDungeonMapLevels() or 0
      local terrain = DungeonUsesTerrainMap and DungeonUsesTerrainMap()
      if n == 0 then
        res[1] = { game = true, file = file, base = file, level = 0, label = "Mapa" }
      else
        for i = 1, n do
          local fl = terrain and (i - 1) or i
          res[i] = { game = true, file = file, base = fl > 0 and (file .. fl .. "_") or file, level = i,
                     label = _G["DUNGEON_FLOOR_" .. strupper(file) .. fl] or ("Planta " .. i) }
        end
      end
    end
    SetMapToCurrentZone()
  end
  probe[area] = res
  return res
end
local ATLASNAME = { KarazhanStart = "Entrada", KarazhanEnd = "Final", BlackTempleStart = "Entrada", BlackTempleBasement = "Sótano", BlackTempleTop = "Cima" }
function R:Floors(inst)
  local list = {}
  if inst.area then
    local g = Probe(inst.area)
    if g then for _, f in ipairs(g) do list[#list + 1] = f end end
  end
  if #list == 0 and inst.atlas then
    for _, f in ipairs(inst.atlas) do list[#list + 1] = { atlas = f, label = ATLASNAME[f] or "Mapa" } end
  end
  return list
end

-------------------------------------------------------------------------------
-- Rutas
-------------------------------------------------------------------------------
local COLORS = { { 0.25, 0.86, 0.78 }, { 1, 0.74, 0.26 }, { 0.36, 0.86, 0.46 }, { 0.9, 0.35, 0.35 }, { 0.55, 0.5, 1 }, { 1, 0.45, 0.85 }, { 0.3, 0.65, 1 }, { 1, 1, 1 } }
local COLORNAME = { "Turquesa", "Naranja", "Verde", "Rojo", "Morado", "Rosa", "Azul", "Blanco" }
local function NewId() return ("%x%04x"):format(time(), math.random(0, 65535)) end
function R:Routes(instId)
  local out = {}
  for _, r in ipairs(mdb().routes) do if r.inst == instId then out[#out + 1] = r end end
  return out
end
function R:Get(id) for _, r in ipairs(mdb().routes) do if r.id == id then return r end end end
function R:New(instId, name)
  local r = { id = NewId(), inst = instId, name = name or "Ruta", pulls = {}, draw = {}, t = time(), author = P.player }
  table.insert(mdb().routes, r)
  if not mdb().active[instId] then mdb().active[instId] = r.id end
  return r
end
function R:Active(instId)
  local r = mdb().active[instId] and self:Get(mdb().active[instId])
  if r then return r end
  return self:Routes(instId)[1]
end
function R:Delete(r)
  for i, x in ipairs(mdb().routes) do if x == r then table.remove(mdb().routes, i) break end end
  if mdb().active[r.inst] == r.id then mdb().active[r.inst] = nil end
end
function R:Export(r) return U.Export("ruta", r) end
function R:Import(text)
  local t, err = U.Import(text, "ruta")
  if not t then P:Print(err) return end
  if type(t) ~= "table" or not t.inst or not BYID[t.inst] then P:Print("la ruta no es de una instancia conocida.") return end
  t.id = NewId(); t.pulls = t.pulls or {}; t.draw = t.draw or {}
  table.insert(mdb().routes, t)
  P:Print(("ruta importada: %s (%s)."):format(t.name or "?", BYID[t.inst].name))
  return t
end

-- compartir con el grupo
function R:Share(r)
  if not P:InGroup() then P:Print("no estás en un grupo.") return end
  P:Send("RU", U.B64(U.Serialize(r)))
  P:Print(("ruta «%s» mandada al grupo."):format(r.name))
end
P.comm.RU = function(data, sender)
  if sender == P.player then return end
  local r = U.Deserialize(U.UnB64(data))
  if type(r) ~= "table" or not r.inst or not BYID[r.inst] then return end
  r.id = NewId(); r.name = (r.name or "Ruta") .. " (" .. sender .. ")"; r.pulls = r.pulls or {}; r.draw = r.draw or {}
  table.insert(mdb().routes, r)
  mdb().active[r.inst] = r.id
  P:Print(("%s te ha mandado la ruta «%s» de %s; ya es tu ruta activa allí (/prt rutas)."):format(sender, r.name, BYID[r.inst].name))
  if R.win and R.win:IsShown() then R:Refresh() end
end

-------------------------------------------------------------------------------
-- ¿Dónde estoy?
-------------------------------------------------------------------------------
function R:CurrentInst()
  local inside, kind = IsInInstance()
  if not inside or (kind ~= "party" and kind ~= "raid") then return end
  local name = (GetInstanceInfo())
  name = name and name:lower()
  if not (WorldMapFrame and WorldMapFrame:IsShown()) then SetMapToCurrentZone() end
  local area = GetCurrentMapAreaID and GetCurrentMapAreaID()
  for _, e in ipairs(INST) do
    if e.area and area and (area - 1 == e.area or area == e.area) then return e end
  end
  for _, e in ipairs(INST) do
    if name and (e.name:lower() == name or (e.en and e.en:lower() == name)) then return e end
  end
end

-------------------------------------------------------------------------------
-- Ventana del planificador
-------------------------------------------------------------------------------
local VW, VH = 720, 480
local S = { inst = nil, floor = 1, route = nil, sel = nil, tool = "pull", mark = 8, color = 1, zoom = 1 }
local win
local function Rotate(tex, a)
  local c, s = math.cos(a), math.sin(a)
  local function p(x, y) return 0.5 + (x * c - y * s), 0.5 + (x * s + y * c) end
  local ulx, uly = p(-0.5, -0.5); local llx, lly = p(-0.5, 0.5); local urx, ury = p(0.5, -0.5); local lrx, lry = p(0.5, 0.5)
  tex:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end

-- reservas de texturas
local function Pool(make)
  local p = { list = {}, used = 0 }
  function p:Get() self.used = self.used + 1; local x = self.list[self.used]; if not x then x = make(); self.list[self.used] = x end; x:Show(); return x end
  function p:Reset() for i = 1, #self.list do self.list[i]:Hide() end; self.used = 0 end
  return p
end

local function CursorFrac()
  local c = win.content
  local x, y = GetCursorPosition()
  local s = c:GetEffectiveScale()
  x, y = x / s, y / s
  return (x - c:GetLeft()) / c:GetWidth(), (c:GetTop() - y) / c:GetHeight()
end

local function Clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function SetScroll(h, v)
  local cw, ch = VW * S.zoom, VH * S.zoom
  win.view:SetHorizontalScroll(Clamp(h, 0, cw - VW))
  win.view:SetVerticalScroll(Clamp(v, 0, ch - VH))
end

local function Floor() local fl = win.floors and win.floors[S.floor]; return fl end

-- dibuja el mapa
local function DrawMap()
  local c = win.content
  local W, H = VW * S.zoom, VH * S.zoom
  c:SetSize(W, H)
  for i = 1, 12 do win.tiles[i]:Hide() end
  win.atlas:Hide(); win.nomap:Hide()
  local fl = Floor()
  if fl and fl.game then
    local t = W * 256 / 1002
    for i = 1, 12 do
      local tex = win.tiles[i]
      tex:SetSize(t, t); tex:ClearAllPoints(); tex:SetPoint("TOPLEFT", ((i - 1) % 4) * t, -math.floor((i - 1) / 4) * t)
      tex:SetTexture("Interface\\WorldMap\\" .. fl.file .. "\\" .. fl.base .. i); tex:Show()
    end
  elseif fl and fl.atlas then
    win.atlas:SetSize(H, H); win.atlas:ClearAllPoints(); win.atlas:SetPoint("TOPLEFT", (W - H) / 2, 0)
    if IsAddOnLoaded(MAPAS) then win.atlas:SetTexture(MAPDIR .. fl.atlas); win.atlas:Show()
    else win.nomap:SetText("Falta el complemento «" .. MAPAS .. "»: instálalo junto a Pathwatch Raid Tools para ver los mapas de Clásico y Burning Crusade."); win.nomap:Show() end
  else
    win.nomap:SetText(S.inst and "No hay mapa para esta instancia (o el mapa del mundo estaba abierto: ciérralo y vuelve a elegirla). Puedes planificar igual sobre la cuadrícula." or "Elige una instancia a la izquierda.")
    win.nomap:Show()
  end
end

-- dibuja pulls y dibujos
local function Dots(pool, x1, y1, x2, y2, col, alpha, size)
  local W, H = VW * S.zoom, VH * S.zoom
  local dx, dy = (x2 - x1) * VW, (y2 - y1) * VH
  local n = math.max(1, math.floor(math.sqrt(dx * dx + dy * dy) / 9))
  for i = 0, n do
    local t = i / n
    local d = pool:Get()
    d:SetSize(size or 4, size or 4); d:SetVertexColor(col[1], col[2], col[3], alpha or 0.9)
    d:ClearAllPoints(); d:SetPoint("CENTER", win.content, "TOPLEFT", (x1 + (x2 - x1) * t) * W, -(y1 + (y2 - y1) * t) * H)
  end
end
local function Arrow(pool, x1, y1, x2, y2, col)
  local W, H = VW * S.zoom, VH * S.zoom
  local a = pool:Get()
  a:SetSize(22 * math.sqrt(S.zoom), 22 * math.sqrt(S.zoom)); a:SetVertexColor(col[1], col[2], col[3])
  a:ClearAllPoints(); a:SetPoint("CENTER", win.content, "TOPLEFT", x2 * W, -y2 * H)
  local theta = math.atan2(-(y2 - y1) * H, (x2 - x1) * W)
  Rotate(a, theta - math.pi / 2)
end

local function PullMarker(i)
  local m = win.markers[i]
  if m then return m end
  m = CreateFrame("Button", nil, win.content)
  m:SetFrameLevel(win.content:GetFrameLevel() + 5)
  m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  m.bg = m:CreateTexture(nil, "ARTWORK"); m.bg:SetAllPoints(); m.bg:SetTexture(P.MEDIA .. "Circle")
  m.ring = m:CreateTexture(nil, "OVERLAY"); m.ring:SetPoint("TOPLEFT", -4, 4); m.ring:SetPoint("BOTTOMRIGHT", 4, -4); m.ring:SetTexture(P.MEDIA .. "Ring")
  m.n = UI.Text(m, 12, C.text, "OUTLINE", "OVERLAY"); m.n:SetPoint("CENTER", 0, 0)
  m:SetScript("OnMouseDown", function(self, btn)
    if btn ~= "LeftButton" then return end
    S.sel = self.index; R:Refresh()
    if S.tool == "pull" or S.tool == "move" then self.dragging = true end
  end)
  m:SetScript("OnMouseUp", function(self, btn)
    if btn == "RightButton" then
      S.sel = self.index; R:Refresh()
      local r = S.route
      UI.Menu():Open(nil, {
        { text = "Pull " .. self.index, title = true },
        { text = "Avisar al grupo", func = function() R:Announce(r, self.index, "GROUP") end },
        { text = "Empezar aquí el modo en vivo", func = function() R:StartLive(r, self.index) end },
        { text = "Borrar este pull", color = C.bad, func = function() table.remove(r.pulls, self.index); S.sel = nil; R:Refresh() end },
      })
    end
    if self.dragging then self.dragging = nil; R:Refresh() end
  end)
  m:SetScript("OnUpdate", function(self)
    if not self.dragging then return end
    local p = S.route and S.route.pulls[self.index]
    if not p then self.dragging = nil return end
    local fx, fy = CursorFrac()
    p.x, p.y = Clamp(fx, 0, 1), Clamp(fy, 0, 1)
    local W, H = VW * S.zoom, VH * S.zoom
    self:ClearAllPoints(); self:SetPoint("CENTER", win.content, "TOPLEFT", p.x * W, -p.y * H)
  end)
  m:SetScript("OnEnter", function(self)
    local p = S.route and S.route.pulls[self.index]
    if not p then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Pull " .. self.index, C.accent[1], C.accent[2], C.accent[3])
    if p.note and p.note ~= "" then GameTooltip:AddLine(p.note, 1, 1, 1, true) end
    if p.count and p.count ~= "" then GameTooltip:AddLine("Cantidad: " .. p.count, 0.8, 0.8, 0.8) end
    if p.cc and p.cc ~= "" then GameTooltip:AddLine("Control y marcas: " .. p.cc, 1, 0.82, 0.3, true) end
    GameTooltip:AddLine("Arrastra para mover · Clic derecho: más", 0.55, 0.6, 0.66)
    GameTooltip:Show()
  end)
  m:SetScript("OnLeave", function() GameTooltip:Hide() end)
  win.markers[i] = m
  return m
end

local function DrawObjects()
  local r = S.route
  local W, H = VW * S.zoom, VH * S.zoom
  win.dots:Reset(); win.heads:Reset(); win.texts:Reset(); win.marks:Reset()
  for _, m in ipairs(win.markers) do m:Hide() end
  if not r then return end
  -- línea de ruta entre pulls seguidos de la misma planta
  if mdb().path then
    local prev
    for _, p in ipairs(r.pulls) do
      if (p.floor or 1) == S.floor then
        if prev then Dots(win.dots, prev.x, prev.y, p.x, p.y, { 1, 1, 1 }, 0.35, 3) end
        prev = p
      else prev = nil end
    end
  end
  for _, d in ipairs(r.draw) do
    if (d.floor or 1) == S.floor then
      local col = COLORS[d.color or 1] or COLORS[1]
      if d.t == "line" or d.t == "arrow" then
        Dots(win.dots, d.x1, d.y1, d.x2, d.y2, col, 0.95, 5)
        if d.t == "arrow" then Arrow(win.heads, d.x1, d.y1, d.x2, d.y2, col) end
      elseif d.t == "text" then
        local fs = win.texts:Get()
        fs:SetText(d.text or ""); fs:SetTextColor(col[1], col[2], col[3])
        fs:ClearAllPoints(); fs:SetPoint("CENTER", win.content, "TOPLEFT", d.x1 * W, -d.y1 * H)
      elseif d.t == "mark" then
        local t = win.marks:Get()
        local s = 20 * math.sqrt(S.zoom)
        t:SetSize(s, s); t:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. (d.icon or 8))
        t:ClearAllPoints(); t:SetPoint("CENTER", win.content, "TOPLEFT", d.x1 * W, -d.y1 * H)
      end
    end
  end
  for i, p in ipairs(r.pulls) do
    if (p.floor or 1) == S.floor then
      local m = PullMarker(i)
      m.index = i
      local s = 24 * math.sqrt(S.zoom)
      m:SetSize(s, s)
      local col = COLORS[p.color or 1] or COLORS[1]
      m.bg:SetVertexColor(col[1] * 0.75, col[2] * 0.75, col[3] * 0.75, 0.95)
      m.ring:SetVertexColor(1, 1, 1, i == S.sel and 1 or 0)
      m.n:SetText(i)
      if R.live and R.live.route == r and R.live.idx == i then m.ring:SetVertexColor(1, 0.82, 0.2, 1) end
      m:ClearAllPoints(); m:SetPoint("CENTER", win.content, "TOPLEFT", p.x * W, -p.y * H)
      m:Show()
    end
  end
end

-- tu posición y la del grupo
local function DrawPlayers()
  if not win or not win:IsShown() then return end
  win.me:Hide(); win.party:Reset()
  local fl = Floor()
  if not (mdb().dots and fl and fl.game and S.inst and S.inst.area) then return end
  if WorldMapFrame and WorldMapFrame:IsShown() then return end
  SetMapToCurrentZone()
  local area = GetCurrentMapAreaID and GetCurrentMapAreaID()
  if not area or (area - 1 ~= S.inst.area and area ~= S.inst.area) then return end
  local lvl = GetCurrentMapDungeonLevel and GetCurrentMapDungeonLevel() or 0
  if (fl.level or 0) ~= 0 and lvl ~= fl.level then return end
  local W, H = VW * S.zoom, VH * S.zoom
  local x, y = GetPlayerMapPosition("player")
  if x and (x > 0 or y > 0) then
    win.me:ClearAllPoints(); win.me:SetPoint("CENTER", win.content, "TOPLEFT", x * W, -y * H)
    Rotate(win.me, GetPlayerFacing and GetPlayerFacing() or 0)
    win.me:Show()
  end
  P:ForGroup(function(unit, name, class)
    if UnitIsUnit(unit, "player") then return end
    local px, py = GetPlayerMapPosition(unit)
    if px and (px > 0 or py > 0) then
      local d = win.party:Get()
      local rr, gg, bb = UI.ClassRGB(class)
      d:SetVertexColor(rr, gg, bb)
      d:ClearAllPoints(); d:SetPoint("CENTER", win.content, "TOPLEFT", px * W, -py * H)
    end
  end)
end
function R:PlayerPos()
  local fl = Floor()
  if not (fl and fl.game and S.inst and S.inst.area) or (WorldMapFrame and WorldMapFrame:IsShown()) then return end
  SetMapToCurrentZone()
  local area = GetCurrentMapAreaID()
  if area - 1 ~= S.inst.area and area ~= S.inst.area then return end
  local lvl = GetCurrentMapDungeonLevel() or 0
  if (fl.level or 0) ~= 0 and lvl ~= fl.level then return end
  local x, y = GetPlayerMapPosition("player")
  if x and (x > 0 or y > 0) then return x, y end
end

-- clic en el mapa según la herramienta
local pendingLine
local function MapClick(btn)
  local r = S.route
  if not r or btn ~= "LeftButton" then return end
  local fx, fy = CursorFrac()
  if fx < 0 or fx > 1 or fy < 0 or fy > 1 then return end
  local tool = S.tool
  if tool == "pull" then
    table.insert(r.pulls, { x = fx, y = fy, floor = S.floor, color = S.color, note = "", count = "", cc = "" })
    S.sel = #r.pulls
  elseif tool == "line" or tool == "arrow" then
    if not pendingLine then pendingLine = { fx, fy }; win.hint:SetText("Ahora haz clic donde acaba.") return end
    table.insert(r.draw, { t = tool, floor = S.floor, x1 = pendingLine[1], y1 = pendingLine[2], x2 = fx, y2 = fy, color = S.color })
    pendingLine = nil
  elseif tool == "text" then
    UI.Prompt("Texto en el mapa", "", function(t) if t and t ~= "" then table.insert(r.draw, { t = "text", floor = S.floor, x1 = fx, y1 = fy, text = t, color = S.color }); R:Refresh() end end)
    return
  elseif tool == "mark" then
    table.insert(r.draw, { t = "mark", floor = S.floor, x1 = fx, y1 = fy, icon = S.mark })
  elseif tool == "erase" then
    local best, bd
    for i, d in ipairs(r.draw) do
      if (d.floor or 1) == S.floor then
        local dist
        if d.t == "line" or d.t == "arrow" then
          local ax, ay, bx, by = d.x1 * VW, d.y1 * VH, d.x2 * VW, d.y2 * VH
          local px, py = fx * VW, fy * VH
          local vx, vy = bx - ax, by - ay
          local t = Clamp(((px - ax) * vx + (py - ay) * vy) / math.max(1, vx * vx + vy * vy), 0, 1)
          local cx, cy = ax + vx * t - px, ay + vy * t - py
          dist = math.sqrt(cx * cx + cy * cy)
        else
          local cx, cy = (d.x1 - fx) * VW, (d.y1 - fy) * VH
          dist = math.sqrt(cx * cx + cy * cy)
        end
        if dist < 14 / math.sqrt(S.zoom) and (not bd or dist < bd) then best, bd = i, dist end
      end
    end
    if best then table.remove(r.draw, best) end
  end
  R:Refresh()
end

local TOOLS = {
  { "pull", "Pull", "Interface\\Icons\\Ability_Warrior_Charge", "Clic en el mapa: nuevo pull. Arrastra un pull para moverlo." },
  { "arrow", "Flecha", "Interface\\Icons\\Ability_Hunter_Pathfinding", "Dos clics: dónde empieza y dónde acaba." },
  { "line", "Línea", "Interface\\Icons\\INV_Misc_Rope_01", "Dos clics: dónde empieza y dónde acaba." },
  { "text", "Texto", "Interface\\Icons\\INV_Misc_Note_01", "Clic: escribe un texto en el mapa." },
  { "mark", "Marca", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", "Clic: pone la marca elegida. Clic en el botón para cambiarla." },
  { "erase", "Borrar", "Interface\\Icons\\Spell_Shadow_SacrificialShield", "Clic sobre una flecha, línea, texto o marca para borrarla." },
}

local function BuildWindow()
  win = CreateFrame("Frame", "PathwatchRT_Rutas", UIParent)
  R.win = win
  win:SetSize(230 + VW + 260 + 40, VH + 126)
  win:SetFrameStrata("HIGH"); win:SetToplevel(true); win:SetClampedToScreen(true); win:SetMovable(true); win:EnableMouse(true)
  win.bg = UI.Tex(win, "BACKGROUND", C.bg, 0.97); win.bg:SetAllPoints()
  win.edge = UI.Border(win, C.lineHi)
  UI.Shadow(win, 12)
  tinsert(UISpecialFrames, "PathwatchRT_Rutas")
  local head = CreateFrame("Frame", nil, win); head:SetHeight(36); head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
  head:EnableMouse(true); head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() win:StartMoving() end)
  head:SetScript("OnDragStop", function() win:StopMovingOrSizing(); local p, _, rp, x, y = win:GetPoint(); mdb().point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) } end)
  head.bg = UI.Tex(head, "BACKGROUND", C.card, 1); head.bg:SetAllPoints()
  local logo = head:CreateTexture(nil, "ARTWORK"); logo:SetSize(26, 26); logo:SetPoint("LEFT", 8, 0); logo:SetTexture(P.MEDIA .. "Logo")
  win.title = UI.Text(head, 14, C.text); win.title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
  local close = UI.Button(head, "x", 26, 22, "flat", function() win:Hide() end); close:SetPoint("RIGHT", -6, 0)

  -- izquierda: instancias y rutas
  local left = UI.Card(win, "Instancias", "Interface\\Icons\\INV_Misc_Map_01")
  left:SetPoint("TOPLEFT", 10, -46); left:SetPoint("BOTTOMLEFT", 10, 10); left:SetWidth(230)
  local here = UI.Button(left, "Aquí", 50, 20, "primary", function() local e = R:CurrentInst(); if e then R:Select(e) else P:Print("no estás en una mazmorra o banda.") end end)
  here:SetPoint("TOPRIGHT", -8, -9); here.tip = { "Aquí", "Abre la instancia en la que estás." }
  win.ilist = UI.List(left, 22, function(r)
    r.t = UI.Text(r, 11, C.text); r.t:SetPoint("LEFT", 8, 0); r.t:SetPoint("RIGHT", -24, 0); r.t:SetJustifyH("LEFT")
    r.n = UI.Text(r, 9, C.accent); r.n:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnClick", function(self) if self.data.head then win.collapsed[self.data.head] = not win.collapsed[self.data.head]; R:Refresh() else R:Select(self.data.e) end end)
  end, function(r, d)
    if d.head then
      r.t:SetText("|cff40dcc8" .. (win.collapsed[d.head] and "+ " or "- ") .. d.label .. "|r"); r.n:SetText(""); r:SetSelected(false)
    else
      r.t:SetText("   " .. d.e.name); local n = #R:Routes(d.e.id); r.n:SetText(n > 0 and n or ""); r:SetSelected(S.inst == d.e)
    end
  end)
  win.ilist:SetPoint("TOPLEFT", 8, -38); win.ilist:SetPoint("BOTTOMRIGHT", -12, 8)
  win.collapsed = { ["0m"] = true, ["0b"] = true, ["1m"] = true, ["1b"] = true }

  -- centro: barra de herramientas, mapa y plantas
  local top = CreateFrame("Frame", nil, win); top:SetHeight(28)
  top:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0); top:SetWidth(VW)
  win.toolBtns = {}
  local prev
  for _, t in ipairs(TOOLS) do
    local b = UI.Button(top, t[2], 70, 26, "ghost", function()
      if t[1] == "mark" and S.tool == "mark" then
        local items = {}
        for i = 8, 1, -1 do items[#items + 1] = { text = ({ "Estrella", "Círculo", "Diamante", "Triángulo", "Luna", "Cuadrado", "Cruz", "Calavera" })[i], checked = S.mark == i, func = function() S.mark = i; win.toolBtns.mark:SetIcon("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i, 16, true) end } end
        UI.Menu():Open(win.toolBtns.mark, items)
      end
      S.tool = t[1]; pendingLine = nil; R:Refresh()
    end)
    b:SetIcon(t[3], 16, t[1] == "mark"); UI.Fit(b, 26, 70); b.tip = { t[2], t[4] }
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT") end
    win.toolBtns[t[1]] = b; prev = b
  end
  win.colorBtn = UI.Button(top, "Color", 70, 26, "ghost", function()
    local items = {}
    for i, n in ipairs(COLORNAME) do items[#items + 1] = { text = n, color = COLORS[i], checked = S.color == i, func = function() S.color = i; local sel = S.route and S.sel and S.route.pulls[S.sel]; if sel then sel.color = i end; R:Refresh() end } end
    UI.Menu():Open(win.colorBtn, items)
  end)
  win.colorBtn:SetPoint("LEFT", prev, "RIGHT", 10, 0)
  win.colorSw = win.colorBtn:CreateTexture(nil, "ARTWORK"); win.colorSw:SetSize(10, 10); win.colorSw:SetPoint("LEFT", 8, 0); win.colorSw:SetTexture(P.MEDIA .. "Circle")
  win.colorBtn.text:ClearAllPoints(); win.colorBtn.text:SetPoint("LEFT", 22, 0)
  local zr = UI.ButtonRow(top, { { "+", "ghost", function() R:Zoom(1.25) end, { "Acercar", "También con la rueda del ratón." } }, { "-", "ghost", function() R:Zoom(0.8) end }, { "1:1", "ghost", function() S.zoom = 1; R:Refresh() end } }, 26, 4)
  zr[3]:ClearAllPoints(); zr[3]:SetPoint("RIGHT", top, "RIGHT", 0, 0)
  zr[2]:ClearAllPoints(); zr[2]:SetPoint("RIGHT", zr[3], "LEFT", -4, 0)
  zr[1]:ClearAllPoints(); zr[1]:SetPoint("RIGHT", zr[2], "LEFT", -4, 0)

  local frame = CreateFrame("Frame", nil, win); frame:SetSize(VW + 2, VH + 2); frame:SetPoint("TOPLEFT", top, "BOTTOMLEFT", -1, -6)
  frame.edge = UI.Border(frame, C.lineHi)
  local view = CreateFrame("ScrollFrame", nil, frame); view:SetSize(VW, VH); view:SetPoint("TOPLEFT", 1, -1)
  win.view = view
  local content = CreateFrame("Frame", nil, view); content:SetSize(VW, VH)
  view:SetScrollChild(content)
  win.content = content
  content.bg = UI.Tex(content, "BACKGROUND", { 0.06, 0.07, 0.08 }, 1); content.bg:SetAllPoints()
  win.grid = {}
  win.tiles = {}
  for i = 1, 12 do win.tiles[i] = content:CreateTexture(nil, "BORDER") end
  win.atlas = content:CreateTexture(nil, "BORDER")
  win.nomap = UI.Text(view, 12, C.dim); win.nomap:SetPoint("CENTER"); win.nomap:SetWidth(VW - 120)
  win.dots = Pool(function() local t = content:CreateTexture(nil, "ARTWORK"); t:SetTexture(P.MEDIA .. "Circle"); return t end)
  win.heads = Pool(function() local t = content:CreateTexture(nil, "OVERLAY"); t:SetTexture("Interface\\Minimap\\MinimapArrow"); return t end)
  win.marks = Pool(function() return content:CreateTexture(nil, "OVERLAY") end)
  win.texts = Pool(function() return UI.Text(content, 13, C.text, "OUTLINE", "OVERLAY") end)
  win.party = Pool(function() local t = content:CreateTexture(nil, "OVERLAY"); t:SetTexture(P.MEDIA .. "Circle"); t:SetSize(9, 9); return t end)
  win.me = content:CreateTexture(nil, "OVERLAY"); win.me:SetTexture("Interface\\Minimap\\MinimapArrow"); win.me:SetSize(26, 26); win.me:Hide()
  win.markers = {}
  -- ratón: izquierdo según la herramienta, derecho para mover el mapa, rueda para el zoom
  content:EnableMouse(true)
  content:SetScript("OnMouseDown", function(_, btn)
    if btn == "RightButton" or S.tool == "move" then
      local x, y = GetCursorPosition()
      win.pan = { x = x, y = y, h = view:GetHorizontalScroll(), v = view:GetVerticalScroll(), moved = false }
    end
  end)
  content:SetScript("OnMouseUp", function(_, btn)
    local pan = win.pan
    win.pan = nil
    if pan and pan.moved then return end
    if btn == "LeftButton" and S.tool ~= "move" then MapClick(btn) end
  end)
  content:SetScript("OnUpdate", function()
    local pan = win.pan
    if not pan then return end
    local x, y = GetCursorPosition()
    local s = content:GetEffectiveScale()
    local dx, dy = (x - pan.x) / s, (y - pan.y) / s
    if math.abs(dx) + math.abs(dy) > 3 then pan.moved = true end
    SetScroll(pan.h - dx, pan.v + dy)
  end)
  view:EnableMouseWheel(true)
  view:SetScript("OnMouseWheel", function(_, d) R:Zoom(d > 0 and 1.2 or 1 / 1.2, true) end)

  local bottom = CreateFrame("Frame", nil, win); bottom:SetHeight(26)
  bottom:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 1, -6); bottom:SetWidth(VW)
  win.floorBtns = {}
  win.hint = UI.Text(bottom, 10, C.dim); win.hint:SetPoint("RIGHT", 0, 0); win.hint:SetJustifyH("RIGHT")
  win.bottom = bottom

  -- derecha: rutas y pulls
  local right = UI.Card(win, "Ruta", "Interface\\Icons\\Ability_Hunter_Pathfinding")
  right:SetPoint("TOPLEFT", frame, "TOPRIGHT", 10, 34); right:SetPoint("BOTTOMRIGHT", -10, 10)
  win.right = right
  win.routeChoice = UI.Choice(right, 238, function()
    local out = {}
    if S.inst then for _, r in ipairs(R:Routes(S.inst.id)) do out[#out + 1] = { r.id, r.name .. (mdb().active[S.inst.id] == r.id and "  (activa)" or "") } end end
    return out
  end, function() return S.route and S.route.id end, function(id) S.route = R:Get(id); S.sel = nil; R:Refresh() end)
  win.routeChoice:SetPoint("TOPLEFT", 10, -38)
  local rb = UI.ButtonRow(right, {
    { "Nueva", "primary", function() if S.inst then UI.Prompt("Nombre de la ruta", "Ruta " .. (#R:Routes(S.inst.id) + 1), function(n) if n and n ~= "" then S.route = R:New(S.inst.id, n); R:Refresh() end end) end end },
    { "Más", "ghost", function(self)
      local r = S.route
      if not r then return end
      UI.Menu():Open(self, {
        { text = "Hacerla la ruta activa", checked = mdb().active[r.inst] == r.id, func = function() mdb().active[r.inst] = r.id; R:Refresh() end },
        { text = "Renombrar", func = function() UI.Prompt("Nombre de la ruta", r.name, function(n) if n and n ~= "" then r.name = n; R:Refresh() end end) end },
        { text = "Duplicar", func = function() local c = U.Copy(r); c.id = NewId(); c.name = r.name .. " (copia)"; table.insert(mdb().routes, c); S.route = c; R:Refresh() end },
        { text = "Mandar al grupo", func = function() R:Share(r) end },
        { text = "Exportar en texto", func = function() UI.CopyBox("Ruta " .. r.name, R:Export(r)) end },
        { text = "Importar de texto", func = function() UI.CopyBox("Pega aquí una ruta (!PRT2!ruta!...)", "", function(t) local x = R:Import(t); if x then R:Select(BYID[x.inst]); S.route = x; R:Refresh() end end, "Importar") end },
        { text = "Vaciar dibujos de esta planta", func = function() for i = #r.draw, 1, -1 do if (r.draw[i].floor or 1) == S.floor then table.remove(r.draw, i) end end; R:Refresh() end },
        { text = "Borrar la ruta", color = C.bad, func = function() UI.Confirm("¿Borrar la ruta " .. r.name .. "?", function() R:Delete(r); S.route = R:Active(r.inst); S.sel = nil; R:Refresh() end) end },
      })
    end },
    { "Pull aquí", "ghost", function()
      local r = S.route
      if not r then return end
      local x, y = R:PlayerPos()
      if not x then P:Print("tienes que estar dentro, en esta planta, y con un mapa del juego.") return end
      table.insert(r.pulls, { x = x, y = y, floor = S.floor, color = S.color, note = "", count = "", cc = "" }); S.sel = #r.pulls; R:Refresh()
    end, { "Pull aquí", "Pone un pull donde estás ahora (dentro de la instancia)." } },
  }, 24)
  rb[1]:SetPoint("TOPLEFT", 10, -66)

  win.plist = UI.List(right, 30, function(r)
    r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(16, 16); r.dot:SetPoint("LEFT", 6, 0); r.dot:SetTexture(P.MEDIA .. "Circle")
    r.num = UI.Text(r.dot and r or r, 10, C.text, "OUTLINE", "OVERLAY"); r.num:SetPoint("CENTER", r.dot, "CENTER")
    r.t = UI.Text(r, 11, C.text); r.t:SetPoint("LEFT", 28, 0); r.t:SetPoint("RIGHT", -50, 0); r.t:SetJustifyH("LEFT")
    r.c = UI.Text(r, 10, C.dim); r.c:SetPoint("RIGHT", -6, 0)
    r:SetScript("OnClick", function(self)
      S.sel = self.index
      local p = S.route.pulls[self.index]
      if p and (p.floor or 1) ~= S.floor then S.floor = p.floor or 1 end
      R:Refresh()
    end)
  end, function(r, p, i)
    local col = COLORS[p.color or 1] or COLORS[1]
    r.dot:SetVertexColor(col[1], col[2], col[3]); r.num:SetText(i)
    local fl = win.floors and win.floors[p.floor or 1]
    r.t:SetText(((p.note ~= "" and p.note) or "Pull " .. i) .. ((fl and #win.floors > 1) and (" |cff8c99a8· " .. fl.label .. "|r") or ""))
    r.c:SetText(p.count or "")
    r:SetSelected(i == S.sel)
  end)
  win.plist:SetPoint("TOPLEFT", 8, -98); win.plist:SetPoint("BOTTOMRIGHT", -12, 232)
  win.plist:SetEmpty("Elige «Pull» y haz clic en el mapa.")
  win.total = UI.Text(right, 10, C.dim); win.total:SetPoint("TOPLEFT", win.plist, "BOTTOMLEFT", 2, -4)

  -- editor del pull elegido
  local ed = CreateFrame("Frame", nil, right); ed:SetPoint("TOPLEFT", win.plist, "BOTTOMLEFT", 0, -22); ed:SetPoint("BOTTOMRIGHT", -10, 8)
  win.ed = ed
  ed.title = UI.Text(ed, 12, C.accent); ed.title:SetPoint("TOPLEFT", 2, 0)
  local function field(label, key, y, hint)
    local f = UI.Field(ed, label, 236, hint); f:SetPoint("TOPLEFT", 2, y)
    f.onCommit = function(e) local p = S.route and S.sel and S.route.pulls[S.sel]; if p then p[key] = e:GetText() or ""; R:Refresh() end end
    return f
  end
  ed.note = field("Nota", "note", -32, "Qué es este pull")
  ed.count = field("Cantidad (bichos o %)", "count", -78, "Ej.: 6 o 12%")
  ed.cc = field("Control y marcas", "cc", -124, "Ej.: Calavera primero, Luna oveja")
  local eb = UI.ButtonRow(ed, {
    { "Subir", "ghost", function() R:MovePull(-1) end }, { "Bajar", "ghost", function() R:MovePull(1) end },
    { "Avisar", "ghost", function() if S.route and S.sel then R:Announce(S.route, S.sel, "GROUP") end end },
    { "Borrar", "danger", function() if S.route and S.sel then table.remove(S.route.pulls, S.sel); S.sel = nil; R:Refresh() end end },
  }, 22, 4)
  eb[1]:SetPoint("BOTTOMLEFT", 2, 0)

  win:SetScript("OnShow", function() R:Refresh() end)
  win:SetScript("OnHide", function() win.pan = nil; pendingLine = nil end)
  win.ticker = P:Every(0.25, function() if win:IsShown() then DrawPlayers() end end)
  win:Hide()
end

function R:MovePull(d)
  local r = S.route
  if not (r and S.sel) then return end
  local j = S.sel + d
  if j < 1 or j > #r.pulls then return end
  r.pulls[S.sel], r.pulls[j] = r.pulls[j], r.pulls[S.sel]
  S.sel = j
  self:Refresh()
end

function R:Zoom(f, atCursor)
  local old = S.zoom
  local z = Clamp(old * f, 1, 4)
  if z == old then return end
  local view = win.view
  local cx, cy = VW / 2, VH / 2
  if atCursor then
    local x, y = GetCursorPosition()
    local s = view:GetEffectiveScale()
    cx, cy = x / s - view:GetLeft(), view:GetTop() - y / s
  end
  local fx = (view:GetHorizontalScroll() + cx) / (VW * old)
  local fy = (view:GetVerticalScroll() + cy) / (VH * old)
  S.zoom = z
  self:Refresh()
  SetScroll(fx * VW * z - cx, fy * VH * z - cy)
end

function R:Select(e)
  if not win then BuildWindow() end
  S.inst = e; S.floor = 1; S.sel = nil; S.zoom = 1
  mdb().lastInst = e.id
  win.floors = self:Floors(e)
  S.route = self:Active(e.id)
  if win:IsShown() then self:Refresh() end
  win.view:SetHorizontalScroll(0); win.view:SetVerticalScroll(0)
end

function R:Refresh()
  if not win then return end
  -- lista de instancias
  local rows = {}
  for _, ex in ipairs({ 2, 1, 0 }) do
    for _, k in ipairs({ "m", "b" }) do
      local key = ex .. k
      rows[#rows + 1] = { head = key, label = EXP[ex] .. (k == "m" and ": mazmorras" or ": bandas") }
      if not win.collapsed[key] then
        for _, e in ipairs(INST) do if e.exp == ex and e.kind == k then rows[#rows + 1] = { e = e } end end
      end
    end
  end
  win.ilist:SetData(rows)
  win.title:SetText("Rutas de mazmorra" .. (S.inst and ("  |cff8c99a8·|r  " .. S.inst.name) or ""))
  for k, b in pairs(win.toolBtns) do b:SetActive(S.tool == k) end
  local col = COLORS[S.color]; win.colorSw:SetVertexColor(col[1], col[2], col[3])
  -- plantas
  for _, b in ipairs(win.floorBtns) do b:Hide() end
  local prev
  for i, fl in ipairs(win.floors or {}) do
    local b = win.floorBtns[i] or UI.Button(win.bottom, "", 80, 24, "ghost")
    win.floorBtns[i] = b
    b.text:SetText(fl.label); UI.Fit(b, 20, 60)
    b:SetScript("OnClick", function() S.floor = i; S.sel = nil; pendingLine = nil; R:Refresh() end)
    b:SetActive(i == S.floor)
    b:ClearAllPoints(); if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("LEFT") end
    b:Show(); prev = b
  end
  if not (win.floors and win.floors[S.floor]) then S.floor = 1 end
  local tip = ({ pull = "Clic: nuevo pull · arrastra para mover", arrow = "Flecha: dos clics", line = "Línea: dos clics", text = "Clic: texto", mark = "Clic: marca (otro clic en el botón para cambiarla)", erase = "Clic sobre un dibujo para borrarlo" })[S.tool] or ""
  win.hint:SetText(pendingLine and "Ahora haz clic donde acaba." or (tip .. "  ·  rueda: zoom  ·  botón derecho: mover el mapa"))
  DrawMap()
  DrawObjects()
  DrawPlayers()
  -- derecha
  UI.Shown(win.right, S.inst ~= nil)
  win.routeChoice:Refresh()
  if not S.route then win.routeChoice.text:SetText(S.inst and "Sin rutas: pulsa «Nueva»" or "-") end
  local r = S.route
  win.plist:SetData(r and r.pulls or {})
  local total = 0
  for _, p in ipairs(r and r.pulls or {}) do total = total + (tonumber((p.count or ""):match("[%d%.]+")) or 0) end
  local pct = r and r.pulls[1] and (r.pulls[1].count or ""):find("%%")
  win.total:SetText(r and (#r.pulls .. " pulls · total: " .. total .. (pct and "%" or "")) or "")
  local p = r and S.sel and r.pulls[S.sel]
  UI.Shown(win.ed, p ~= nil)
  if p then
    win.ed.title:SetText("Pull " .. S.sel)
    win.ed.note:SetText(p.note or ""); win.ed.count:SetText(p.count or ""); win.ed.cc:SetText(p.cc or "")
  end
end

function R:Open(e)
  if not IsAddOnLoaded(MAPAS) then pcall(LoadAddOn, MAPAS) end
  if not win then BuildWindow() end
  local d = mdb()
  win:SetScale(d.scale or 0.9)
  win:ClearAllPoints(); win:SetPoint(d.point[1], UIParent, d.point[2], d.point[3], d.point[4])
  e = e or self:CurrentInst() or S.inst or BYID[d.lastInst or 0] or BYID[631]
  if e ~= S.inst or not win.floors or #win.floors == 0 then self:Select(e) end
  if e then win.collapsed[e.exp .. e.kind] = nil end
  win:Show()
  self:Refresh()
end
function R:Toggle() if win and win:IsShown() then win:Hide() else self:Open() end end

-------------------------------------------------------------------------------
-- En vivo: «Siguiente pull»
-------------------------------------------------------------------------------
function R:Announce(r, i, chan)
  local p = r and r.pulls[i]
  if not p then return end
  local txt = ("Pull %d/%d"):format(i, #r.pulls)
  if p.note and p.note ~= "" then txt = txt .. ": " .. p.note end
  if p.cc and p.cc ~= "" then txt = txt .. " · " .. p.cc end
  P:Say(txt, chan or mdb().announce)
end
local panel
local function Panel()
  if panel then return panel end
  panel = UI.Floating("rutas", {
    title = "Siguiente pull", icon = "Interface\\Icons\\INV_Misc_Map_01", width = 240, maxRows = 6, point = { "RIGHT", "RIGHT", -260, 120 },
    empty = "Sin ruta en esta instancia.",
    menu = function(_, items)
      items[#items + 1] = { text = "Anterior", func = function() R:Step(-1) end }
      items[#items + 1] = { text = "Siguiente", func = function() R:Step(1) end }
      items[#items + 1] = { text = "Avisar al grupo", func = function() if R.live then R:Announce(R.live.route, R.live.idx, "GROUP") end end }
      items[#items + 1] = { text = "Abrir el mapa", func = function() R:Open() end }
    end,
  })
  function panel:Refresh()
    local L = R.live
    local lines = {}
    if L and L.route then
      local p = L.route.pulls[L.idx]
      self.head.right:SetText(L.idx <= #L.route.pulls and (L.idx .. "/" .. #L.route.pulls) or "fin")
      if p then
        local col = COLORS[p.color or 1] or COLORS[1]
        lines[#lines + 1] = { left = "Pull " .. L.idx .. ((p.note ~= "" and (": " .. p.note)) or ""), right = p.count or "", r = col[1], g = col[2], b = col[3], click = function(btn) R:Step(btn == "RightButton" and -1 or 1) end, tip = { "Clic: siguiente · Clic derecho: anterior" } }
        if p.cc and p.cc ~= "" then lines[#lines + 1] = { left = p.cc, r = 1, g = 0.82, b = 0.3 } end
        local n = L.route.pulls[L.idx + 1]
        if n then lines[#lines + 1] = { left = "Después: " .. ((n.note ~= "" and n.note) or ("pull " .. (L.idx + 1))), right = n.count or "", r = 0.6, g = 0.65, b = 0.7 } end
      else
        lines[#lines + 1] = { left = "Ruta terminada", r = 0.36, g = 0.86, b = 0.46, click = function() R:Step(-1) end }
      end
    end
    self:SetLines(lines)
  end
  return panel
end
function R:StartLive(r, idx)
  if not r then return end
  self.live = { route = r, idx = idx or 1 }
  if mdb().floating then Panel():Open() end
  if panel then panel:Refresh() end
  if win and win:IsShown() then self:Refresh() end
end
function R:Step(d)
  local L = self.live
  if not L then return end
  L.idx = Clamp(L.idx + d, 1, #L.route.pulls + 1)
  if panel then panel:Refresh() end
  if d > 0 and mdb().announce ~= "NONE" and L.route.pulls[L.idx] then self:Announce(L.route, L.idx) end
  if win and win:IsShown() then self:Refresh() end
end
local combatStart
P:On("PLAYER_REGEN_DISABLED", function() combatStart = GetTime() end)
P:On("PLAYER_REGEN_ENABLED", function()
  if not (P:Active("rutas") and mdb().live and mdb().autoNext and R.live and combatStart) then return end
  if GetTime() - combatStart < 4 or UnitIsDeadOrGhost("player") then return end
  local e = R:CurrentInst()
  if e and e.id == R.live.route.inst then R:Step(1) end
end)
P:On("PLAYER_ENTERING_WORLD", function()
  P:After(3, function()
    if not (P:Active("rutas") and mdb().live) then return end
    local e = R:CurrentInst()
    if not e then if R.live then R.live = nil; if panel then panel:Close() end end return end
    local r = R:Active(e.id)
    if r and #r.pulls > 0 and not (R.live and R.live.route == r) then
      R:StartLive(r, 1)
      P:Print(("ruta «%s» lista para %s (%d pulls)."):format(r.name, e.name, #r.pulls))
    end
  end)
end)
P:Slash({ "rutas", "ruta", "mdt" }, "abre el planificador de rutas de mazmorra", function() R:Toggle() end)
P:Slash({ "siguiente" }, "pasa al siguiente pull de la ruta", function() R:Step(1) end)

-------------------------------------------------------------------------------
-- Página del panel
-------------------------------------------------------------------------------
function R.build(page)
  local hero = UI.Card(page, "Planificador de rutas", "Interface\\Icons\\INV_Misc_Map_01")
  hero:SetPoint("TOPLEFT"); hero:SetPoint("TOPRIGHT"); hero:SetHeight(170)
  local txt = UI.Text(hero, 11, C.dim); txt:SetPoint("TOPLEFT", 16, -42); txt:SetPoint("RIGHT", -16, 0); txt:SetJustifyH("LEFT")
  txt:SetText("Pon los pulls sobre el mapa de la mazmorra o banda, con notas, cantidad y control. Mapas de Rasganorte del propio juego (con sus plantas) y de Clásico y Burning Crusade con el complemento «PathwatchRaidTools_Mapas». Dentro, ves tu flecha y a tu grupo; en vivo, la ventanita «Siguiente pull» avanza sola al salir de combate.\n/prt rutas abre el mapa · /prt siguiente pasa al siguiente pull.")
  local b = UI.ButtonRow(hero, {
    { "Abrir el mapa", "primary", function() R:Open() end },
    { "Siguiente pull", "ghost", function() if R.live then Panel():Toggle() else local e = R:CurrentInst(); local r = e and R:Active(e.id); if r then R:StartLive(r, 1) else P:Print("entra en una instancia con ruta, o empieza el modo en vivo desde el mapa (clic derecho en un pull).") end end end },
    { "Importar ruta", "ghost", function() UI.CopyBox("Pega aquí una ruta (!PRT2!ruta!...)", "", function(t) R:Import(t); R.show(page) end, "Importar") end },
  }, 26)
  b[1]:SetPoint("BOTTOMLEFT", 16, 14)
  local sl = UI.Label(hero, "Tamaño del mapa"); sl:SetPoint("BOTTOMRIGHT", -200, 44)
  local s = UI.Slider(hero, 180, 0.6, 1.3, 0.05, mdb().scale, function(v) mdb().scale = v; if win then win:SetScale(v) end end)
  s:SetPoint("BOTTOMRIGHT", -16, 22)

  local opt = UI.Card(page, "En vivo", "Interface\\Icons\\Ability_Hunter_Pathfinding")
  opt:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -12); opt:SetPoint("TOPRIGHT", hero, "BOTTOMRIGHT", 0, -12); opt:SetHeight(120)
  page.ctl = {}
  local T = {
    { "live", "Modo en vivo al entrar en una instancia con ruta" }, { "autoNext", "Pasar al siguiente pull al salir de combate" },
    { "floating", "Ventanita «Siguiente pull»" }, { "dots", "Tu flecha y tu grupo en el mapa" }, { "path", "Línea de ruta entre pulls" },
  }
  for i, o in ipairs(T) do
    local t = UI.Toggle(opt, o[2], nil, function() return mdb()[o[1]] end, function(v) mdb()[o[1]] = v; if win and win:IsShown() then R:Refresh() end end)
    t:SetPoint("TOPLEFT", 16 + ((i - 1) % 2) * 380, -40 - math.floor((i - 1) / 2) * 26); t:SetWidth(360)
    page.ctl[#page.ctl + 1] = t
  end
  local cl = UI.Label(opt, "Avisar el siguiente pull"); cl:SetPoint("TOPLEFT", 396, -92)
  local ch = UI.Choice(opt, 150, UI.CHANNELS, function() return mdb().announce end, function(v) mdb().announce = v end)
  ch:SetPoint("LEFT", cl, "RIGHT", 10, 0)
  page.ctl[#page.ctl + 1] = ch

  local lc = UI.Card(page, "Tus rutas", "Interface\\Icons\\INV_Misc_Book_09")
  lc:SetPoint("TOPLEFT", opt, "BOTTOMLEFT", 0, -12); lc:SetPoint("BOTTOMRIGHT")
  page.list = UI.List(lc, 34, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 10, -4); r.t:SetPoint("RIGHT", -240, 0); r.t:SetJustifyH("LEFT")
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 10, 4); r.s:SetPoint("RIGHT", -240, 0); r.s:SetJustifyH("LEFT")
    local bb = UI.ButtonRow(r, {
      { "Abrir", "primary", function() local x = r.data; R:Open(BYID[x.inst]); S.route = x; R:Refresh() end },
      { "Al grupo", "ghost", function() R:Share(r.data) end },
      { "Exportar", "ghost", function() UI.CopyBox("Ruta " .. r.data.name, R:Export(r.data)) end },
      { "x", "flat", function() local x = r.data; UI.Confirm("¿Borrar la ruta " .. x.name .. "?", function() R:Delete(x); R.show(page) end) end },
    }, 22, 4)
    bb[4]:ClearAllPoints(); bb[4]:SetPoint("RIGHT", -8, 0)
    bb[3]:ClearAllPoints(); bb[3]:SetPoint("RIGHT", bb[4], "LEFT", -4, 0)
    bb[2]:ClearAllPoints(); bb[2]:SetPoint("RIGHT", bb[3], "LEFT", -4, 0)
    bb[1]:ClearAllPoints(); bb[1]:SetPoint("RIGHT", bb[2], "LEFT", -4, 0)
  end, function(r, x)
    local e = BYID[x.inst]
    r.t:SetText(x.name .. (mdb().active[x.inst] == x.id and " |cff40dcc8(activa)|r" or ""))
    r.s:SetText((e and e.name or "?") .. " · " .. #x.pulls .. " pulls" .. (x.author and (" · de " .. x.author) or ""))
  end)
  page.list:SetPoint("TOPLEFT", 12, -40); page.list:SetPoint("BOTTOMRIGHT", -16, 12)
  page.list:SetEmpty("Todavía no hay rutas: «Abrir el mapa», elige la instancia y pulsa «Nueva».")
end
function R.show(page)
  for _, c in ipairs(page.ctl) do c:Refresh() end
  local list = {}
  for _, r in ipairs(mdb().routes) do list[#list + 1] = r end
  table.sort(list, function(a, b) local ea, eb = BYID[a.inst], BYID[b.inst]; if ea ~= eb then return (ea and ea.order or 0) > (eb and eb.order or 0) end return (a.name or "") < (b.name or "") end)
  page.list:SetData(list)
end
function R.disable() if win then win:Hide() end; if panel then panel:Close() end; R.live = nil end
function R.status() return #mdb().routes .. " rutas" .. (R.live and (" · en vivo: pull " .. R.live.idx) or "") end
