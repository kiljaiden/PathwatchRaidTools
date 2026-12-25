--[[ Pathwatch Raid Tools - Core/Datos2.lua
     Datos de la 2.0 (ideas de PhenomRaidTools, Nova Raid Companion y Syling Tracker, todo propio y por id):
     bandas y jefes para los planes, bufos y consumibles del estado de la banda, hechizos de los eventos en pantalla,
     más enfriamientos, papeles por árbol de talentos, fuentes y sonidos. ]]
local _, ns = ...
local P = ns.P
local D = P.Data

-------------------------------------------------------------------------------
-- Bandas y jefes (para crear planes: «nuevo plan» los ofrece por instancia)
-------------------------------------------------------------------------------
D.RAIDS = {
  { "Ciudadela de la Corona de Hielo", {
    { 36612, "Lord Tuétano" }, { 36855, "Lady Susurramuerte" }, { 37540, "Batalla de naves", { 37215, 36939, 36948 } },
    { 37813, "Libramorte Colmillosauro" }, { 36626, "Panzachancro" }, { 36627, "Carapútrea" }, { 36678, "Profesor Putricidio" },
    { 37970, "Consejo de Príncipes de Sangre", { 37972, 37973 } }, { 37955, "Reina de Sangre Lana'thel" },
    { 36789, "Valithria Caminasueños" }, { 36853, "Sindragosa" }, { 36597, "El Rey Exánime" } } },
  { "El Sagrario Rubí", { { 39751, "Baltharus el Batallante" }, { 39747, "Saviana Furia Ardiente" }, { 39746, "General Zarithrian" },
    { 39863, "Halion", { 40142 } } } },
  { "Prueba del Cruzado", { { 34797, "Bestias de Rasganorte", { 34796, 35144, 34799 } }, { 34780, "Lord Jaraxxus" },
    { 34461, "Campeones de facción", { 34460, 34469, 34467, 34468, 34465, 34471, 34466, 34473, 34472, 34463, 34470, 34474, 34475, 34458, 34451, 34459, 34448, 34449, 34445, 34456, 34447, 34441, 34454, 34455, 34444, 34450, 34453 } },
    { 34497, "Gemelas Val'kyr", { 34496 } }, { 34564, "Anub'arak" } } },
  { "Ulduar", { { 33113, "Leviatán de llamas" }, { 33118, "Ignis, Maestro de la Caldera" }, { 33186, "Tajoescama" },
    { 33293, "Desarmador XA-002" }, { 32867, "Asamblea de Hierro", { 32927, 32857 } }, { 32930, "Kologarn" }, { 33515, "Auriaya" },
    { 32845, "Hodir" }, { 32865, "Thorim" }, { 32906, "Freya" }, { 33350, "Mimiron", { 33432, 33651, 33670 } },
    { 33271, "General Vezax" }, { 33288, "Yogg-Saron", { 33134, 33890 } }, { 32871, "Algalon el Observador" } } },
  { "Naxxramas", { { 15956, "Anub'Rekhan" }, { 15953, "Gran Viuda Faerlina" }, { 15952, "Maexxna" }, { 15954, "Noth el Pesteador" },
    { 15936, "Heigan el Impuro" }, { 16011, "Loatheb" }, { 16061, "Instructor Razuvious" }, { 16060, "Gothik el Cosechador" },
    { 16063, "Los Cuatro Jinetes", { 16064, 16065, 30549 } }, { 16028, "Remendejo" }, { 15931, "Grobbulus" }, { 15932, "Gluth" },
    { 15928, "Thaddius", { 15929, 15930 } }, { 15989, "Sapphiron" }, { 15990, "Kel'Thuzad" } } },
  { "Otras bandas", { { 28860, "Sartharion" }, { 28859, "Malygos" }, { 10184, "Onyxia" }, { 31125, "Archavon el Vigía de Piedra" },
    { 33993, "Emalon el Vigía de Tormenta" }, { 35013, "Koralon el Vigía de Llamas" }, { 38433, "Toravon el Vigía de Hielo" } } },
}
D.RAID_NPC = {}   -- npc -> { raid, nombre, npc principal }
for _, r in ipairs(D.RAIDS) do
  for _, b in ipairs(r[2]) do
    D.RAID_NPC[b[1]] = { r[1], b[2], b[1] }
    for _, extra in ipairs(b[3] or {}) do D.RAID_NPC[extra] = { r[1], b[2], b[1] } end
  end
end

-------------------------------------------------------------------------------
-- Estado de la banda: bufos (cualquiera de los ids cuenta; el nombre se saca del juego)
-------------------------------------------------------------------------------
D.RAID_BUFFS = {
  { "fort", "Aguante", { 48161, 48162, 69377 }, "PRIEST" },
  { "int", "Intelecto", { 42995, 43002, 61316, 61024 }, "MAGE" },
  { "spirit", "Espíritu", { 48073, 48074 }, "PRIEST" },
  { "shadow", "Prot. Sombras", { 48169, 48170 }, "PRIEST" },
  { "motw", "Marca", { 48469, 48470, 72588 }, "DRUID" },
  { "kings", "Reyes", { 20217, 25898, 69378 }, "PALADIN" },
  { "might", "Poderío", { 48932, 48934 }, "PALADIN" },
  { "wisdom", "Sabiduría", { 48936, 48938 }, "PALADIN" },
  { "sanc", "Salvaguardia", { 20911, 25899 }, "PALADIN" },
}
D.FLASKS = { 53755, 53758, 53760, 54212, 53752, 62380, 67016, 67017, 67018, 17626, 17627, 17628, 17629, 28518, 28519, 28520, 28521, 28540, 33053, 42735, 46837, 46839 }
D.ELIXIR_BATTLE = { 53748, 53749, 53746, 28497, 60340, 60341, 60344, 60345, 60346, 33721, 28490, 28503, 28491, 28493, 33726, 38954, 11406, 17538, 17539 }
D.ELIXIR_GUARD = { 60347, 53751, 53763, 53747, 60343, 53764, 28502, 28509, 28514, 39625, 39626, 39627, 39628 }
D.FOOD = { 57399, 57294, 46899, 35272, 57079, 57111, 57139, 57325, 57327, 57329, 57332, 57334, 57356, 57358, 57360, 57363, 57365, 57367, 57371, 57373, 59230, 65247, 66623 }
D.FOOD_ICON = "Interface\\Icons\\Spell_Misc_Food"
D.SCROLLS = { 58449, 58451, 48100, 48104, 48102, 58452, 58453, 43194, 43195, 43196, 43197, 43198, 43199 }
-- ranuras que deberían llevar encantamiento (cabeza, hombros, pecho, piernas, pies, muñecas, manos, espalda, armas)
D.ENCHANT_SLOTS = { 1, 3, 5, 7, 8, 9, 10, 15, 16 }
D.SLOT_NAMES = { [1] = "Cabeza", [2] = "Cuello", [3] = "Hombros", [5] = "Pecho", [6] = "Cintura", [7] = "Piernas", [8] = "Pies", [9] = "Muñecas",
  [10] = "Manos", [11] = "Anillo 1", [12] = "Anillo 2", [13] = "Abalorio 1", [14] = "Abalorio 2", [15] = "Espalda", [16] = "Mano derecha",
  [17] = "Mano izquierda", [18] = "A distancia" }
D.RESIST = { { 2, "Fuego" }, { 3, "Naturaleza" }, { 4, "Escarcha" }, { 5, "Sombras" }, { 6, "Arcano" } }

-------------------------------------------------------------------------------
-- Eventos en pantalla (registro de combate): id -> categoría
-------------------------------------------------------------------------------
D.EVENT_SPELLS = {
  -- festines, calderos y reparaciones
  [57426] = "feast", [57301] = "feast", [58465] = "feast", [58474] = "feast", [66476] = "feast", [41500] = "feast", [41501] = "feast",
  [67826] = "repair", [44389] = "repair", [22700] = "repair", [54711] = "repair", [54710] = "repair",
  -- pociones de maná / vida / daño / protección
  [43186] = "manapot", [67490] = "manapot", [28499] = "manapot", [41618] = "manapot", [53750] = "manapot",
  [43185] = "healthpot", [67489] = "healthpot", [28495] = "healthpot", [47875] = "healthpot", [47876] = "healthpot", [47877] = "healthpot",
  [47872] = "healthpot", [47873] = "healthpot", [47874] = "healthpot", [27235] = "healthpot", [27236] = "healthpot", [27237] = "healthpot",
  [53908] = "dpspot", [53909] = "dpspot", [53762] = "dpspot", [28507] = "dpspot", [28494] = "dpspot", [28508] = "dpspot",
  [53911] = "protpot", [53913] = "protpot", [53914] = "protpot", [53915] = "protpot", [53910] = "protpot", [53761] = "protpot",
  -- portales de mago y mesa
  [53142] = "portal", [11417] = "portal", [11416] = "portal", [10059] = "portal", [11420] = "portal", [11419] = "portal", [11418] = "portal",
  [32266] = "portal", [32267] = "portal", [33691] = "portal", [35717] = "portal", [49360] = "portal", [49361] = "portal", [58659] = "portal",
  -- brujo: pozo de almas e invocación
  [58887] = "soulwell", [29893] = "soulwell", [698] = "summon",
  -- tren de juguete (molesto en banda)
  [61031] = "train",
}
D.EVENT_CATS = {
  { "cd", "Enfriamientos de banda" }, { "interrupt", "Interrupciones" }, { "dispel", "Disipaciones ofensivas" },
  { "feast", "Festines y calderos" }, { "repair", "Robots de reparación" }, { "soulstone", "Uso de piedra de alma" },
  { "manapot", "Pociones de maná" }, { "healthpot", "Pociones y piedras de salud" }, { "dpspot", "Pociones de daño y armadura" },
  { "protpot", "Pociones de protección" }, { "portal", "Portales de mago" }, { "rez", "Resurrecciones" },
  { "threat", "Redirección y Secretos" }, { "soulwell", "Pozo de almas" }, { "summon", "Ritual de invocación" },
  { "train", "Tren de juguete" }, { "online", "Conectados y desconectados" }, { "custom", "Hechizos propios" },
}
D.OFFENSIVE_DISPEL = { [8012] = true, [988] = true, [30449] = true, [19801] = true, [48011] = true, [32375] = true, [527] = true }

-- Amenaza transferida
D.MD_CAST, D.MD_AURA = 34477, 35079
D.TRICKS_CAST, D.TRICKS_AURA, D.TRICKS_BUFF = 57934, 59628, 57933
D.PI = 10060

-------------------------------------------------------------------------------
-- Más enfriamientos (ideas de Nova): solo se añaden si no estaban
-------------------------------------------------------------------------------
local MORE = {
  [642]   = { "PALADIN", 300, false, "pers" },     -- Escudo divino
  [498]   = { "PALADIN", 180, false, "tank" },     -- Protección divina
  [19752] = { "PALADIN", 600, false, "rez" },      -- Intervención divina
  [6346]  = { "PRIEST", 180, false, "util" },      -- Custodia de miedo
  [34433] = { "PRIEST", 300, false, "mana" },      -- Maligno de las Sombras
  [10890] = { "PRIEST", 27, false, "util" },       -- Alarido psíquico
  [2094]  = { "ROGUE", 180, false, "util" },       -- Ceguera
  [26889] = { "ROGUE", 180, false, "pers" },       -- Esfumarse
  [26669] = { "ROGUE", 180, false, "pers" },       -- Evasión
  [2062]  = { "SHAMAN", 600, false, "util" },      -- Tótem Elemental de tierra
  [12051] = { "MAGE", 240, false, "mana" },        -- Evocación
  [45438] = { "MAGE", 300, false, "pers" },        -- Bloque de hielo
  [66]    = { "MAGE", 180, false, "pers" },        -- Invisibilidad
  [29858] = { "WARLOCK", 180, false, "pers" },     -- Quebrantar alma
  [47860] = { "WARLOCK", 120, false, "util" },     -- Espiral de la muerte
  [1161]  = { "WARRIOR", 180, false, "tank" },     -- Grito desafiante
  [1719]  = { "WARRIOR", 300, false, "burst" },    -- Temeridad
  [22812] = { "DRUID", 60, false, "tank" },        -- Piel de corteza
  [61336] = { "DRUID", 180, true, "tank" },        -- Instintos de supervivencia
  [48792] = { "DEATHKNIGHT", 120, false, "tank" }, -- Entereza ligada al hielo
  [55233] = { "DEATHKNIGHT", 60, true, "tank" },   -- Sangre vampírica
  [19263] = { "HUNTER", 90, false, "pers" },       -- Disuasión
  [5384]  = { "HUNTER", 30, false, "pers" },       -- Fingir muerte
}
for id, v in pairs(MORE) do if not D.CD[id] then D.CD[id] = v end end
local haveGroup = {}
for _, g in ipairs(D.CD_GROUPS) do haveGroup[g[1]] = true end
if not haveGroup.tank then table.insert(D.CD_GROUPS, { "tank", "Defensivos de tanque" }) end
if not haveGroup.pers then table.insert(D.CD_GROUPS, { "pers", "Personales" }) end
D.CD_ALIAS[21169] = 20608   -- Reencarnación (el lanzamiento)
D.CD_ALIAS[1020] = 642; D.CD_ALIAS[1038] = 6940

-- Qué pantalla de los planes recibe un enfriamiento (como Phenom: sanación a la izquierda, utilidad a la derecha)
D.CD_OVERLAY = { def = "heal", ext = "heal", mana = "heal", rez = "util", burst = "util", util = "util", tank = "util", pers = "util" }

-------------------------------------------------------------------------------
-- Papel por árbol de talentos (1, 2, 3): T tanque, H sanador, D daño
-------------------------------------------------------------------------------
D.TREE_ROLE = {
  WARRIOR = { "D", "D", "T" }, PALADIN = { "H", "T", "D" }, HUNTER = { "D", "D", "D" }, ROGUE = { "D", "D", "D" },
  PRIEST = { "H", "H", "D" }, DEATHKNIGHT = { "D", "D", "D" }, SHAMAN = { "D", "D", "H" }, MAGE = { "D", "D", "D" },
  WARLOCK = { "D", "D", "D" }, DRUID = { "D", "D", "H" },
}
D.TANK_AURAS = { 48263, 9634, 5487, 25780 }   -- presencia de escarcha, forma de oso temible, forma de oso, furia recta
D.ROLE_NAMES = { T = "Tanque", H = "Sanador", D = "Daño" }

-------------------------------------------------------------------------------
-- Fuentes y sonidos del juego (sin LibSharedMedia)
-------------------------------------------------------------------------------
D.FONTS = {
  { "Fonts\\FRIZQT__.TTF", "Friz Quadrata" }, { "Fonts\\ARIALN.TTF", "Arial Narrow" },
  { "Fonts\\skurri.ttf", "Skurri" }, { "Fonts\\MORPHEUS.ttf", "Morpheus" },
}
D.SOUNDS = {
  { "", "Sin sonido" },
  { "Sound\\Interface\\RaidWarning.wav", "Aviso de banda" },
  { "Sound\\Interface\\AlarmClockWarning3.wav", "Alarma" },
  { "Sound\\Interface\\ReadyCheck.wav", "Pase de lista" },
  { "Sound\\Interface\\iTellMessage.wav", "Susurro" },
  { "Sound\\Spells\\PVPFlagTaken.wav", "Bandera" },
  { "Sound\\Doodad\\BellTollAlliance.wav", "Campana" },
  { "Sound\\Interface\\LevelUp.wav", "Subida de nivel" },
  { "Sound\\Interface\\MapPing.wav", "Señal del mapa" },
  { "Sound\\Spells\\SimonGame_Visual_GameTick.wav", "Tic" },
}
function D.PlaySound(path) if path and path ~= "" then PlaySoundFile(path) end end

-- Interrupciones (para avisar si fallan)
D.INTERRUPTS = { [1766] = true, [6552] = true, [72] = true, [2139] = true, [57994] = true, [47528] = true, [19647] = true, [34490] = true, [16979] = true, [15487] = true }
