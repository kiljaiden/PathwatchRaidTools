--[[ Pathwatch Raid Tools - Modules/Ruedas.lua
     Ruedas de acciones (ideas de Radial Everything, código propio, hecho para 3.3.5): pulsas un atajo y sale una
     rueda de botones alrededor del ratón (o en el centro) con hechizos, objetos, macros, monturas, emociones o
     marcas de banda. Clic en uno (o su número 1-9, 0, -, =) y la rueda se cierra.
       · Varias ruedas, cada una con su atajo, 4, 8, 12 o 16 casillas, tamaño y modo:
           «Clic» (el atajo abre y cierra) o «Mantener» (se cierra al soltar el atajo si el cliente lo avisa; si no, al usar una casilla o con Escape).
       · Ruedas de serie: Emociones, Banda y grupo (marcas y quitar marca), Monturas, Consumibles y Profesiones.
       · Rellenar de golpe con tus monturas, tus profesiones o las marcas; Mayús+clic en un hechizo del libro o en un
         objeto para meterlo en la casilla elegida.
       · Funciona en combate: los botones son seguros (Escape la cierra). La rueda no se puede cambiar en combate;
         se aplica al salir. Las emociones no se lanzan en campos de batalla. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local U = P.Util

local W = P:Module({
  key = "ruedas", name = "Ruedas de acciones", group = "personaje", order = 30,
  icon = "Interface\\Icons\\Spell_Arcane_PortalDalaran",
  desc = "Un atajo abre una rueda de botones con hechizos, objetos, macros, monturas, emociones o marcas. Funciona en combate.",
  defaults = { wheels = { __noMerge = true }, atCursor = true, closeAfter = true, numberKeys = true, seeded = false },
})
local function mdb() return P.db.ruedas end

local KINDS = { { "spell", "Hechizo" }, { "item", "Objeto" }, { "macro", "Macro (nombre)" }, { "text", "Texto de macro" }, { "mount", "Montura" }, { "emote", "Emoción" }, { "mark", "Marca de banda" } }
local EMOTES = { { "WAVE", "Saludar" }, { "BOW", "Reverencia" }, { "CHEER", "Vítores" }, { "DANCE", "Bailar" }, { "LAUGH", "Reír" }, { "THANK", "Gracias" },
                 { "APPLAUD", "Aplaudir" }, { "ROAR", "Rugir" }, { "SALUTE", "Saludo militar" }, { "HUG", "Abrazar" }, { "KISS", "Beso" }, { "CRY", "Llorar" },
                 { "FLEX", "Músculo" }, { "SIT", "Sentarse" }, { "KNEEL", "Arrodillarse" }, { "PRAY", "Rezar" } }
local MARKS = { { 8, "Calavera" }, { 7, "Cruz" }, { 6, "Cuadrado" }, { 5, "Luna" }, { 4, "Triángulo" }, { 3, "Diamante" }, { 2, "Círculo" }, { 1, "Estrella" }, { 0, "Quitar marca" } }
local NUMKEYS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }

-------------------------------------------------------------------------------
-- Ruedas de serie
-------------------------------------------------------------------------------
local function Seed()
  local d = mdb()
  if d.seeded then return end
  d.seeded = true
  local emo = { name = "Emociones", key = nil, mode = "click", size = 8, radius = 90, slots = {} }
  for i = 1, 8 do emo.slots[i] = { kind = "emote", value = EMOTES[i][1] } end
  local raid = { name = "Banda y grupo", key = nil, mode = "click", size = 12, radius = 110, slots = {} }
  for i, m in ipairs(MARKS) do raid.slots[i] = { kind = "mark", value = m[1] } end
  raid.slots[10] = { kind = "text", value = "/readycheck", label = "Pase de lista", icon = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  raid.slots[11] = { kind = "text", value = "/roll", label = "Tirar dados", icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" }
  raid.slots[12] = { kind = "text", value = "/run local P = PathwatchRaidTools; if P and P.Pull then P:Pull(10) end", label = "Pull 10 s", icon = "Interface\\Icons\\Ability_Hunter_Pet_Bear" }
  table.insert(d.wheels, emo)
  table.insert(d.wheels, raid)
  table.insert(d.wheels, { name = "Monturas", mode = "click", size = 8, radius = 90, slots = {}, fill = "mounts" })
  table.insert(d.wheels, { name = "Consumibles", mode = "click", size = 8, radius = 90, slots = {} })
  table.insert(d.wheels, { name = "Profesiones", mode = "click", size = 8, radius = 90, slots = {}, fill = "profs" })
end

-------------------------------------------------------------------------------
-- Qué hace cada casilla
-------------------------------------------------------------------------------
local function SlotInfo(s)
  if not s or not s.kind or (s.value == nil or s.value == "") then return end
  local k, v = s.kind, s.value
  if k == "spell" or k == "mount" then
    local name, _, icon = GetSpellInfo(tonumber(v) or v)
    name = name or v
    return { type = "spell", attr = "spell", val = name, icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark", label = s.label or name }
  elseif k == "item" then
    local id = tonumber(v) or tonumber(tostring(v):match("item:(%d+)"))
    local name, _, _, _, _, _, _, _, _, icon = GetItemInfo(id or v)
    return { type = "item", attr = "item", val = id and ("item:" .. id) or v, icon = icon or (id and GetItemIcon and GetItemIcon(id)) or "Interface\\Icons\\INV_Misc_Bag_10", label = s.label or name or tostring(v) }
  elseif k == "macro" then
    local idx = GetMacroIndexByName(v)
    local _, icon = GetMacroInfo(idx or 0)
    return { type = "macro", attr = "macro", val = v, icon = icon or "Interface\\Icons\\INV_Misc_Note_06", label = s.label or v }
  elseif k == "text" then
    return { type = "macro", attr = "macrotext", val = v, icon = s.icon or "Interface\\Icons\\INV_Misc_Note_01", label = s.label or v }
  elseif k == "emote" then
    local label = v
    for _, e in ipairs(EMOTES) do if e[1] == v then label = e[2] end end
    return { type = "macro", attr = "macrotext", val = ("/run if select(2, IsInInstance()) ~= \"pvp\" then DoEmote(\"%s\") end"):format(v), icon = "Interface\\Icons\\Spell_Holy_Excorcism", label = s.label or label }
  elseif k == "mark" then
    local n = tonumber(v) or 0
    local label = "Marca"
    for _, m in ipairs(MARKS) do if m[1] == n then label = m[2] end end
    return { type = "macro", attr = "macrotext", val = ("/run SetRaidTarget(\"target\", %d)"):format(n),
             icon = n > 0 and ("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. n) or "Interface\\Buttons\\UI-GroupLoot-Pass-Up", label = s.label or label, noCrop = true }
  end
end
W.SlotInfo = SlotInfo

-------------------------------------------------------------------------------
-- Marcos seguros
-------------------------------------------------------------------------------
local owner = CreateFrame("Frame", "PathwatchRT_RuedasAtajos", UIParent)
local rings = {}
local pending

local function Ring(i)
  if rings[i] then return rings[i] end
  local r = CreateFrame("Frame", "PathwatchRT_Rueda" .. i, UIParent, "SecureHandlerShowHideTemplate")
  r:SetFrameStrata("DIALOG"); r:SetSize(260, 260); r:Hide()
  r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetTexture(P.MEDIA .. "Ring"); r.bg:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.35)
  r.title = UI.Text(r, 12, C.text, "OUTLINE"); r.title:SetPoint("CENTER")
  r.btns = {}
  -- cerrar: Escape y el propio atajo en modo clic
  local close = CreateFrame("Button", "PathwatchRT_RuedaCerrar" .. i, r, "SecureHandlerClickTemplate")
  close:SetFrameRef("ring", r)
  close:SetAttribute("_onclick", [[ self:GetFrameRef("ring"):Hide() ]])
  r.close = close
  -- abrir
  local open = CreateFrame("Button", "PathwatchRT_RuedaAbrir" .. i, UIParent, "SecureHandlerClickTemplate")
  open:RegisterForClicks("AnyDown", "AnyUp")
  open:SetFrameRef("ring", r)
  open:SetAttribute("_onclick", [[
    local ring = self:GetFrameRef("ring")
    local hold = self:GetAttribute("hold")
    if down == false then
      if hold then ring:Hide() end
    elseif hold then
      ring:Show()
    elseif ring:IsShown() then
      ring:Hide()
    else
      ring:Show()
    end
  ]])
  -- fuera de combate, la rueda sale donde está el ratón
  open:SetScript("PreClick", function(_, _, down)
    if down ~= false and not InCombatLockdown() and mdb().atCursor and not r:IsShown() then
      local x, y = GetCursorPosition()
      local s = UIParent:GetEffectiveScale()
      r:ClearAllPoints(); r:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end
  end)
  r.open = open
  -- números 1-9... y Escape mientras está abierta
  r:SetAttribute("_onshow", [[
    local n = self:GetAttribute("count") or 0
    if self:GetAttribute("numbers") then
      for i = 1, n do
        local key = self:GetAttribute("numkey" .. i)
        if key then self:SetBindingClick(true, key, self:GetAttribute("btn" .. i)) end
      end
    end
    self:SetBindingClick(true, "ESCAPE", self:GetAttribute("closer"))
  ]])
  r:SetAttribute("_onhide", [[ self:ClearBindings() ]])
  r:SetAttribute("closer", close:GetName())
  rings[i] = r
  return r
end

local function SlotButton(r, i, k)
  local b = r.btns[k]
  if b then return b end
  b = CreateFrame("Button", r:GetName() .. "Boton" .. k, r, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyUp")
  b:SetSize(40, 40)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
  b.edge = UI.Border(b, C.lineHi)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetTexture(UI.WHITE); b.hl:SetVertexColor(1, 1, 1, 0.2)
  b.num = UI.Text(b, 9, C.accent, "OUTLINE"); b.num:SetPoint("TOPLEFT", 2, -2)
  b.label = UI.Text(b, 9, C.text, "OUTLINE"); b.label:SetPoint("TOP", b, "BOTTOM", 0, -2); b.label:SetWidth(80)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.info and self.info.type == "spell" and self.spellLink then GameTooltip:SetHyperlink(self.spellLink)
    elseif self.info and self.info.type == "item" then local id = tonumber(tostring(self.info.val):match("item:(%d+)")); if id then GameTooltip:SetHyperlink("item:" .. id) end
    else GameTooltip:AddLine(self.info and self.info.label or "", 1, 1, 1) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- se cierra al usarla
  r:WrapScript(b, "OnClick", [[ return nil, true ]], [[ if owner:GetAttribute("closeAfter") then owner:Hide() end ]])
  r.btns[k] = b
  return b
end

function W:Apply()
  if InCombatLockdown() then pending = true return end
  pending = nil
  ClearOverrideBindings(owner)
  local d = mdb()
  for i, wh in ipairs(d.wheels) do
    local r = Ring(i)
    r:Hide()
    local n = wh.size or 8
    local rad = wh.radius or 90
    r:SetSize(rad * 2 + 60, rad * 2 + 60)
    r:SetScale(wh.scale or 1)
    if not d.atCursor then r:ClearAllPoints(); r:SetPoint("CENTER") end
    r.title:SetText(wh.name)
    r:SetAttribute("count", n)
    r:SetAttribute("numbers", d.numberKeys and true or nil)
    r:SetAttribute("closeAfter", d.closeAfter and true or nil)
    for k = 1, 16 do
      local b = SlotButton(r, i, k)
      if k <= n then
        local a = (k - 1) / n * 2 * math.pi
        b:ClearAllPoints(); b:SetPoint("CENTER", r, "CENTER", math.sin(a) * rad, math.cos(a) * rad)
        local info = SlotInfo(wh.slots[k])
        b.info = info
        b:SetAttribute("type", nil); b:SetAttribute("spell", nil); b:SetAttribute("item", nil); b:SetAttribute("macro", nil); b:SetAttribute("macrotext", nil)
        if info then
          b:SetAttribute("type", info.type); b:SetAttribute(info.attr, info.val)
          b.icon:SetTexture(info.icon)
          if info.noCrop then b.icon:SetTexCoord(0, 1, 0, 1) else b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
          b.icon:SetDesaturated(false); b.icon:SetAlpha(1)
          b.label:SetText(info.label or "")
          b.spellLink = info.type == "spell" and GetSpellLink(info.val) or nil
        else
          b.icon:SetTexture("Interface\\Buttons\\UI-EmptySlot-White"); b.icon:SetTexCoord(0, 1, 0, 1); b.icon:SetAlpha(0.35); b.label:SetText("")
        end
        b.num:SetText(NUMKEYS[k] or "")
        r:SetAttribute("btn" .. k, b:GetName())
        r:SetAttribute("numkey" .. k, NUMKEYS[k])
        b:Show()
      else
        b:Hide()
      end
    end
    r.open:SetAttribute("hold", wh.mode == "hold" and true or nil)
    if wh.key and wh.key ~= "" then SetOverrideBindingClick(owner, false, wh.key, r.open:GetName(), "LeftButton") end
  end
  for i = #d.wheels + 1, #rings do rings[i]:Hide(); rings[i].open:SetAttribute("hold", nil) end
end

-- rellenar
function W:Fill(wh, what)
  wh.slots = {}
  if what == "mounts" then
    for i = 1, math.min(GetNumCompanions("MOUNT"), 16) do local _, _, sp = GetCompanionInfo("MOUNT", i); wh.slots[i] = { kind = "mount", value = sp } end
    wh.size = math.min(16, math.max(4, math.ceil(GetNumCompanions("MOUNT") / 4) * 4))
  elseif what == "profs" then
    local i, n = 1, 0
    local PROF = { 2259, 3908, 2108, 4036, 7411, 25229, 45357, 2018, 2366, 2575, 8613, 2550, 3273, 7620, 53428, 818, 51005, 31252, 1804, 13262 }
    local want = {}
    for _, id in ipairs(PROF) do local nm = GetSpellInfo(id); if nm then want[nm] = id end end
    while true do
      local nm = GetSpellName(i, BOOKTYPE_SPELL)
      if not nm then break end
      if want[nm] and n < 16 then n = n + 1; wh.slots[n] = { kind = "spell", value = nm }; want[nm] = nil end
      i = i + 1
    end
  elseif what == "marks" then
    for k, m in ipairs(MARKS) do wh.slots[k] = { kind = "mark", value = m[1] } end
    wh.size = 12
  elseif what == "emotes" then
    for k = 1, math.min(wh.size or 8, #EMOTES) do wh.slots[k] = { kind = "emote", value = EMOTES[k][1] } end
  end
end

P:On("PLAYER_REGEN_ENABLED", function() if pending then W:Apply() end end)
P:On("COMPANION_LEARNED", function() for _, wh in ipairs(mdb().wheels) do if wh.fill == "mounts" then W:Fill(wh, "mounts") end end; W:Apply() end)
function W.enable()
  Seed()
  for _, wh in ipairs(mdb().wheels) do if wh.fill and not next(wh.slots) then W:Fill(wh, wh.fill) end end
  P:After(1, function() W:Apply() end)
end
function W.disable() if not InCombatLockdown() then ClearOverrideBindings(owner); for _, r in ipairs(rings) do r:Hide() end end end
P:Slash({ "rueda", "radial" }, "[número]  abre una rueda de acciones (fuera de combate)", function(r)
  local i = tonumber(r) or 1
  if rings[i] and not InCombatLockdown() then if rings[i]:IsShown() then rings[i]:Hide() else rings[i]:ClearAllPoints(); rings[i]:SetPoint("CENTER"); rings[i]:Show() end end
end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local page, selW, selS, capture = nil, 1, 1, nil
local function cur() return mdb().wheels[selW] end

-- Mayús+clic en un hechizo u objeto mientras la página está abierta
hooksecurefunc("ChatEdit_InsertLink", function(link)
  if not (page and page:IsVisible() and link) then return end
  local wh = cur(); if not wh then return end
  local sp = link:match("|Hspell:(%d+)")
  local it = link:match("|Hitem:(%d+)")
  if sp then wh.slots[selS] = { kind = "spell", value = tonumber(sp) }
  elseif it then wh.slots[selS] = { kind = "item", value = tonumber(it) } else return end
  selS = math.min((wh.size or 8), selS + 1)
  W:Apply(); W.show(page)
end)

function W.build(pg)
  page = pg
  local left = UI.Card(pg, "Ruedas", "Interface\\Icons\\Spell_Arcane_PortalDalaran")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(250)
  local add = UI.Button(left, "+ Nueva", 70, 22, "primary", function()
    UI.Prompt("Nombre de la rueda", "Mi rueda", function(n) if n and n ~= "" then table.insert(mdb().wheels, { name = n, mode = "click", size = 8, radius = 90, slots = {} }); selW = #mdb().wheels; W:Apply(); W.show(pg) end end)
  end)
  add:SetPoint("TOPRIGHT", -10, -9)
  pg.wl = UI.List(left, 40, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 10, -6); r.t:SetPoint("RIGHT", -10, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 10, 6); r.s:SetPoint("RIGHT", -10, 0)
    r:SetScript("OnClick", function(self) selW = self.index; selS = 1; W.show(pg) end)
  end, function(r, wh, i)
    r.t:SetText(wh.name)
    r.s:SetText((wh.key and ("Atajo: |cff40dcc8" .. wh.key .. "|r") or "|cffffbd42sin atajo|r") .. " · " .. (wh.size or 8) .. " casillas · " .. (wh.mode == "hold" and "mantener" or "clic"))
    r:SetSelected(i == selW)
  end)
  pg.wl:SetPoint("TOPLEFT", 12, -42); pg.wl:SetPoint("BOTTOMRIGHT", -16, 90)
  local g1 = UI.Toggle(left, "Salir donde está el ratón", nil, function() return mdb().atCursor end, function(v) mdb().atCursor = v; W:Apply() end)
  g1:SetPoint("BOTTOMLEFT", 12, 62); g1:SetWidth(226)
  local g2 = UI.Toggle(left, "Cerrar al usar una casilla", nil, function() return mdb().closeAfter end, function(v) mdb().closeAfter = v; W:Apply() end)
  g2:SetPoint("BOTTOMLEFT", 12, 36); g2:SetWidth(226)
  local g3 = UI.Toggle(left, "Números 1-9, 0, -, = en la rueda", nil, function() return mdb().numberKeys end, function(v) mdb().numberKeys = v; W:Apply() end)
  g3:SetPoint("BOTTOMLEFT", 12, 10); g3:SetWidth(226)
  pg.gtoggles = { g1, g2, g3 }

  local right = UI.Card(pg)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0); right:SetPoint("BOTTOMRIGHT")
  pg.right = right
  pg.name = UI.Text(right, 15, C.text); pg.name:SetPoint("TOPLEFT", 14, -12)
  local bar = UI.ButtonRow(right, {
    { "Atajo", "primary", function()
      capture = true; pg.keyBtn.text:SetText("Pulsa una tecla..."); pg.catcher:Show(); pg.catcher:EnableKeyboard(true)
    end, { "Atajo", "Pulsa el botón y luego la tecla (con Mayús, Ctrl o Alt si quieres). Escape: quitar el atajo." } },
    { "Probar", "ghost", function() local r = rings[selW]; if r and not InCombatLockdown() then r:ClearAllPoints(); r:SetPoint("CENTER"); r:Show() end end },
    { "Nombre", "ghost", function() local wh = cur(); if wh then UI.Prompt("Nombre de la rueda", wh.name, function(n) if n and n ~= "" then wh.name = n; W:Apply(); W.show(pg) end end) end end },
    { "Duplicar", "ghost", function() local wh = cur(); if wh then local c = U.Copy(wh); c.name = wh.name .. " (copia)"; c.key = nil; table.insert(mdb().wheels, c); selW = #mdb().wheels; W:Apply(); W.show(pg) end end },
    { "Borrar", "danger", function() local wh = cur(); if wh then UI.Confirm("¿Borrar la rueda " .. wh.name .. "?", function() table.remove(mdb().wheels, selW); selW = 1; W:Apply(); W.show(pg) end) end end },
  }, 24)
  bar[1]:SetPoint("TOPLEFT", 14, -40)
  pg.keyBtn = bar[1]
  -- captura de tecla
  local catcher = CreateFrame("Frame", nil, pg); catcher:SetAllPoints(); catcher:EnableMouse(true); catcher:Hide()
  catcher:SetFrameLevel(pg:GetFrameLevel() + 50)
  catcher:SetScript("OnKeyDown", function(self, key)
    if key:find("SHIFT") or key:find("CTRL") or key:find("ALT") then return end
    self:EnableKeyboard(false); self:Hide(); capture = nil
    local wh = cur(); if not wh then return end
    if key == "ESCAPE" then wh.key = nil
    else wh.key = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key end
    W:Apply(); W.show(pg)
  end)
  catcher:SetScript("OnMouseDown", function(self) self:EnableKeyboard(false); self:Hide(); capture = nil; W.show(pg) end)
  pg.catcher = catcher

  local l1 = UI.Label(right, "Modo"); l1:SetPoint("TOPLEFT", 14, -76)
  pg.mode = UI.Choice(right, 150, { { "click", "Clic: abre y cierra" }, { "hold", "Mantener pulsado" } }, function() return cur() and cur().mode end, function(v) cur().mode = v; W:Apply(); W.show(pg) end)
  pg.mode:SetPoint("TOPLEFT", 14, -90)
  local l2 = UI.Label(right, "Casillas"); l2:SetPoint("TOPLEFT", 180, -76)
  pg.size = UI.Choice(right, 90, { { 4, "4" }, { 8, "8" }, { 12, "12" }, { 16, "16" } }, function() return cur() and cur().size end, function(v) cur().size = v; selS = math.min(selS, v); W:Apply(); W.show(pg) end)
  pg.size:SetPoint("TOPLEFT", 180, -90)
  local l3 = UI.Label(right, "Tamaño de la rueda"); l3:SetPoint("TOPLEFT", 290, -76)
  pg.rad = UI.Slider(right, 160, 60, 200, 10, 90, function(v) local wh = cur(); if wh then wh.radius = v; W:Apply() end end)
  pg.rad:SetPoint("TOPLEFT", 290, -92)
  local l4 = UI.Label(right, "Rellenar con"); l4:SetPoint("TOPLEFT", 480, -76)
  local fb = UI.ButtonRow(right, {
    { "Monturas", "ghost", function() local wh = cur(); if wh then W:Fill(wh, "mounts"); W:Apply(); W.show(pg) end end },
    { "Profesiones", "ghost", function() local wh = cur(); if wh then W:Fill(wh, "profs"); W:Apply(); W.show(pg) end end },
    { "Marcas", "ghost", function() local wh = cur(); if wh then W:Fill(wh, "marks"); W:Apply(); W.show(pg) end end },
    { "Emociones", "ghost", function() local wh = cur(); if wh then W:Fill(wh, "emotes"); W:Apply(); W.show(pg) end end },
  }, 22)
  fb[1]:SetPoint("TOPLEFT", 480, -90)

  -- vista de la rueda (casillas para elegir)
  pg.preview = CreateFrame("Frame", nil, right); pg.preview:SetSize(260, 260); pg.preview:SetPoint("TOPLEFT", 14, -126)
  pg.preview.bg = pg.preview:CreateTexture(nil, "BACKGROUND"); pg.preview.bg:SetAllPoints(); pg.preview.bg:SetTexture(P.MEDIA .. "Ring"); pg.preview.bg:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.3)
  pg.slots = {}
  for k = 1, 16 do
    local b = UI.Button(pg.preview, "", 36, 36, "ghost", function() selS = k; W.show(pg) end)
    b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetPoint("TOPLEFT", 3, -3); b.ic:SetPoint("BOTTOMRIGHT", -3, 3)
    b.n = UI.Text(b, 9, C.accent, "OUTLINE"); b.n:SetPoint("TOPLEFT", 2, -2); b.n:SetText(NUMKEYS[k] or "")
    pg.slots[k] = b
  end
  pg.hint = UI.Text(pg.preview, 10, C.dim); pg.hint:SetPoint("CENTER"); pg.hint:SetWidth(120)

  -- editor de la casilla
  local ed = CreateFrame("Frame", nil, right); ed:SetPoint("TOPLEFT", pg.preview, "TOPRIGHT", 20, 0); ed:SetPoint("BOTTOMRIGHT", -14, 12)
  pg.slotTitle = UI.Text(ed, 13, C.text); pg.slotTitle:SetPoint("TOPLEFT")
  local lk = UI.Label(ed, "Qué hace"); lk:SetPoint("TOPLEFT", 0, -28)
  pg.kind = UI.Choice(ed, 180, KINDS, function() local wh = cur(); local s = wh and wh.slots[selS]; return s and s.kind or "spell" end, function(v)
    local wh = cur(); if not wh then return end
    wh.slots[selS] = wh.slots[selS] or {}; wh.slots[selS].kind = v; wh.slots[selS].value = nil; W:Apply(); W.show(pg) end)
  pg.kind:SetPoint("TOPLEFT", 0, -42)
  pg.value = UI.Field(ed, "Valor", 260, "nombre, id o texto"); pg.value:SetPoint("TOPLEFT", 0, -96)
  pg.value.onCommit = function(e) local wh = cur(); if not wh then return end; wh.slots[selS] = wh.slots[selS] or { kind = "spell" }; local t = e:GetText(); wh.slots[selS].value = tonumber(t) or t; W:Apply(); W.show(pg) end
  pg.pick = UI.Button(ed, "Elegir...", 90, 24, "ghost", function()
    local wh = cur(); if not wh then return end
    local s = wh.slots[selS] or { kind = "spell" }
    local items = {}
    if s.kind == "emote" then for _, e in ipairs(EMOTES) do items[#items + 1] = { text = e[2], func = function() wh.slots[selS] = { kind = "emote", value = e[1] }; W:Apply(); W.show(pg) end } end
    elseif s.kind == "mark" then for _, m in ipairs(MARKS) do items[#items + 1] = { text = m[2], func = function() wh.slots[selS] = { kind = "mark", value = m[1] }; W:Apply(); W.show(pg) end } end
    elseif s.kind == "mount" then for i = 1, GetNumCompanions("MOUNT") do local _, nm, sp = GetCompanionInfo("MOUNT", i); items[#items + 1] = { text = nm, func = function() wh.slots[selS] = { kind = "mount", value = sp }; W:Apply(); W.show(pg) end } end
    elseif s.kind == "macro" then for i = 1, 54 do local nm = GetMacroInfo(i); if nm then items[#items + 1] = { text = nm, func = function() wh.slots[selS] = { kind = "macro", value = nm }; W:Apply(); W.show(pg) end } end end
    else items[#items + 1] = { text = "Mayús+clic en un hechizo del libro o en un objeto de tus bolsas", title = true } end
    if #items > 30 then for i = #items, 31, -1 do items[i] = nil end end
    UI.Menu():Open(nil, items)
  end)
  pg.pick:SetPoint("LEFT", pg.value, "RIGHT", 8, 0)
  pg.label = UI.Field(ed, "Texto debajo (opcional)", 260, ""); pg.label:SetPoint("TOPLEFT", 0, -150)
  pg.label.onCommit = function(e) local wh = cur(); local s = wh and wh.slots[selS]; if s then s.label = e:GetText() ~= "" and e:GetText() or nil; W:Apply(); W.show(pg) end end
  local clr = UI.Button(ed, "Vaciar casilla", 120, 24, "danger", function() local wh = cur(); if wh then wh.slots[selS] = nil; W:Apply(); W.show(pg) end end)
  clr:SetPoint("TOPLEFT", 0, -190)
  local help = UI.Text(ed, 10, C.dim); help:SetPoint("TOPLEFT", 0, -230); help:SetPoint("RIGHT")
  help:SetText("Con esta página abierta, Mayús+clic en un hechizo del libro o en un objeto lo pone en la casilla elegida y pasa a la siguiente.\nLas ruedas no se pueden cambiar en combate: lo que cambies se aplica al salir.")
end

function W.show(pg)
  pg = pg or page
  if not pg then return end
  for _, t in ipairs(pg.gtoggles) do t:Refresh() end
  pg.wl:SetData(mdb().wheels)
  local wh = cur()
  UI.Shown(pg.right, wh ~= nil)
  if not wh then return end
  pg.name:SetText(wh.name)
  if not capture then pg.keyBtn.text:SetText(wh.key and ("Atajo: " .. wh.key) or "Poner atajo") end
  pg.mode:Refresh(); pg.size:Refresh()
  pg.rad.quiet = true; pg.rad:SetValue(wh.radius or 90); pg.rad.quiet = nil
  local n = wh.size or 8
  for k, b in ipairs(pg.slots) do
    if k <= n then
      local a = (k - 1) / n * 2 * math.pi
      b:ClearAllPoints(); b:SetPoint("CENTER", pg.preview, "CENTER", math.sin(a) * 100, math.cos(a) * 100)
      local info = SlotInfo(wh.slots[k])
      b.ic:SetTexture(info and info.icon or "Interface\\Buttons\\UI-EmptySlot-White")
      if info and not info.noCrop then b.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) else b.ic:SetTexCoord(0, 1, 0, 1) end
      b.ic:SetAlpha(info and 1 or 0.35)
      b:SetActive(k == selS)
      b.tip = { (NUMKEYS[k] or tostring(k)) .. ". " .. (info and info.label or "vacía") }
      b:Show()
    else b:Hide() end
  end
  pg.hint:SetText(wh.name)
  local s = wh.slots[selS]
  pg.slotTitle:SetText(("Casilla %s"):format(NUMKEYS[selS] or selS))
  pg.kind:Refresh()
  local v = s and s.value
  if s and s.kind == "spell" and tonumber(v) then v = GetSpellInfo(v) or v end
  pg.value:SetText(v and tostring(v) or "")
  pg.label:SetText(s and s.label or "")
end
function W.status() local n = 0; for _, wh in ipairs(mdb().wheels) do if wh.key then n = n + 1 end end; return #mdb().wheels .. " ruedas · " .. n .. " con atajo" end
