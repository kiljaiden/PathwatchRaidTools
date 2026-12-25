--[[ Pathwatch Raid Tools - Wargames/Core.lua
     (3.0.0) Wargames Raid Tools se ha fundido con Pathwatch Raid Tools. Este núcleo pequeño mantiene vivas las
     herramientas propias de WRT que no se repetían (nota de banda, mazmorras y bandas, composición, reglas,
     bendiciones, versiones, marcas y pizarra): sus ajustes (WargamesRaidToolsDB), sus mensajes
     (prefijo WRT, para entenderse con quien aún lleve el addon viejo) y el nombre global «WargamesRaidTools», que
     usan otros addons de la comunidad. Las páginas se pintan dentro del Panel de Pathwatch (Wargames/Puente.lua).
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local ADDON, ns = ...
local P = ns.P
local WRT = {}
ns.WRT = WRT
_G.WargamesRaidTools = WRT

WRT.name = ADDON
WRT.version = P.version
WRT.MEDIA = P.MEDIA .. "Wargames\\"
WRT.PREFIX = "WRT"
WRT.Safe = P.Safe
ns.BandaItems, ns.CombateItems = {}, {}
WRT.off = {}   -- herramienta -> true si está apagada en el Panel o cedida a su addon dueño (Puente.lua)

-- WRT:AddTab sigue existiendo para la Nota (su lista de notas va a la izquierda de la página, Puente.lua)
WRT.tabs = {}
function WRT:AddTab(tab) self.tabs[tab.key] = tab; return tab end
function WRT:GetTab(key) return self.tabs[key] end

function WRT:Print(...) P:Print(...) end
function WRT:On(event, fn) P:On(event, fn) end
function WRT:After(sec, fn) return P:After(sec, fn) end

-------------------------------------------------------------------------------
-- Ajustes guardados (los de siempre: no se pierde nada al fundir)
-------------------------------------------------------------------------------
local DEFAULTS = {
  notes = { { name = "General", text = "" } },
  noteSel = 1,
  noteAutoShow = true,
  noteFrame = { shown = false, locked = false, w = 300, h = 220 },
  lastNote = nil,
  favs = {},
  mapCache = {},
  panels = {},
  last = {},
}
local function merge(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then dst[k] = {}; merge(dst[k], v) else dst[k] = v end
    elseif type(v) == "table" and type(dst[k]) == "table" and k ~= "notes" then
      merge(dst[k], v)
    end
  end
end
WRT.DEFAULTS = DEFAULTS
WRT.onLoad = {}
function WRT:OnLoad(fn) table.insert(self.onLoad, fn) end

P:OnLoad(function()
  WargamesRaidToolsDB = WargamesRaidToolsDB or {}
  local d = WargamesRaidToolsDB
  merge(d, DEFAULTS)
  if #d.notes == 0 then d.notes[1] = { name = "General", text = "" } end
  -- restos de herramientas que ya no existen aquí (medidor, CD, pase de lista...): fuera
  d.meter, d.cd, d.lista, d.revision, d.inspeccion, d.recordatorios, d.grupos, d.clasicoRetirado = nil, nil, nil, nil, nil, nil, nil, nil
  WRT.db = d
  for _, fn in ipairs(WRT.onLoad) do P.Safe(fn) end
end)

-------------------------------------------------------------------------------
-- Grupo
-------------------------------------------------------------------------------
function WRT:GroupUnits() return P:Units() end
function WRT:Channel() return P:Channel() end
function WRT:IsPromoted(name)
  if not name or name == UnitName("player") then return P:IsPromoted() end
  local n = GetNumRaidMembers()
  if n > 0 then
    for i = 1, n do
      local rn, rank = GetRaidRosterInfo(i)
      if rn == name then return rank and rank > 0 end
    end
    return false
  end
  return UnitIsPartyLeader(name) and true or false
end
function WRT:ClassColor(unitOrName)
  local _, class = UnitClass(unitOrName)
  return P:ClassHex(class)
end

-------------------------------------------------------------------------------
-- Mensajes entre addons (mismo formato que WRT 2.x/3.x)
-------------------------------------------------------------------------------
WRT.comm = {}
local queue, sending = {}, false
local function pump()
  local m = table.remove(queue, 1)
  if not m then sending = false return end
  SendAddonMessage(WRT.PREFIX, m[1], m[2], m[3])
  P:After(0.08, pump)
end
local msgId = 0
function WRT:Send(kind, payload, chan, target)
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
  if prefix ~= WRT.PREFIX then return end
  local kind, id, i, total, data = msg:match("^([^\t]+)\t(%d+)\t(%d+)\t(%d+)\t(.*)$")
  if not kind then return end
  i, total = tonumber(i), tonumber(total)
  local key = sender .. ":" .. id
  local p = partial[key] or { n = 0 }
  partial[key] = p
  if not p[i] then p[i] = data; p.n = p.n + 1 end
  if p.n < total then return end
  partial[key] = nil
  local fn = WRT.comm[kind]
  if fn then P.Safe(fn, table.concat(p, "", 1, total), sender, chan) end
end)

-------------------------------------------------------------------------------
-- Abrir: las pestañas viejas llevan ahora a su herramienta del Panel
-------------------------------------------------------------------------------
local ITEM_TO_MODULE = {
  composicion = "composicion", reglas = "reglas", bendiciones = "bendiciones", versiones = "versiones",
  utils = "monitores", kicks = "turnos", marcas = "marcas", pizarra = "pizarra",
  lista = "estado", revision = "estado", inspeccion = "estado", invitar = "invitar", asistencia = "registro",
  cd = "cd", medidor = "agro", amenaza = "agro", recordatorios = "planes",
}
local TAB_TO_MODULE = {
  nota = "nota", instancias = "instancias", banda = "composicion", combate = "monitores", revision = "estado",
  registro = "intentos", ajustes = "ajustes", inicio = "inicio",
}
function WRT:ModuleFor(tabKey, itemKey)
  return (itemKey and ITEM_TO_MODULE[itemKey]) or TAB_TO_MODULE[tabKey or ""] or "inicio"
end
function WRT:Open(tabKey, itemKey, ...)
  local key = self:ModuleFor(tabKey, itemKey)
  if (key == "nota" or key == "instancias") and P.Hub then P.Hub:Open(key, itemKey, ...)
  elseif P.Hub then P.Hub:Open(key) end
end
function WRT:OpenModule() if P.Hub then P.Hub:Open("inicio") end end

--- Otros addons preguntan si Raid Tools es dueño de una función (amenaza sí; el medidor de daño ya no).
WRT.OWNS = { cd = true, utilitarios = true, lista = true, amenaza = true, composicion = true, notas = true }
function WargamesRaidTools_Dueno(func) return WRT.OWNS[func] == true end

-- /wrt sigue funcionando: abre la herramienta equivalente del Panel
SLASH_WARGAMESRT1 = "/wrt"
SLASH_WARGAMESRT2 = "/wargamesrt"
SlashCmdList.WARGAMESRT = function(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "pantalla" or msg == "mostrar" then if WRT.NoteFrame then WRT.NoteFrame:Toggle() end return end
  local alias = { nota = "nota", notas = "nota", bandas = "instancias", mazmorras = "instancias", instancias = "instancias",
    composicion = "composicion", reglas = "reglas", bendiciones = "bendiciones", versiones = "versiones", utilitarios = "monitores", interrupciones = "turnos",
    marcas = "marcas", pizarra = "pizarra", amenaza = "agro", agro = "agro", cd = "cd", lista = "estado", revision = "estado" }
  if P.Hub then P.Hub:Open(alias[msg] or (msg ~= "" and msg) or nil) end
end

-- Si la carpeta vieja de Wargames Raid Tools sigue instalada, se desactiva: las dos pisarían los mismos ajustes.
P:On("PLAYER_LOGIN", function()
  for _, a in ipairs({ "WargamesRaidTools", "WargamesRaidTools_Clasico" }) do
    local ok, name, _, _, enabled = pcall(GetAddOnInfo, a)
    if ok and name and enabled then
      DisableAddOn(a)
      P:Print("Wargames Raid Tools va ya dentro de Pathwatch Raid Tools: «" .. a .. "» queda desactivado. Recarga (/reload) y borra su carpeta.")
    end
  end
end)

-- (3.0.0) Una vez: los ajustes de los Vigías de WRT pasan a Monitores y se avisa de dónde ha ido cada ventanita.
-- Ninguna ventanita se enciende sola: se activan desde su herramienta del Panel.
P:OnLogin(function()
  local d = WRT.db
  if not d or d.fusion3 then return end
  d.fusion3 = true
  local u, m = d.utils, P.db.monitores
  if u and m then
    local CH = { none = "NONE", self = "SELF", group = "GROUP" }
    m.tauntAnnounce = CH[u.tauntAnnounce or ""] or m.tauntAnnounce
    if u.tauntAnnounceAll ~= nil then m.tauntAnnounceAll = u.tauntAnnounceAll end
    if u.focusMissing ~= nil then m.focusMissing = u.focusMissing end
    if u.parryAlert ~= nil then m.parryAlert = u.parryAlert end
  end
  P:After(6, function()
    P:Print("Wargames Raid Tools va ahora dentro de Pathwatch Raid Tools. Sus ventanitas se han fundido con las de Pathwatch:")
    DEFAULT_CHAT_FRAME:AddMessage("  |cff40dcc8Utilitarios|r -> Combate > Monitores (provocaciones, externos, Foco mágico, paradas)")
    DEFAULT_CHAT_FRAME:AddMessage("  |cff40dcc8Interrupciones|r -> Combate > Turnos de hechizos (turno «Interrupciones»)")
    DEFAULT_CHAT_FRAME:AddMessage("  |cff40dcc8Barra de marcas|r -> Banda > Menú de banda (opción «Iconos de marca»)")
    DEFAULT_CHAT_FRAME:AddMessage("  |cff40dcc8CD de banda|r -> Combate > Enfriamientos   |cff40dcc8Pase de lista y revisión|r -> Banda > Estado de la banda")
    DEFAULT_CHAT_FRAME:AddMessage("  |cff40dcc8Medidor de daño|r -> Wargames Medidor   |cff40dcc8Amenaza|r -> Medidor de amenaza (/agro)")
  end)
end)
