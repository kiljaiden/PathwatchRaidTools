--[[ Pathwatch Raid Tools - Modules/Rastreador.lua
     Rastreador de objetivos (ideas de SylingTracker, código propio, para 3.3.5): sustituye al seguimiento de
     misiones de Blizzard por uno o varios rastreadores que se mueven, se bloquean, cambian de tamaño, se desplazan
     con la rueda y se minimizan, cada uno con lo que quieras dentro y en el orden que quieras:
       · Misiones agrupadas por zona con barra de filtros (vigiladas o todas, zona actual, completadas, de grupo,
         diarias), nivel con el color de dificultad, etiquetas (élite, grupo, mazmorra, banda, JcJ, diaria),
         marca de «nueva», temporizadores, objetivos y recompensas en la descripción emergente.
         Clic: abrir en el registro · Mayús+clic: dejar de vigilar · Ctrl+clic: enlazar · clic derecho: menú
         (mapa, flecha, compartir, enlazar, abandonar).
       · Logros vigilados con sus criterios (y la opción de ocultar los hechos).
       · Progreso de la instancia: jefes muertos en esta instancia y tiempo dentro.
     Además, una barra de objetos de misión segura (no cambia en combate, como manda el juego) y una flecha que
     apunta al objetivo de la misión elegida (con TomTom, si está, también pone el punto de ruta).
     Reglas de visibilidad: ocultar en combate, en bandas, en campos de batalla y arenas, o si está vacío. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local D = P.Data
local U = P.Util

local R = P:Module({
  key = "rastreador", name = "Rastreador de objetivos", group = "rastreador", order = 10,
  owner = { "PathwatchQuester" },
  icon = "Interface\\Icons\\INV_Misc_Map_01",
  desc = "Misiones, logros y progreso de la instancia en rastreadores propios que sustituyen al de Blizzard, con barra de objetos y flecha.",
  defaults = {
    replace = true,
    trackers = { __noMerge = true, { id = 1, name = "Principal", contents = { "quests", "achiev", "instance" }, on = { quests = true, achiev = true, instance = true },
                 point = { "TOPRIGHT", "TOPRIGHT", -80, -220 }, w = 260, h = 460, locked = false, min = false, scale = 1, alpha = 0.55, auto = true } },
    filter = { all = false, zone = false, done = true, group = true, daily = true }, hideDoneCrit = true, newMins = 10,
    hideCombat = false, hideRaid = false, hidePvP = true, hideEmpty = true,
    itemBar = true, itemSize = 32, itemCols = 1, itemPoint = { "RIGHT", "RIGHT", -360, 0 }, itemLocked = false,
    gps = true, gpsPoint = { "TOP", "TOP", 0, -90 }, gpsQuest = nil, gpsAuto = true, tomtom = true,
    killed = {},
  },
})
local function mdb() return P.db.rastreador end
R.CONTENTS = { { "quests", "Misiones" }, { "achiev", "Logros vigilados" }, { "instance", "Progreso de la instancia" } }

-------------------------------------------------------------------------------
-- Datos: misiones
-------------------------------------------------------------------------------
local newQuests = {}   -- [título] = GetTime() al aceptarla
local TAGS = { ["Elite"] = "É", ["Élite"] = "É", ["Group"] = "G", ["Grupo"] = "G", ["Dungeon"] = "M", ["Mazmorra"] = "M", ["Raid"] = "B", ["Banda"] = "B",
               ["PvP"] = "JcJ", ["JcJ"] = "JcJ", ["Heroic"] = "H", ["Heroica"] = "H" }

local function Quests()
  local f = mdb().filter
  local zones, order = {}, {}
  local header
  local here = GetRealZoneText()
  local watched = {}
  for i = 1, GetNumQuestWatches() do local idx = GetQuestIndexForWatch(i); if idx then watched[idx] = true end end
  local timers = {}
  local tlist = { GetQuestTimers() }
  for i, t in ipairs(tlist) do local idx = GetQuestIndexForTimer(i); if idx then timers[idx] = t end end
  for i = 1, GetNumQuestLogEntries() do
    local title, level, tag, group, isHeader, _, done, daily, qid = GetQuestLogTitle(i)
    if isHeader then header = title
    elseif title then
      local show = f.all or watched[i]
      if show and f.zone and header ~= here then show = false end
      if show and done == 1 and not f.done then show = false end
      if show and (tag or (group and group > 1)) and not f.group then show = false end
      if show and daily == 1 and not f.daily then show = false end
      if show then
        if not zones[header or "?"] then zones[header or "?"] = {}; order[#order + 1] = header or "?" end
        local q = { index = i, title = title, level = level, tag = tag, group = group, done = done, daily = daily == 1, id = qid, watched = watched[i], timer = timers[i], objectives = {} }
        for j = 1, GetNumQuestLeaderBoards(i) do
          local text, kind, fin = GetQuestLogLeaderBoard(j, i)
          q.objectives[#q.objectives + 1] = { text = text or "", done = fin }
        end
        q.new = newQuests[title] and GetTime() - newQuests[title] < (mdb().newMins or 10) * 60
        local link, item
        if GetQuestLogSpecialItemInfo then link, item = GetQuestLogSpecialItemInfo(i) end
        if link then q.item = link; q.itemTex = item end
        table.insert(zones[header or "?"], q)
      end
    end
  end
  -- la zona actual primero
  table.sort(order, function(a, b) if (a == here) ~= (b == here) then return a == here end return a < b end)
  return zones, order
end
R.Quests = Quests

local function QuestTip(q)
  GameTooltip:AddLine(q.title, 1, 0.82, 0)
  local sel = GetQuestLogSelection()
  SelectQuestLogEntry(q.index)
  local _, objText = GetQuestLogQuestText()
  if objText and objText ~= "" then GameTooltip:AddLine(objText, 1, 1, 1, true) end
  for _, o in ipairs(q.objectives) do GameTooltip:AddLine((o.done and "|cff5cdb75" or "|cffcccccc") .. "- " .. o.text .. "|r") end
  local money = GetQuestLogRewardMoney()
  local nr, nc = GetNumQuestLogRewards(), GetNumQuestLogChoices()
  if money > 0 or nr > 0 or nc > 0 then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Recompensas", C.accent[1], C.accent[2], C.accent[3])
    if money > 0 then GameTooltip:AddLine(U.Money(money), 1, 1, 1) end
    for k = 1, nr do local n, tex, cnt = GetQuestLogRewardInfo(k); if n then GameTooltip:AddLine(("|T%s:16|t %s%s"):format(tex or "", n, (cnt or 1) > 1 and (" x" .. cnt) or ""), 1, 1, 1) end end
    if nc > 0 then GameTooltip:AddLine("A elegir:", 0.7, 0.7, 0.7) end
    for k = 1, nc do local n, tex, cnt = GetQuestLogChoiceInfo(k); if n then GameTooltip:AddLine(("|T%s:16|t %s%s"):format(tex or "", n, (cnt or 1) > 1 and (" x" .. cnt) or ""), 1, 1, 1) end end
  end
  if sel and sel > 0 then SelectQuestLogEntry(sel) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Clic: abrir · Mayús+clic: dejar de vigilar · Ctrl+clic: enlazar · clic derecho: menú", 0.55, 0.6, 0.66, true)
end

local function QuestMenu(q)
  local items = { { text = q.title, title = true },
    { text = "Abrir en el registro", func = function() if QuestLog_OpenToQuest then QuestLog_OpenToQuest(q.index) else ShowUIPanel(QuestLogFrame) end end },
    { text = q.watched and "Dejar de vigilar" or "Vigilar", func = function() if q.watched then RemoveQuestWatch(q.index) else AddQuestWatch(q.index) end; R:Dirty() end },
    { text = "Ver en el mapa", func = function() if WorldMap_OpenToQuest and q.id then WorldMap_OpenToQuest(q.id) else ToggleFrame(WorldMapFrame) end end },
    { text = "Seguir con la flecha", checked = mdb().gpsQuest == q.id, func = function() mdb().gpsQuest = (mdb().gpsQuest ~= q.id) and q.id or nil; mdb().gps = true; R:GPS() end },
    { text = "Enlazar en el chat", func = function() local l = GetQuestLink(q.index); if l then ChatEdit_InsertLink(l) end end },
    { text = "Compartir con el grupo", func = function() SelectQuestLogEntry(q.index); if GetQuestLogPushable() then QuestLogPushQuest() else P:Print("esta misión no se puede compartir.") end end },
    { text = "Abandonar...", color = C.bad, func = function() SelectQuestLogEntry(q.index); SetAbandonQuest(); StaticPopup_Show("ABANDON_QUEST", GetAbandonQuestName()) end },
  }
  UI.Menu():Open(nil, items)
end

-------------------------------------------------------------------------------
-- Datos: logros e instancia
-------------------------------------------------------------------------------
local function Achievements()
  local out = {}
  local ids = { GetTrackedAchievements and GetTrackedAchievements() }
  for _, id in ipairs(ids) do
    local _, name, points, completed, _, _, _, desc, _, icon = GetAchievementInfo(id)
    if name then
      local a = { id = id, name = name, icon = icon, desc = desc, points = points, crit = {} }
      for i = 1, GetAchievementNumCriteria(id) do
        local text, _, done, qty, req, _, flags, _, qstr = GetAchievementCriteriaInfo(id, i)
        if not (done and mdb().hideDoneCrit) then
          local progress = (flags and bit.band(flags, 1) == 1) and (qstr or (qty .. "/" .. req)) or nil
          a.crit[#a.crit + 1] = { text = text or "", done = done, progress = progress, value = (req and req > 1) and (qty / req) or nil }
        end
      end
      out[#out + 1] = a
    end
  end
  return out
end

local enteredAt
local function InstanceBlock()
  local inside, kind = IsInInstance()
  if not inside or (kind ~= "party" and kind ~= "raid") then return end
  local zone, _, size, heroic = P:InstanceInfo()
  local k = mdb().killed[zone] or {}
  local bosses = {}
  for _, r in ipairs(D.RAIDS or {}) do
    if r[1] == zone then for _, b in ipairs(r[2]) do bosses[#bosses + 1] = { name = b[2], dead = k[b[2]] } end end
  end
  -- jefes muertos que no están en la lista (mazmorras)
  local known = {}
  for _, b in ipairs(bosses) do known[b.name] = true end
  for name in pairs(k) do if name ~= "_t" and not known[name] then bosses[#bosses + 1] = { name = name, dead = true } end end
  local n = 0
  for _, b in ipairs(bosses) do if b.dead then n = n + 1 end end
  return { zone = zone, size = size, heroic = heroic, bosses = bosses, dead = n, since = enteredAt and (GetTime() - enteredAt) }
end
P:Listen("BOSS_KILL", function(name)
  local zone = P:InstanceInfo()
  if not zone or not name then return end
  mdb().killed[zone] = mdb().killed[zone] or { _t = time() }
  mdb().killed[zone][name] = true
  R:Dirty()
end)
-- se olvidan las muertes de instancias que ya no tienes guardadas (o de hace una semana)
local function CleanKills()
  local saved = {}
  for i = 1, (GetNumSavedInstances and GetNumSavedInstances() or 0) do local n = GetSavedInstanceInfo(i); if n then saved[n] = true end end
  for zone, t in pairs(mdb().killed) do
    if (time() - (t._t or 0) > 7 * 86400) or (not saved[zone] and time() - (t._t or 0) > 4 * 3600) then mdb().killed[zone] = nil end
  end
end

-------------------------------------------------------------------------------
-- Rastreadores
-------------------------------------------------------------------------------
local frames = {}
local dirty = true
function R:Dirty() dirty = true end

local function Hidden(t)
  local d = mdb()
  if d.hideCombat and InCombatLockdown() then return true end
  local _, kind = IsInInstance()
  if d.hideRaid and kind == "raid" then return true end
  if d.hidePvP and (kind == "pvp" or kind == "arena") then return true end
  return false
end

local function Line(f, i)
  local l = f.lines[i]
  if l then return l end
  l = CreateFrame("Button", nil, f.child)
  l:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  l.icon = l:CreateTexture(nil, "ARTWORK"); l.icon:SetSize(14, 14); l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  l.left = UI.Text(l, 11, C.text, "OUTLINE"); l.left:SetJustifyH("LEFT")
  l.right = UI.Text(l, 10, C.dim, "OUTLINE"); l.right:SetPoint("RIGHT", -4, 0); l.right:SetJustifyH("RIGHT")
  l.bar = CreateFrame("StatusBar", nil, l); UI.Barra(l.bar); l.bar:SetMinMaxValues(0, 1); l.bar:SetHeight(4)
  l.bar:SetStatusBarColor(C.accent[1], C.accent[2], C.accent[3]); l.bar.bg = UI.Tex(l.bar, "BACKGROUND", C.input, 0.8); l.bar.bg:SetAllPoints()
  l.hl = UI.Tex(l, "BACKGROUND", C.accent, 0.12); l.hl:SetAllPoints(); l.hl:Hide()
  l:SetScript("OnEnter", function(self)
    if self.e and (self.e.click or self.e.tip) then self.hl:Show() end
    if self.e and self.e.tip then GameTooltip:SetOwner(self, "ANCHOR_LEFT"); self.e.tip(GameTooltip); GameTooltip:Show() end
  end)
  l:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
  l:SetScript("OnClick", function(self, btn) if self.e and self.e.click then self.e.click(btn) end end)
  f.lines[i] = l
  return l
end

-- Construye la lista de líneas de un rastreador
local function Build(t)
  local out = {}
  local function add(e) out[#out + 1] = e end
  for _, key in ipairs(t.contents) do
    if t.on[key] then
      if key == "quests" then
        local zones, order = Quests()
        local n = 0
        for _, z in ipairs(order) do n = n + #zones[z] end
        if n > 0 then add({ head = true, text = ("Misiones (%d/%d)"):format(select(2, GetNumQuestLogEntries()) or n, MAX_QUESTLOG_QUESTS or 25), filter = true }) end
        for _, z in ipairs(order) do
          add({ zone = true, text = z, size = 10 })
          for _, q in ipairs(zones[z]) do
            local col = GetQuestDifficultyColor(q.level)
            local tag = q.tag and TAGS[q.tag] or (q.group and q.group > 1 and "G") or nil
            local pre = ("|cff%02x%02x%02x[%d%s%s]|r "):format(col.r * 255, col.g * 255, col.b * 255, q.level, tag and (" " .. tag) or "", q.daily and " D" or "")
            local state = q.done == 1 and " |cff5cdb75(hecha)|r" or (q.done == -1 and " |cffff6666(fallida)|r" or "")
            add({ text = pre .. q.title .. state .. (q.new and " |cffffbd42¡nueva!|r" or ""), right = q.timer and UI.Clock(q.timer) or nil, icon = q.itemTex, indent = 4,
              tip = function(tt) QuestTip(q) end,
              click = function(btn)
                if btn == "RightButton" then QuestMenu(q)
                elseif IsShiftKeyDown() then if q.watched then RemoveQuestWatch(q.index) else AddQuestWatch(q.index) end; R:Dirty()
                elseif IsControlKeyDown() then local l = GetQuestLink(q.index); if l then ChatEdit_InsertLink(l) end
                elseif QuestLog_OpenToQuest then QuestLog_OpenToQuest(q.index) else ShowUIPanel(QuestLogFrame) end
              end })
            if q.done ~= 1 then
              for _, o in ipairs(q.objectives) do
                add({ text = (o.done and "|cff5cdb75" or "|cffc8ccd2") .. "- " .. o.text .. "|r", indent = 16, size = 10 })
              end
            elseif #q.objectives == 0 or q.done == 1 then
              add({ text = "|cff5cdb75- Entrégala|r", indent = 16, size = 10 })
            end
          end
        end
      elseif key == "achiev" then
        local list = Achievements()
        if #list > 0 then add({ head = true, text = "Logros" }) end
        for _, a in ipairs(list) do
          add({ text = a.name, icon = a.icon, indent = 4, right = a.points and (a.points .. "") or nil,
            tip = function(tt) tt:AddLine(a.name, 1, 0.82, 0); tt:AddLine(a.desc or "", 1, 1, 1, true); tt:AddLine("Clic: abrir · Mayús+clic: dejar de vigilar", 0.55, 0.6, 0.66, true) end,
            click = function(btn)
              if IsShiftKeyDown() then RemoveTrackedAchievement(a.id); R:Dirty()
              elseif IsControlKeyDown() then local l = GetAchievementLink(a.id); if l then ChatEdit_InsertLink(l) end
              else if not AchievementFrame then AchievementFrame_LoadUI() end; if AchievementFrame_SelectAchievement then ShowUIPanel(AchievementFrame); AchievementFrame_SelectAchievement(a.id) end end
            end })
          if #a.crit == 0 then add({ text = "|cffc8ccd2- " .. (a.desc or "") .. "|r", indent = 16, size = 10 }) end
          for _, c in ipairs(a.crit) do
            add({ text = (c.done and "|cff5cdb75" or "|cffc8ccd2") .. "- " .. c.text .. "|r", right = c.progress, indent = 16, size = 10, value = c.value })
          end
        end
      elseif key == "instance" then
        local b = InstanceBlock()
        if b then
          add({ head = true, text = b.zone, right = (b.size or "") .. (b.heroic and " H" or "") })
          if b.since then add({ text = "Tiempo dentro", right = UI.Clock(b.since), indent = 4, size = 10 }) end
          if #b.bosses > 0 then add({ text = ("Jefes: %d/%d"):format(b.dead, #b.bosses), indent = 4, size = 10, value = b.dead / #b.bosses }) end
          for _, x in ipairs(b.bosses) do add({ text = (x.dead and "|cff5cdb75|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t " or "|cffc8ccd2- ") .. x.name .. "|r", indent = 16, size = 10 }) end
        end
      end
    end
  end
  return out
end

local FILTERS = { { "all", "Todas", "Todas las misiones del registro, no solo las vigiladas." }, { "zone", "Zona", "Solo las de la zona en la que estás." },
                  { "done", "Hechas", "Las completadas, listas para entregar." }, { "group", "Grupo", "De grupo, mazmorra, banda y JcJ." }, { "daily", "Diarias", "Las diarias." } }

local function MakeTracker(t)
  local f = CreateFrame("Frame", "PathwatchRT_Rastreador" .. t.id, UIParent)
  f.t = t
  f:SetFrameStrata("LOW"); f:SetClampedToScreen(true); f:SetMovable(true); f:SetResizable(true); f:SetMinResize(180, 120); f:SetMaxResize(600, 1000)
  f.bg = UI.Tex(f, "BACKGROUND", C.bg, t.alpha or 0.55); f.bg:SetAllPoints()
  local h = CreateFrame("Button", nil, f)
  h:SetHeight(22); h:SetPoint("TOPLEFT"); h:SetPoint("TOPRIGHT")
  h.bg = UI.Tex(h, "BACKGROUND", C.card, 0.9); h.bg:SetAllPoints()
  h.acc = UI.Tex(h, "BORDER", C.accent, 1); h.acc:SetHeight(1); h.acc:SetPoint("BOTTOMLEFT"); h.acc:SetPoint("BOTTOMRIGHT")
  h.icon = h:CreateTexture(nil, "ARTWORK"); h.icon:SetSize(16, 16); h.icon:SetPoint("LEFT", 4, 0); h.icon:SetTexture(P.MEDIA .. "Logo")
  h.text = UI.Text(h, 11, C.text, "OUTLINE"); h.text:SetPoint("LEFT", h.icon, "RIGHT", 4, 0)
  h.min = UI.Button(h, "-", 18, 18, "flat", function() t.min = not t.min; R:Dirty() end); h.min:SetPoint("RIGHT", -2, 0)
  h:RegisterForClicks("LeftButtonUp", "RightButtonUp"); h:RegisterForDrag("LeftButton")
  h:SetScript("OnDragStart", function() if not t.locked then f:StartMoving() end end)
  h:SetScript("OnDragStop", function() f:StopMovingOrSizing(); local p, _, rp, x, y = f:GetPoint(); t.point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) } end)
  h:SetScript("OnClick", function(_, btn) if btn == "RightButton" then R:TrackerMenu(t) else t.min = not t.min; R:Dirty() end end)
  UI.Tip(h, "Rastreador " .. t.name, "Clic: minimizar · arrastra: mover · clic derecho: menú (contenidos, bloquear, tamaño...).")
  f.head = h
  -- barra de filtros
  f.filters = CreateFrame("Frame", nil, f); f.filters:SetHeight(18); f.filters:SetPoint("TOPLEFT", 0, -24); f.filters:SetPoint("TOPRIGHT", 0, -24)
  f.fb = {}
  local prev
  for _, x in ipairs(FILTERS) do
    local b = UI.Button(f.filters, x[2], 40, 16, "ghost", function() mdb().filter[x[1]] = not mdb().filter[x[1]]; R:Dirty() end)
    UI.SetFont(b.text, 9); UI.Fit(b, 10, 30)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("LEFT", 4, 0) end
    b.key = x[1]; b.tip = { x[2], x[3] }
    f.fb[#f.fb + 1] = b; prev = b
  end
  local sf = UI.Scroll(f)
  sf:SetPoint("TOPLEFT", 4, -44); sf:SetPoint("BOTTOMRIGHT", -8, 4)
  f.sf, f.child = sf, sf.child
  f.lines = {}
  -- asa para cambiar el tamaño
  f.grip = CreateFrame("Button", nil, f); f.grip:SetSize(12, 12); f.grip:SetPoint("BOTTOMRIGHT")
  f.grip.t = f.grip:CreateTexture(nil, "OVERLAY"); f.grip.t:SetAllPoints(); f.grip.t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  f.grip:SetScript("OnMouseDown", function() if not t.locked then f:StartSizing("BOTTOMRIGHT") end end)
  f.grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); t.w, t.h = math.floor(f:GetWidth()), math.floor(f:GetHeight()); R:Dirty() end)
  frames[t.id] = f
  return f
end

function R:Apply(t)
  local f = frames[t.id] or MakeTracker(t)
  f:ClearAllPoints(); f:SetPoint(t.point[1], UIParent, t.point[2], t.point[3], t.point[4])
  f:SetScale(t.scale or 1); f:SetWidth(t.w or 260)
  f.bg:SetAlpha(t.alpha or 0.55)
  f.head.text:SetText(t.name)
  UI.Shown(f.grip, not t.locked)
end

function R:Draw(t)
  local f = frames[t.id]
  if not f then return end
  if Hidden(t) then f:Hide() return end
  local lines = t.min and {} or Build(t)
  local showFilters = not t.min and t.on.quests
  UI.Shown(f.filters, showFilters)
  for _, b in ipairs(f.fb) do b:SetActive(mdb().filter[b.key]) end
  f.sf:ClearAllPoints(); f.sf:SetPoint("TOPLEFT", 4, showFilters and -44 or -26); f.sf:SetPoint("BOTTOMRIGHT", -8, 4)
  local y, w = 0, (t.w or 260) - 16
  for i, e in ipairs(lines) do
    local l = Line(f, i)
    l.e = e
    local size = e.size or (e.head and 12 or 11)
    UI.SetFont(l.left, size, "OUTLINE", nil, true)   -- tamaño propio del rastreador; fuente del Panel
    local x = e.indent or 0
    if e.icon then l.icon:SetTexture(e.icon); l.icon:ClearAllPoints(); l.icon:SetPoint("TOPLEFT", x, -2); l.icon:Show(); x = x + 18 else l.icon:Hide() end
    l.left:ClearAllPoints(); l.left:SetPoint("TOPLEFT", x, -2); l.left:SetWidth(w - x - (e.right and 46 or 4))
    if e.head then l.left:SetTextColor(C.accent[1], C.accent[2], C.accent[3]) elseif e.zone then l.left:SetTextColor(0.75, 0.62, 0.3) else l.left:SetTextColor(1, 1, 1) end
    l.left:SetText(e.text or "")
    l.right:SetText(e.right or "")
    local hgt = math.max(size + 5, l.left:GetStringHeight() + 4)
    if e.value then l.bar:ClearAllPoints(); l.bar:SetPoint("BOTTOMLEFT", x, 0); l.bar:SetPoint("RIGHT", -4, 0); l.bar:SetValue(e.value); l.bar:Show(); hgt = hgt + 5 else l.bar:Hide() end
    if e.head and i > 1 then y = y + 6 end
    l:ClearAllPoints(); l:SetPoint("TOPLEFT", 0, -y); l:SetWidth(w); l:SetHeight(hgt)
    l:Show()
    y = y + hgt
  end
  for i = #lines + 1, #f.lines do f.lines[i]:Hide() end
  f.child:SetWidth(w)
  f.sf:SetContentHeight(y)
  local top = showFilters and 48 or 30
  local want = t.min and 22 or math.min(t.h or 460, top + y + 4)
  if not t.auto and not t.min then want = t.h or 460 end
  f:SetHeight(math.max(22, want))
  f.head.min.text:SetText(t.min and "+" or "-")
  local empty = #lines == 0 and not t.min
  if empty and mdb().hideEmpty and t.locked then f:Hide() else f:Show() end
  if empty and not (mdb().hideEmpty and t.locked) then f:SetHeight(30) end
end

function R:TrackerMenu(t)
  local items = { { text = t.name, title = true } }
  for _, c in ipairs(R.CONTENTS) do items[#items + 1] = { text = c[2], checked = t.on[c[1]], func = function() t.on[c[1]] = not t.on[c[1]]; R:Dirty() end } end
  items[#items + 1] = { text = "Opciones", title = true }
  items[#items + 1] = { text = t.locked and "Desbloquear" or "Bloquear", func = function() t.locked = not t.locked; R:Apply(t); R:Dirty() end }
  items[#items + 1] = { text = "Altura según el contenido", checked = t.auto, func = function() t.auto = not t.auto; R:Dirty() end }
  items[#items + 1] = { text = "Más grande", func = function() t.scale = math.min(1.6, (t.scale or 1) + 0.1); R:Apply(t) end }
  items[#items + 1] = { text = "Más pequeño", func = function() t.scale = math.max(0.6, (t.scale or 1) - 0.1); R:Apply(t) end }
  items[#items + 1] = { text = "Fondo más oscuro", func = function() t.alpha = math.min(1, (t.alpha or 0.55) + 0.15); R:Apply(t) end }
  items[#items + 1] = { text = "Fondo más claro", func = function() t.alpha = math.max(0, (t.alpha or 0.55) - 0.15); R:Apply(t) end }
  items[#items + 1] = { text = "Ajustes...", func = function() P.Hub:Open("rastreador") end }
  UI.Menu():Open(nil, items)
end

function R:Refresh()
  if not P:Active("rastreador") then return end
  for _, t in ipairs(mdb().trackers) do R:Apply(t); R:Draw(t) end
  for id, f in pairs(frames) do
    local found
    for _, t in ipairs(mdb().trackers) do if t.id == id then found = true end end
    if not found then f:Hide() end
  end
  R:ItemBar()
end

-------------------------------------------------------------------------------
-- Rastreador de Blizzard
-------------------------------------------------------------------------------
local hooked
local function HideBlizzard()
  if not WatchFrame or InCombatLockdown() then return end
  if P:Active("rastreador") and mdb().replace then
    WatchFrame:Hide()
    if not hooked then
      hooked = true
      hooksecurefunc(WatchFrame, "Show", function(self) if P:Active("rastreador") and mdb().replace and not InCombatLockdown() then self:Hide() end end)
    end
  elseif not WatchFrame:IsShown() then WatchFrame:Show() end
end

-------------------------------------------------------------------------------
-- Barra de objetos de misión (segura)
-------------------------------------------------------------------------------
local bar
local pendingBar
local function ItemBarFrame()
  if bar then return bar end
  bar = CreateFrame("Frame", "PathwatchRT_ObjetosMision", UIParent)
  bar:SetMovable(true); bar:SetClampedToScreen(true); bar:SetSize(40, 40)
  bar.drag = CreateFrame("Frame", nil, bar); bar.drag:SetHeight(10); bar.drag:SetPoint("BOTTOMLEFT", bar, "TOPLEFT"); bar.drag:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT")
  bar.drag.t = UI.Tex(bar.drag, "BACKGROUND", C.accent, 0.5); bar.drag.t:SetAllPoints()
  bar.drag:EnableMouse(true); bar.drag:RegisterForDrag("LeftButton")
  bar.drag:SetScript("OnDragStart", function() if not InCombatLockdown() then bar:StartMoving() end end)
  bar.drag:SetScript("OnDragStop", function() bar:StopMovingOrSizing(); local p, _, rp, x, y = bar:GetPoint(); mdb().itemPoint = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) } end)
  UI.Tip(bar.drag, "Objetos de misión", "Arrastra para mover. Se bloquea en los ajustes del rastreador.")
  bar.btns = {}
  return bar
end
local function ItemButton(i)
  local b = bar.btns[i]
  if b then return b end
  b = CreateFrame("Button", "PathwatchRT_ObjetoMision" .. i, bar, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyUp")
  b:SetAttribute("type", "item")
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.edge = UI.Border(b, C.line)
  b.count = UI.Text(b, 10, C.text, "OUTLINE"); b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); b.cd:SetAllPoints()
  b:SetScript("OnEnter", function(self) if self.link then GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show() end end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  bar.btns[i] = b
  return b
end
function R:ItemBar()
  local d = mdb()
  if InCombatLockdown() then pendingBar = true return end
  pendingBar = nil
  local f = ItemBarFrame()
  if not (P:Active("rastreador") and d.itemBar) then f:Hide() return end
  local items = {}
  for i = 1, GetNumQuestLogEntries() do
    local _, _, _, _, isHeader = GetQuestLogTitle(i)
    if not isHeader and GetQuestLogSpecialItemInfo then
      local link, tex, charges = GetQuestLogSpecialItemInfo(i)
      if link then items[#items + 1] = { link = link, tex = tex, charges = charges } end
    end
  end
  f:ClearAllPoints(); f:SetPoint(d.itemPoint[1], UIParent, d.itemPoint[2], d.itemPoint[3], d.itemPoint[4])
  local s, cols = d.itemSize or 32, math.max(1, d.itemCols or 1)
  for i, it in ipairs(items) do
    local b = ItemButton(i)
    local id = tonumber(it.link:match("item:(%d+)"))
    b.link, b.id = it.link, id
    b:SetAttribute("item", id and ("item:" .. id) or it.link)
    b.icon:SetTexture(it.tex)
    b.count:SetText((it.charges or 0) > 1 and it.charges or "")
    b:SetSize(s, s)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", ((i - 1) % cols) * (s + 4), -math.floor((i - 1) / cols) * (s + 4))
    b:Show()
  end
  for i = #items + 1, #f.btns do f.btns[i]:Hide() end
  local rows = math.ceil(#items / cols)
  f:SetSize(math.max(s, math.min(#items, cols) * (s + 4) - 4), math.max(s, rows * (s + 4) - 4))
  UI.Shown(f.drag, not d.itemLocked)
  if #items > 0 then f:Show() else f:Hide() end
end
local function ItemCooldowns()
  if not bar or not bar:IsShown() then return end
  for _, b in ipairs(bar.btns) do
    if b:IsShown() and b.id then local st, dur, en = GetItemCooldown(b.id); if st and dur then CooldownFrame_SetTimer(b.cd, st, dur, en) end end
  end
end

-------------------------------------------------------------------------------
-- Flecha (GPS)
-------------------------------------------------------------------------------
local gps
local function Rotate(tex, a)
  local s, c = math.sin(a), math.cos(a)
  local function p(x, y) x, y = x - 0.5, y - 0.5; return 0.5 + x * c - y * s, 0.5 + x * s + y * c end
  local ulx, uly = p(0, 0); local llx, lly = p(0, 1); local urx, ury = p(1, 0); local lrx, lry = p(1, 1)
  tex:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end
local function GPSFrame()
  if gps then return gps end
  gps = CreateFrame("Frame", "PathwatchRT_Flecha", UIParent)
  gps:SetSize(160, 70); gps:SetMovable(true); gps:SetClampedToScreen(true); gps:EnableMouse(true); gps:RegisterForDrag("LeftButton")
  gps:SetScript("OnDragStart", gps.StartMoving)
  gps:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); local p, _, rp, x, y = self:GetPoint(); mdb().gpsPoint = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) } end)
  gps.arrow = gps:CreateTexture(nil, "ARTWORK"); gps.arrow:SetSize(42, 42); gps.arrow:SetPoint("TOP"); gps.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
  gps.arrow:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
  gps.text = UI.Text(gps, 10, C.text, "OUTLINE"); gps.text:SetPoint("TOP", gps.arrow, "BOTTOM", 0, 0); gps.text:SetWidth(200)
  gps:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then mdb().gpsQuest = nil; mdb().gps = false; gps:Hide() end end)
  UI.Tip(gps, "Flecha", "Apunta al objetivo de la misión elegida (clic derecho en una misión del rastreador: «Seguir con la flecha»).", "Arrastra para mover; clic derecho: ocultar.")
  local acc = 0
  gps:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc < 0.05 then return end
    acc = 0
    if not self.target then return end
    if WorldMapFrame and WorldMapFrame:IsShown() then return end
    local px, py = GetPlayerMapPosition("player")
    if not px or (px == 0 and py == 0) then self.text:SetText(self.target.title .. "\n|cff8c99a8sin posición aquí|r"); return end
    local dx, dy = (self.target.x - px) * 1.5, self.target.y - py
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < 0.006 then self.arrow:SetTexCoord(0, 1, 0, 1); self.arrow:SetVertexColor(0.36, 0.86, 0.46); self.text:SetText(self.target.title .. "\n|cff5cdb75¡Has llegado!|r") return end
    self.arrow:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
    local bearing = math.atan2(-dx, -dy)
    Rotate(self.arrow, bearing - (GetPlayerFacing() or 0))
    self.text:SetText(self.target.title)
  end)
  return gps
end

-- Busca la misión a seguir y su punto en el mapa de la zona actual
function R:GPS()
  local d = mdb()
  if not (P:Active("rastreador") and d.gps) then if gps then gps:Hide() end return end
  if WorldMapFrame and WorldMapFrame:IsShown() then return end
  if not QuestPOIGetIconInfo then return end
  SetMapToCurrentZone()
  if QuestPOIUpdateIcons then QuestPOIUpdateIcons() end
  local px, py = GetPlayerMapPosition("player")
  local best
  for i = 1, GetNumQuestLogEntries() do
    local title, _, _, _, isHeader, _, _, _, qid = GetQuestLogTitle(i)
    if not isHeader and qid and (d.gpsQuest == qid or (not d.gpsQuest and d.gpsAuto and IsQuestWatched(i))) then
      local _, x, y = QuestPOIGetIconInfo(qid)
      if x and y then
        local dist = px and ((x - px) * 1.5) ^ 2 + (y - py) ^ 2 or 0
        if not best or d.gpsQuest == qid or dist < best.dist then best = { title = title, x = x, y = y, dist = dist, id = qid } end
        if d.gpsQuest == qid then break end
      end
    end
  end
  local f = GPSFrame()
  f:ClearAllPoints(); f:SetPoint(d.gpsPoint[1], UIParent, d.gpsPoint[2], d.gpsPoint[3], d.gpsPoint[4])
  if best then
    local changed = not f.target or f.target.id ~= best.id
    f.target = best; f:Show()
    if changed and d.tomtom and TomTom and d.gpsQuest == best.id then
      pcall(function()
        if f.tt and TomTom.RemoveWaypoint then TomTom:RemoveWaypoint(f.tt) end
        if TomTom.AddWaypoint then f.tt = TomTom:AddWaypoint(best.x * 100, best.y * 100, best.title) end
      end)
    end
  else f.target = nil; f:Hide() end
end

-------------------------------------------------------------------------------
-- Eventos
-------------------------------------------------------------------------------
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED", "TRACKED_ACHIEVEMENT_UPDATE", "ACHIEVEMENT_EARNED",
                     "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "PLAYER_REGEN_DISABLED", "QUEST_POI_UPDATE", "BAG_UPDATE" }) do
  P:On(e, function() dirty = true end)
end
local critT = 0
P:On("CRITERIA_UPDATE", function() if GetTime() - critT > 1 then critT = GetTime(); dirty = true end end)
P:On("QUEST_ACCEPTED", function(index) local title = index and GetQuestLogTitle(index); if title then newQuests[title] = GetTime() end; dirty = true end)
P:On("PLAYER_ENTERING_WORLD", function()
  local inside = IsInInstance()
  if inside then enteredAt = enteredAt or GetTime() else enteredAt = nil end
  CleanKills(); dirty = true
  P:After(1, HideBlizzard)
end)
P:On("PLAYER_REGEN_ENABLED", function() dirty = true; if pendingBar then R:ItemBar() end; HideBlizzard() end)

function R.enable()
  HideBlizzard()
  R.ticker = R.ticker or P:Every(0.25, function()
    if not P:Active("rastreador") then return end
    if dirty then dirty = false; R:Refresh() end
  end)
  R.slow = R.slow or P:Every(1, function()
    if not P:Active("rastreador") then return end
    -- temporizadores y tiempo dentro de la instancia
    if GetQuestTimers() or (enteredAt and IsInInstance()) then dirty = true end
    ItemCooldowns()
  end)
  R.gpsT = R.gpsT or P:Every(2, function() if P:Active("rastreador") then R:GPS() end end)
  dirty = true
end
function R.disable()
  for _, f in pairs(frames) do f:Hide() end
  if gps then gps:Hide() end
  if bar and not InCombatLockdown() then bar:Hide() end
  if WatchFrame and not InCombatLockdown() then WatchFrame:Show() end
end
P:Slash({ "rastreador", "tracker" }, "[bloquear|desbloquear|centrar|mostrar]  el rastreador de objetivos", function(r)
  r = (r or ""):lower()
  local t = mdb().trackers[1]
  if not t then return end
  if r == "bloquear" then t.locked = true elseif r == "desbloquear" then t.locked = false
  elseif r == "centrar" then for _, x in ipairs(mdb().trackers) do x.point = { "CENTER", "CENTER", 0, 0 } end
  else t.min = not t.min end
  R:Refresh()
end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local page, selT
function R.build(pg)
  page = pg
  local top = UI.Card(pg, "General", "Interface\\Icons\\INV_Misc_Map_01")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(156)
  pg.ctl = {}
  local function toggle(c, x, y, key, label, w, tip)
    local t = UI.Toggle(c, label, tip, function() return mdb()[key] end, function(v) mdb()[key] = v; HideBlizzard(); R:Dirty(); R:ItemBar(); R:GPS() end)
    t:SetPoint("TOPLEFT", x, y); t:SetWidth(w or 260); pg.ctl[#pg.ctl + 1] = t
  end
  toggle(top, 16, -44, "replace", "Ocultar el seguimiento de Blizzard", 300)
  toggle(top, 330, -44, "hideEmpty", "Ocultar si está vacío (bloqueado)", 300)
  toggle(top, 16, -72, "hideCombat", "Ocultar en combate", 300)
  toggle(top, 330, -72, "hideRaid", "Ocultar en bandas", 300)
  toggle(top, 16, -100, "hidePvP", "Ocultar en campos de batalla y arenas", 300)
  toggle(top, 330, -100, "hideDoneCrit", "Logros: ocultar criterios hechos", 300)
  local lb = UI.Label(top, "Misiones nuevas marcadas (minutos)"); lb:SetPoint("TOPLEFT", 16, -128)
  local sl = UI.Slider(top, 140, 0, 60, 5, mdb().newMins, function(v) mdb().newMins = v; R:Dirty() end); sl:SetPoint("TOPLEFT", 240, -124)

  local tr = UI.Card(pg, "Rastreadores", "Interface\\Icons\\INV_Misc_Note_05")
  tr:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12); tr:SetWidth(360); tr:SetPoint("BOTTOM")
  local add = UI.Button(tr, "+ Nuevo", 70, 22, "primary", function()
    UI.Prompt("Nombre del rastreador", "Secundario", function(n)
      if not n or n == "" then return end
      local id = 1
      for _, t in ipairs(mdb().trackers) do id = math.max(id, t.id + 1) end
      table.insert(mdb().trackers, { id = id, name = n, contents = { "quests", "achiev", "instance" }, on = { achiev = true }, point = { "CENTER", "CENTER", 0, 0 }, w = 240, h = 300, locked = false, min = false, scale = 1, alpha = 0.55, auto = true })
      selT = #mdb().trackers; R:Dirty(); R.show(pg)
    end)
  end)
  add:SetPoint("TOPRIGHT", -10, -9)
  pg.tl = UI.List(tr, 34, function(r)
    r.t = UI.Text(r, 12, C.text); r.t:SetPoint("TOPLEFT", 10, -4)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("BOTTOMLEFT", 10, 4); r.s:SetPoint("RIGHT", -10, 0)
    r:SetScript("OnClick", function(self) selT = self.index; R.show(pg) end)
  end, function(r, t, i)
    r.t:SetText(t.name)
    local on = {}
    for _, k in ipairs(t.contents) do if t.on[k] then for _, c in ipairs(R.CONTENTS) do if c[1] == k then on[#on + 1] = c[2] end end end end
    r.s:SetText(#on > 0 and table.concat(on, " · ") or "vacío"); r:SetSelected(i == selT)
  end)
  pg.tl:SetPoint("TOPLEFT", 12, -42); pg.tl:SetPoint("BOTTOMRIGHT", -16, 12)

  local ed = UI.Card(pg, "Contenido y orden")
  ed:SetPoint("TOPLEFT", tr, "TOPRIGHT", 12, 0); ed:SetPoint("RIGHT"); ed:SetHeight(220)
  pg.ed = ed
  pg.cRows = {}
  for i = 1, #R.CONTENTS do
    local row = CreateFrame("Frame", nil, ed); row:SetHeight(28); row:SetPoint("TOPLEFT", 16, -40 - (i - 1) * 32); row:SetPoint("RIGHT", -16, 0)
    row.sw = UI.Switch(row, false, function(on) local t = mdb().trackers[selT or 1]; if t then t.on[row.key] = on; R:Dirty(); R.show(pg) end end); row.sw:SetPoint("LEFT")
    row.t = UI.Text(row, 12, C.text); row.t:SetPoint("LEFT", row.sw, "RIGHT", 10, 0)
    row.up = UI.Button(row, "", 26, 22, "ghost", function()
      local t = mdb().trackers[selT or 1]; if not t or i == 1 then return end
      t.contents[i], t.contents[i - 1] = t.contents[i - 1], t.contents[i]; R:Dirty(); R.show(pg) end)
    row.up:SetIcon("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up", 18, true); row.up:SetPoint("RIGHT", -30, 0)
    row.dn = UI.Button(row, "", 26, 22, "ghost", function()
      local t = mdb().trackers[selT or 1]; if not t or i == #t.contents then return end
      t.contents[i], t.contents[i + 1] = t.contents[i + 1], t.contents[i]; R:Dirty(); R.show(pg) end)
    row.dn:SetIcon("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up", 18, true); row.dn:SetPoint("RIGHT")
    pg.cRows[i] = row
  end
  local eb = UI.ButtonRow(ed, {
    { "Bloquear", "ghost", function() local t = mdb().trackers[selT or 1]; if t then t.locked = not t.locked; R:Refresh(); R.show(pg) end end },
    { "Centrar", "ghost", function() local t = mdb().trackers[selT or 1]; if t then t.point = { "CENTER", "CENTER", 0, 0 }; R:Refresh() end end },
    { "Nombre", "ghost", function() local t = mdb().trackers[selT or 1]; if t then UI.Prompt("Nombre del rastreador", t.name, function(n) if n and n ~= "" then t.name = n; R:Refresh(); R.show(pg) end end) end end },
    { "Borrar", "danger", function()
      if #mdb().trackers <= 1 then P:Print("tiene que quedar al menos un rastreador.") return end
      table.remove(mdb().trackers, selT or 1); selT = 1; R:Refresh(); R.show(pg) end },
  }, 24)
  eb[1]:SetPoint("BOTTOMLEFT", 16, 14)
  pg.lockBtn = eb[1]

  local ex = UI.Card(pg, "Objetos de misión y flecha", "Interface\\Icons\\INV_Misc_Bag_10")
  ex:SetPoint("TOPLEFT", ed, "BOTTOMLEFT", 0, -12); ex:SetPoint("BOTTOMRIGHT")
  toggle(ex, 16, -44, "itemBar", "Barra de objetos de misión", 240)
  toggle(ex, 270, -44, "itemLocked", "Bloquear la barra", 200)
  local l1 = UI.Label(ex, "Tamaño"); l1:SetPoint("TOPLEFT", 16, -76)
  local s1 = UI.Slider(ex, 120, 20, 48, 2, mdb().itemSize, function(v) mdb().itemSize = v; R:ItemBar() end); s1:SetPoint("TOPLEFT", 16, -92)
  local l2 = UI.Label(ex, "Columnas"); l2:SetPoint("TOPLEFT", 170, -76)
  local s2 = UI.Slider(ex, 120, 1, 8, 1, mdb().itemCols, function(v) mdb().itemCols = v; R:ItemBar() end); s2:SetPoint("TOPLEFT", 170, -92)
  toggle(ex, 16, -124, "gps", "Flecha hacia la misión", 240)
  toggle(ex, 270, -124, "gpsAuto", "Sin elegir: la vigilada más cercana", 300)
  toggle(ex, 16, -152, "tomtom", "Poner también el punto en TomTom", 300)
end
function R.show(pg)
  pg = pg or page
  if not pg then return end
  for _, c in ipairs(pg.ctl) do c:Refresh() end
  local list = mdb().trackers
  if not selT or not list[selT] then selT = 1 end
  pg.tl:SetData(list)
  local t = list[selT]
  pg.ed.sub:SetText(t and t.name or "")
  for i, row in ipairs(pg.cRows) do
    local key = t and t.contents[i]
    if key then
      row.key = key
      for _, c in ipairs(R.CONTENTS) do if c[1] == key then row.t:SetText(c[2]) end end
      row.sw:SetChecked(t.on[key]); row:Show()
    else row:Hide() end
  end
  pg.lockBtn.text:SetText(t and t.locked and "Desbloquear" or "Bloquear")
end
function R.status()
  local n = 0
  for i = 1, GetNumQuestWatches() do n = n + 1 end
  return n .. " misiones vigiladas"
end
