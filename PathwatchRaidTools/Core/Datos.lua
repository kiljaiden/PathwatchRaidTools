--[[ Pathwatch Raid Tools - Core/Datos.lua
     Datos propios: enfriamientos de banda, hechizos que se anuncian, encuentros por id de PNJ,
     tiempos de rol (gritos en español y en inglés) y otros. Todo por id para que funcione en cualquier idioma. ]]
local _, ns = ...
local P = ns.P
local D = {}
P.Data = D

-------------------------------------------------------------------------------
-- Enfriamientos de banda: id = { clase, segundos, talento?, grupo }
--   grupo: "rez" (resurrección en combate), "mana", "def" (defensivos de banda), "ext" (externos),
--          "util" (utilidad), "burst" (heroísmo)
-------------------------------------------------------------------------------
D.CD = {
  [48477] = { "DRUID", 600, false, "rez" },        -- Renacer
  [29166] = { "DRUID", 180, false, "mana" },       -- Estimular
  [48447] = { "DRUID", 480, false, "def" },        -- Tranquilidad
  [61999] = { "DEATHKNIGHT", 600, false, "rez" },  -- Reanimar aliado
  [42650] = { "DEATHKNIGHT", 600, false, "def" },  -- Ejército de muertos
  [51052] = { "DEATHKNIGHT", 120, true, "def" },   -- Zona antimagia
  [49016] = { "DEATHKNIGHT", 180, true, "ext" },   -- Histeria
  [47883] = { "WARLOCK", 900, false, "rez" },      -- Piedra de alma
  [58887] = { "WARLOCK", 300, false, "util" },     -- Ritual de almas
  [34477] = { "HUNTER", 30, false, "util" },       -- Redirección
  [57934] = { "ROGUE", 30, false, "util" },        -- Secretos del oficio
  [64205] = { "PALADIN", 120, true, "def" },       -- Sacrificio divino
  [31821] = { "PALADIN", 120, true, "def" },       -- Maestría en auras
  [6940]  = { "PALADIN", 120, false, "ext" },      -- Mano de sacrificio
  [10278] = { "PALADIN", 300, false, "ext" },      -- Mano de protección
  [1044]  = { "PALADIN", 25, false, "ext" },       -- Mano de libertad
  [48788] = { "PALADIN", 1200, false, "ext" },     -- Imposición de manos
  [64843] = { "PRIEST", 480, false, "def" },       -- Himno divino
  [64901] = { "PRIEST", 360, false, "mana" },      -- Himno de esperanza
  [47788] = { "PRIEST", 180, true, "ext" },        -- Espíritu guardián
  [33206] = { "PRIEST", 180, true, "ext" },        -- Supresión de dolor
  [10060] = { "PRIEST", 120, true, "ext" },        -- Infusión de poder
  [16190] = { "SHAMAN", 300, true, "mana" },       -- Tótem Marea de maná
  [32182] = { "SHAMAN", 300, false, "burst" },     -- Heroísmo
  [2825]  = { "SHAMAN", 300, false, "burst" },     -- Ansia de sangre
  [20608] = { "SHAMAN", 1800, false, "rez" },      -- Reencarnación
  [871]   = { "WARRIOR", 300, false, "def" },      -- Muro de escudo
  [12975] = { "WARRIOR", 180, true, "def" },       -- Último recurso
  [5246]  = { "WARRIOR", 120, false, "util" },     -- Grito intimidatorio
}
-- Otros rangos / ids que también cuentan como el mismo hechizo
D.CD_ALIAS = { [57933] = 57934, [34477] = 34477, [35079] = 34477, [20484] = 48477, [48470] = 48477, [47882] = 47883,
               [20707] = 47883, [633] = 48788, [10310] = 48788, [27154] = 48788, [5599] = 10278, [1022] = 10278 }
D.CD_GROUPS = {
  { "rez", "Resurrección en combate" }, { "burst", "Heroísmo" }, { "def", "Defensivos de banda" },
  { "ext", "Externos" }, { "mana", "Maná" }, { "util", "Utilidad" },
}

-------------------------------------------------------------------------------
-- Hechizos propios que se anuncian solos
--   id = { plantilla, canal por defecto, ¿susurrar al objetivo? }
--   {hechizo} enlace, {objetivo} nombre, {mana} % de maná del objetivo
-------------------------------------------------------------------------------
D.ANNOUNCE = {
  [49016] = { "{hechizo} en {objetivo}", "GROUP", true },
  [1044]  = { "{hechizo} en {objetivo}", "GROUP", true },
  [10278] = { "{hechizo} en {objetivo}", "GROUP", true },
  [6940]  = { "{hechizo} en {objetivo}", "GROUP", true },
  [29166] = { "{hechizo} en {objetivo} ({mana}% de maná)", "GROUP", true },
  [48477] = { "{hechizo} en {objetivo}", "GROUP", true },
  [61999] = { "{hechizo} en {objetivo}", "GROUP", true },
  [34477] = { "{hechizo} en {objetivo}", "GROUP", true },
  [57934] = { "{hechizo} en {objetivo}", "GROUP", true },
  [47883] = { "{hechizo} en {objetivo}", "GROUP", true },
  [47788] = { "{hechizo} en {objetivo}", "GROUP", true },
  [33206] = { "{hechizo} en {objetivo}", "GROUP", true },
  [10060] = { "{hechizo} en {objetivo}", "GROUP", true },
  [48788] = { "{hechizo} en {objetivo}", "GROUP", true },
  [64843] = { "Lanzando {hechizo}", "GROUP" },
  [64901] = { "Lanzando {hechizo}", "GROUP" },
  [16190] = { "{hechizo} puesto", "GROUP" },
  [64205] = { "{hechizo} activo", "GROUP" },
  [31821] = { "{hechizo} activa", "GROUP" },
  [51052] = { "{hechizo} puesta", "GROUP" },
  [42650] = { "{hechizo}", "GROUP" },
  [32182] = { "¡{hechizo}!", "GROUP" },
  [2825]  = { "¡{hechizo}!", "GROUP" },
  [871]   = { "{hechizo} activo", "GROUP" },
  [698]   = { "Invocando con {hechizo}: ayudad a hacer clic", "SAY" },
  [58887] = { "Creando {hechizo}: coged piedras", "SAY" },
  [58659] = { "Creando {hechizo}: coged comida de maná", "SAY" },
}
-- Resurrecciones fuera de combate (se anuncian al empezar a lanzarlas)
D.REZ = { [48171] = true, [48950] = true, [49277] = true, [50763] = true, [2006] = true, [7328] = true, [2008] = true, [50769] = true }

-------------------------------------------------------------------------------
-- Encuentros: npcs que lo forman, cuántos deben morir y nombre en español si es un grupo
-------------------------------------------------------------------------------
D.ENCOUNTERS = {
  -- Naxxramas
  { 15956 }, { 15953 }, { 15952 }, { 15954 }, { 15936 }, { 16011 }, { 16061 }, { 16060 },
  { 16063, 16064, 16065, 30549, need = 4, name = "Los Cuatro Jinetes" },
  { 16028 }, { 15931 }, { 15932 }, { 15928 }, { 15989 }, { 15990 },
  -- Sagrario Obsidiana, Ojo de la Eternidad, Onyxia, Archavon
  { 28860 }, { 28859 }, { 10184 }, { 31125 }, { 33993 }, { 35013 }, { 38433 },
  -- Ulduar
  { 33113 }, { 33118 }, { 33186 }, { 33293 },
  { 32867, 32927, 32857, need = 3, name = "Asamblea de Hierro" },
  { 32930 }, { 33515 }, { 33271 }, { 33288 },
  -- Prueba del Cruzado
  { 34797, name = "Bestias de Rasganorte" }, { 34780 },
  { 34497, 34496, need = 1, name = "Gemelas Val'kyr" }, { 34564 },
  -- Ciudadela de la Corona de Hielo
  { 36612 }, { 36855 }, { 37813 }, { 36626 }, { 36627 }, { 36678 },
  { 37970, 37972, 37973, need = 3, name = "Consejo de Príncipes de Sangre" },
  { 37955 }, { 36853 }, { 36597 },
  -- Sagrario Rubí
  { 39751 }, { 39747 }, { 39746 }, { 39863, 40142, need = 1, name = "Halion" },
}
D.NPC = {}
for i, e in ipairs(D.ENCOUNTERS) do
  e.id = i
  e.need = e.need or 1
  for _, npc in ipairs(e) do D.NPC[npc] = e end
end

-------------------------------------------------------------------------------
-- Tiempos de rol: el grito (en/es/mx) arranca una cuenta atrás hasta que empieza el combate.
-- El usuario puede añadir los suyos en Avisos > Tiempos de rol.
-------------------------------------------------------------------------------
D.RP = {
  { name = "Nave de guerra (Alianza)", t = 47.5, yells = { "¡Arrancad los motores!", "Fire up the engines" } },
  { name = "Nave de guerra (Horda)", t = 45, yells = { "¡Alzaos, hijos e hijas de la Horda!", "Rise up, sons and daughters of the Horde" } },
  { name = "Libramorte (Alianza)", t = 47.1, yells = { "Por cada soldado de la Horda que matasteis", "For every Horde soldier that you killed" } },
  { name = "Libramorte (Horda)", t = 98.7, yells = { "¡Kor'kron, vámonos!", "Kor'kron, move out!" } },
  { name = "Consejo de Príncipes", t = 29, yells = { "¿Pensasteis que nos derrotaríais", "You thought us defeated so easily" } },
  { name = "El Rey Exánime", t = 55, yells = { "elogiada justicia de la Luz", "the Light's vaunted justice has finally arrived" } },
  { name = "Lord Jaraxxus", t = 76, yells = { "Wilfred Chispobang invocará", "Wilfred Fizzlebang will summon" } },
  { name = "Bestias de Rasganorte", t = 22, yells = { "¡Gormok el Empalador!", "Gormok the Impaler!" } },
  { name = "Gemelas Val'kyr", t = 35, yells = { "si trabajáis juntos", "trabajando juntos superarán", "Only by working together" } },
}

-------------------------------------------------------------------------------
-- Otros
-------------------------------------------------------------------------------
D.SUNDER = { [47467] = true, [7386] = true, [7405] = true, [8380] = true, [11596] = true, [11597] = true, [25225] = true }
D.DEVASTATE = { [47498] = true, [47497] = true, [30022] = true, [30016] = true, [20243] = true }
D.AURA_MASTERY = 31821
-- Auras de paladín (máximo rango)
D.PALADIN_AURAS = { 48942, 48943, 48945, 48947, 54043, 19746, 32223 } -- devoción, sombras, escarcha, fuego, reprensión, concentración, cruzado
D.FROST_BEACON = 70126
D.DRINK = { 57073, 43183, 43182, 27089, 46755, 61830 }

-- Clases sanadoras posibles (para el monitor de maná cuando no hay rol)
D.HEAL_CLASS = { PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true }

function D.SpellLink(id)
  local name = GetSpellInfo(id)
  if not name then return "?" end
  return GetSpellLink and GetSpellLink(id) or name
end
