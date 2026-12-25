--[[ Pathwatch Raid Tools - Core/Duenos.lua
     Addon aparte y completo: funciona solo, pero si está cargado el dueño de una función en la comunidad
     (ver F:\WoW-Addons\REPARTO.md) le cede esa función. Desde Ajustes > Módulos se puede forzar. ]]
local _, ns = ...
local P = ns.P

-- addon -> título que se enseña
P.OWNERS = {
  EternalReapers = "Eternal Reapers",          -- registro de bandas y maestro despojador
  WargamesReglas = "Wargames Reglas",          -- reglas de banda
  WargamesPallyPower = "Wargames Pally Power", -- bendiciones y auras
  -- (3.0.2) los addons que se dedican a una sola cosa mandan; aquí queda «Usar aquí igualmente»
  RaidRollRemix = "Raid Roll Remix",           -- maestro despojador
  PathwatchQuester = "Pathwatch Quester",      -- rastreador de misiones
  ArsenalBiS = "Arsenal BiS",                  -- lista BiS
}

function P:CheckOwners()
  self.loadedOwners = {}
  for addon, title in pairs(self.OWNERS) do
    if IsAddOnLoaded(addon) then self.loadedOwners[addon] = title end
  end
end
