--[[ Pathwatch Raid Tools - Modules/Ajustes.lua
     Ajustes generales (tamaño, transparencia, minimapa), encender y apagar cada herramienta,
     ceder o no a los addons dueños de la comunidad, colocar las ventanitas y créditos. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

local S = P:Module({
  key = "ajustes", name = "Ajustes", group = "ajustes", order = 90, core = true,
  icon = "Interface\\Icons\\INV_Misc_Gear_01",
  desc = "Panel, minimapa, herramientas encendidas y cesión a otros addons de la comunidad.",
})

-------------------------------------------------------------------------------
-- Botón del minimapa (propio, sin librerías)
-------------------------------------------------------------------------------
local mm
local function MinimapPos()
  local a = math.rad(P.db.minimap.angle or 200)
  local r = (Minimap:GetWidth() / 2) + 8
  mm:ClearAllPoints(); mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end
function S:Minimap()
  if not mm then
    mm = CreateFrame("Button", "PathwatchRT_Minimapa", Minimap)
    mm:SetSize(32, 32); mm:SetFrameStrata("MEDIUM"); mm:SetFrameLevel(8)
    mm:RegisterForClicks("LeftButtonUp", "RightButtonUp"); mm:RegisterForDrag("LeftButton")
    mm.bg = mm:CreateTexture(nil, "BACKGROUND"); mm.bg:SetTexture(P.MEDIA .. "BotonBackground"); mm.bg:SetSize(26, 26); mm.bg:SetPoint("CENTER"); mm.bg:SetVertexColor(0.04, 0.05, 0.07)
    mm.icon = mm:CreateTexture(nil, "ARTWORK"); mm.icon:SetTexture(P.MEDIA .. "Emblema"); mm.icon:SetSize(22, 22); mm.icon:SetPoint("CENTER")
    mm.ring = mm:CreateTexture(nil, "OVERLAY"); mm.ring:SetTexture(P.MEDIA .. "BotonBorder"); mm.ring:SetSize(30, 30); mm.ring:SetPoint("CENTER"); mm.ring:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
    mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    mm:SetScript("OnClick", function(_, btn)
      if btn == "RightButton" then
        UI.Menu():Open(nil, {
          { text = "Pathwatch Raid Tools", title = true },
          { text = "Maestro despojador", func = function() P.Hub:Open("botin") end },
          { text = "Registro de bandas", func = function() P.Hub:Open("registro") end },
          { text = "Menú de banda", func = function() P.RaidMenu:Toggle() end },
          { text = "Enfriamientos", func = function() P.Hub:Open("cd") end },
          { text = "Ajustes", func = function() P.Hub:Open("ajustes") end },
        })
      else P.Hub:Toggle() end
    end)
    mm:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", function()
      local x, y = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      local cx, cy = Minimap:GetCenter()
      P.db.minimap.angle = math.deg(math.atan2(y / s - cy, x / s - cx))
      MinimapPos()
    end) end)
    mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mm:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine("Pathwatch Raid Tools", C.accent[1], C.accent[2], C.accent[3])
      GameTooltip:AddLine("Clic: Panel de control", 1, 1, 1); GameTooltip:AddLine("Clic derecho: accesos", 1, 1, 1); GameTooltip:AddLine("Arrastrar: mover", 0.55, 0.6, 0.66)
      GameTooltip:Show()
    end)
    mm:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  MinimapPos()
  UI.Shown(mm, not P.db.minimap.hide)
end
P:OnLogin(function() S:Minimap() end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
function S.build(page)
  local g = UI.Card(page, "Panel", "Interface\\Icons\\INV_Misc_Gear_01")
  g:SetPoint("TOPLEFT"); g:SetWidth(340); g:SetHeight(520)
  local d = P.db
  local l1 = UI.Label(g, "Tamaño"); l1:SetPoint("TOPLEFT", 16, -48)
  local s1 = UI.Slider(g, 200, 0.7, 1.3, 0.05, d.hub.scale or 1, function(v) d.hub.scale = v; P.Hub.frame:SetScale(v) end, function(v) return ("%d%%"):format(v * 100 + 0.5) end)
  s1:SetPoint("TOPLEFT", 16, -66)
  local l2 = UI.Label(g, "Opacidad del fondo"); l2:SetPoint("TOPLEFT", 16, -98)
  local s2 = UI.Slider(g, 200, 0.6, 1, 0.02, d.hub.alpha or 0.97, function(v) d.hub.alpha = v; P.Hub.frame.bg:SetAlpha(v) end, function(v) return ("%d%%"):format(v * 100 + 0.5) end)
  s2:SetPoint("TOPLEFT", 16, -116)
  -- (3.0.0) letra de todo el Panel: páginas, ventanitas, diálogos y nota
  local l3 = UI.Label(g, "Fuente"); l3:SetPoint("TOPLEFT", 16, -150)
  local f3 = UI.Choice(g, 200, function() return UI.FontList(false) end,
    function() local f = d.letra.font; return (f == nil or f == "") and UI.FONT or f end,
    function(v) d.letra.font = (v == UI.FONT) and "" or v; UI.RefreshFonts() end)
  f3:SetPoint("TOPLEFT", 16, -166)
  local l4 = UI.Label(g, "Tamaño de letra"); l4:SetPoint("TOPLEFT", 16, -200)
  local s4 = UI.Slider(g, 200, 0.8, 1.5, 0.05, d.letra.scale or 1, function(v) d.letra.scale = v; UI.RefreshFonts() end, function(v) return ("%d%%"):format(v * 100 + 0.5) end)
  s4:SetPoint("TOPLEFT", 16, -218)
  local h4 = UI.Text(g, 10, C.dim); h4:SetPoint("TOPLEFT", 16, -246); h4:SetPoint("RIGHT", -16, 0); h4:SetJustifyH("LEFT")
  h4:SetText("El medidor de amenaza, las pantallas de mensajes, los eventos y el rastreador tienen su propio tamaño; su fuente es esta salvo que les elijas otra. Con letras grandes, /reload recoloca mejor las páginas.")
  local l5 = UI.Label(g, "Barras (temporizadores, pantallas y ventanitas)"); l5:SetPoint("TOPLEFT", 16, -386)
  local f5 = UI.Choice(g, 200, UI.BarList, function() return d.letra.barra or "" end, function(v) d.letra.barra = v; UI.RefreshBars() end)
  f5:SetPoint("TOPLEFT", 16, -402)
  local t = UI.Toggle(g, "Botón en el minimapa", nil, function() return not d.minimap.hide end, function(v) d.minimap.hide = not v; S:Minimap() end)
  t:SetPoint("TOPLEFT", 16, -280); t:SetPoint("RIGHT", -16, 0)
  local bs = UI.ButtonRow(g, {
    { "Recolocar el panel", "ghost", function() P.Hub:ResetPos() end },
    { "Recolocar ventanitas", "ghost", function() for _, p in pairs(P.panels) do p:ResetPos() end end },
  }, 26)
  bs[1]:SetPoint("TOPLEFT", 16, -326)
  -- todo lo que sale en pantalla a la vez (idea de «Lock / Test all frames» de Nova)
  local moving
  local bs2 = UI.ButtonRow(g, {
    { "Mover todo", "primary", function()
      moving = not moving
      if P.Overlay then P.Overlay:SetLocked(not moving) end
      if P.db.eventos then P.db.eventos.locked = not moving; local m = P.byKey.eventos; if m and m.Apply then m:Apply() end end
      if P.db.rastreador then for _, t in ipairs(P.db.rastreador.trackers) do t.locked = not moving end; P.db.rastreador.itemLocked = not moving; local m = P.byKey.rastreador; if m and m.Refresh then m:Refresh() end end
      for _, p in pairs(P.panels) do if p.d then p.d.locked = not moving end end
      if P.db.timers then P.db.timers.locked = not moving; local m = P.byKey.timers; if m and m.Apply then m:Apply() end end
      P:Print(moving and "ya puedes mover pantallas, eventos, rastreadores y ventanitas. Pulsa otra vez para fijarlos." or "todo fijado.")
    end, { "Mover todo", "Desbloquea a la vez pantallas de mensajes, eventos en pantalla, rastreadores, barra de objetos y ventanitas." } },
    { "Probar todo", "ghost", function()
      if P.Overlay then P.Overlay:Demo() end
      local ev = P.byKey.eventos; if ev and ev.Test then ev:Test() end
      local am = P.byKey.amenaza; if am and am.Test then am:Test() end
      if P.Agro then P.Agro:SetTest(true) end
      local cd = P.byKey.cd; if cd and cd.Panel then cd:Panel():Open() end
      local es = P.byKey.estado; if es and es.Open then es:Open() end
    end, { "Probar todo", "Enseña mensajes de prueba en todas las pantallas para colocarlas." } },
  }, 26)
  bs2[1]:SetPoint("TOPLEFT", 16, -360)
  local cr = UI.Text(g, 10, C.dim); cr:SetPoint("BOTTOMLEFT", 16, 14); cr:SetPoint("RIGHT", -16, 0)
  cr:SetText("Creado por Don Arequipa - Líder de la Comunidad Wargames.\nIdeas de KaderRaidTools, Kader's Raid Utilities, Invisus Raid Tools, PullTracker, Tacticator, BiSList, PhenomRaidTools, Nova Raid Companion, SylingTracker, ClassTactics, ClassTimer, Mythic Dungeon Tools y Radial Everything; código y arte propios. Mapas de Clásico y TBC: Atlas (GPL).")

  local logo = page:CreateTexture(nil, "ARTWORK"); logo:SetTexture(P.MEDIA .. "LogoCompleto"); logo:SetSize(130, 130)
  logo:SetPoint("TOP", g, "BOTTOM", 0, -10)

  local m = UI.Card(page, "Herramientas", "Interface\\Icons\\INV_Misc_Wrench_01")
  m:SetPoint("TOPLEFT", g, "TOPRIGHT", 14, 0); m:SetPoint("BOTTOMRIGHT")
  local h = UI.Text(m, 10, C.dim); h:SetPoint("TOPLEFT", 16, -40); h:SetPoint("RIGHT", -16, 0)
  h:SetText("Apaga lo que no uses. Si un addon de la comunidad ya lleva una herramienta, se le cede (morado); puedes usarla aquí igualmente.")
  page.mods = UI.List(m, 40, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 8, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 0); r.n:SetPoint("RIGHT", -230, 0)
    r.dsc = UI.Text(r, 10, C.dim); r.dsc:SetPoint("TOPLEFT", r.n, "BOTTOMLEFT", 0, -3); r.dsc:SetPoint("RIGHT", -230, 0); r.dsc:SetHeight(12)
    r.sw = UI.Switch(r, true, function(on) P:SetEnabled(r.data.key, on); S.show(page) end); r.sw:SetPoint("RIGHT", -10, 0)
    r.force = UI.Button(r, "", 150, 22, "ghost", function()
      local key = r.data.key
      P:SetForced(key, not P.db.force[key]); S.show(page)
    end)
    r.force:SetPoint("RIGHT", r.sw, "LEFT", -12, 0)
  end, function(r, mod)
    r.icon:SetTexture(mod.icon); r.n:SetText(mod.name); r.dsc:SetText(mod.desc or "")
    r.sw:SetChecked(P:Enabled(mod.key))
    local owner
    for _, a in ipairs(mod.owner or {}) do if not owner and P.loadedOwners and P.loadedOwners[a] then owner = P.loadedOwners[a] end end
    if owner then
      r.force:Show()
      r.force.text:SetText(P.db.force[mod.key] and "Usando aquí" or ("Cedido a " .. owner))
      r.force:SetStyle(P.db.force[mod.key] and "ghost" or "primary")
      r.force.tip = { "Cesión", P.db.force[mod.key] and "Clic: volver a cederlo." or "Clic: usarlo aquí igualmente." }
    else r.force:Hide() end
  end)
  page.mods:SetPoint("TOPLEFT", 16, -72); page.mods:SetPoint("BOTTOMRIGHT", -20, 14)
end
function S.show(page)
  local list = {}
  for _, mod in ipairs(P.modules) do if not mod.core and not mod.hidden then list[#list + 1] = mod end end
  page.mods:SetData(list)
end

-- Registro común de estilo (lo administra JaidenUI+). "" y 1 son los valores de serie.
do
	local E = _G.WargamesEstilo or {}; _G.WargamesEstilo = E; E.addons = E.addons or {}
	E.addons["PathwatchRaidTools"] = {
		claves = function() return { font = true, letra = true, barra = true, escala = true } end,
		leer = function()
			local d = P.db; if not d then return end
			return { font = d.letra.font or "", letra = d.letra.scale or 1, barra = d.letra.barra or "", escala = d.hub.scale or 1 }
		end,
		poner = function(t)
			local d = P.db; if not d then return end
			if t.font then d.letra.font = t.font end
			if t.letra then d.letra.scale = t.letra end
			if t.barra then
				d.letra.barra = t.barra
				if P.db.agro then P.db.agro.texture = UI.BarTex() end      -- el medidor de amenaza, igual
			end
			if t.escala then d.hub.scale = t.escala; if P.Hub and P.Hub.frame then P.Hub.frame:SetScale(t.escala) end end
			UI.RefreshFonts(); UI.RefreshBars()
			if P.Agro and P.Agro.Apply and P.db.agro then P.Agro:Apply() end
		end,
	}
end
