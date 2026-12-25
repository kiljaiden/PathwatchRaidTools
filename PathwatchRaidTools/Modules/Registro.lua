--[[ Pathwatch Raid Tools - Modules/Registro.lua
     Registro de bandas (idea de KaderRaidTools, mejorada): crea la banda al entrar, apunta quién entra y sale,
     cada jefe muerto con sus asistentes y el botín con el tipo de tirada; se edita todo a mano,
     se exporta con el formato que quieras y calcula la asistencia de todas las bandas. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

local R = P:Module({
  key = "registro", name = "Registro de bandas", group = "banda", order = 10,
  icon = "Interface\\Icons\\INV_Misc_Book_09",
  desc = "Bandas, jefes, asistentes y botín apuntados solos; edición, exportación y asistencia.",
  owner = { "EternalReapers" },
  defaults = { raids = {}, current = nil, auto = true, minQuality = 4, ignore = {}, exportFmt = "{fecha};{hora};{banda};{jefe};{jugador};{objeto};{id};{tipo};{valor}", tooltip = true },
})
P.Registro = R

R.KINDS = { MS = "Principal", OS = "Secundaria", LIBRE = "Libre", SR = "Reserva", BANCO = "Banco", DE = "Desencantar", GUARDAR = "Guardado", DKP = "Puntos", AUTO = "Directo" }
R.KIND_LIST = { { "MS", "Principal" }, { "OS", "Secundaria" }, { "LIBRE", "Libre" }, { "SR", "Reserva" }, { "BANCO", "Banco" }, { "DE", "Desencantar" }, { "GUARDAR", "Guardado" }, { "DKP", "Puntos" }, { "AUTO", "Directo" } }
-- objetos que nunca se apuntan (emblemas, fragmentos, cristales...)
local IGNORE = { [49426] = true, [47241] = true, [45624] = true, [40753] = true, [40752] = true, [34057] = true, [43102] = true, [45087] = true, [47242] = true, [49908] = true, [50274] = true }

local function db() return P.db.registro end
function R:Current() local d = db(); return d.current and d.raids[d.current] end

-------------------------------------------------------------------------------
-- Bandas
-------------------------------------------------------------------------------
local function ResetTime(zone)
  for i = 1, GetNumSavedInstances() do
    local name, _, reset = GetSavedInstanceInfo(i)
    if name == zone and reset and reset > 0 then return time() + reset end
  end
end

function R:Start(zone, size, heroic)
  local d = db()
  zone = (zone and zone ~= "") and zone or (GetRealZoneText() or "?")
  size = (size and size > 0) and size or (P:InRaid() and (P:GroupSize() > 10 and 25 or 10) or P:GroupSize())
  local raid = { zone = zone, size = size, heroic = heroic, start = time(), reset = ResetTime(zone) or (time() + 6 * 3600), players = {}, bosses = {}, loot = {} }
  table.insert(d.raids, 1, raid)
  d.current = 1
  P:Log("Interface\\Icons\\INV_Misc_Book_09", ("Nueva banda: %s %d%s"):format(zone, size, heroic and " heroica" or ""))
  self:Roster()
  P.Hub:Refresh("registro")
  return raid
end

function R:Check()
  if not P:Active("registro") or not db().auto then return end
  if not P:InRaid() then return end
  local zone, kind, size, heroic = P:InstanceInfo()
  if kind ~= "raid" or not zone then return end
  local cur = self:Current()
  if cur and cur.zone == zone and cur.size == size and (cur.heroic and true or false) == heroic and time() < (cur.reset or 0) then
    cur.reset = ResetTime(zone) or cur.reset
    self:Roster()
    return
  end
  if cur and cur.zone == zone and cur.size == size and time() < (cur.reset or 0) then
    -- solo cambia la dificultad: misma banda
    cur.heroic = heroic
    self:Roster()
    return
  end
  self:Start(zone, size, heroic)
end

function R:Roster()
  local raid = self:Current()
  if not raid or not P:InRaid() then return end
  local now, seen = time(), {}
  P:ForGroup(function(_, name, class)
    seen[name] = true
    local p = raid.players[name]
    if not p then p = { class = class, join = { now }, leave = {} }; raid.players[name] = p
    elseif #p.leave >= #p.join then table.insert(p.join, now) end
  end)
  for name, p in pairs(raid.players) do
    if not seen[name] and #p.join > #p.leave then table.insert(p.leave, now) end
  end
end

local function Attendees()
  local t = {}
  P:ForGroup(function(_, name, _, _, online) t[#t + 1] = name end)
  table.sort(t)
  return t
end

P:Listen("BOSS_KILL", function(name)
  if not P:Active("registro") then return end
  R:Check()
  local raid = R:Current()
  if not raid then return end
  local _, _, _, heroic = P:InstanceInfo()
  table.insert(raid.bosses, { name = name, t = time(), heroic = heroic, players = Attendees() })
  P:Log("Interface\\Icons\\Achievement_Boss_LichKing", ("Jefe muerto: %s"):format(name))
  P.Hub:Refresh("registro")
end)

-------------------------------------------------------------------------------
-- Botín
-------------------------------------------------------------------------------
R.expect = {}   -- [id..":"..ganador] = { kind, value } puesto por el maestro despojador
function R:Expect(itemId, winner, kind, value) self.expect[itemId .. ":" .. winner] = { kind = kind, value = value, t = GetTime() } end

function R:AddLoot(link, winner, kind, value, bossIndex)
  local raid = self:Current()
  if not raid or not link then return end
  local id = tonumber(link:match("item:(%d+)"))
  bossIndex = bossIndex or #raid.bosses
  local e = { link = link, id = id, winner = winner, kind = kind or "AUTO", value = value, boss = bossIndex > 0 and bossIndex or nil, t = time() }
  table.insert(raid.loot, e)
  P:Fire("LOOT_LOGGED", e)
  P.Hub:Refresh("registro")
  return e
end

local function pattern(fmt)
  fmt = fmt:gsub("([%(%)%.%%%+%-%*%?%[%^%$])", "%%%1")
  fmt = fmt:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
  return "^" .. fmt .. "$"
end
local PAT = {}
P:OnLoad(function()
  PAT.other = LOOT_ITEM and pattern(LOOT_ITEM)
  PAT.otherN = LOOT_ITEM_MULTIPLE and pattern(LOOT_ITEM_MULTIPLE)
  PAT.self = LOOT_ITEM_SELF and pattern(LOOT_ITEM_SELF)
  PAT.selfN = LOOT_ITEM_SELF_MULTIPLE and pattern(LOOT_ITEM_SELF_MULTIPLE)
end)

P:On("CHAT_MSG_LOOT", function(msg)
  if not P:Active("registro") then return end
  local raid = R:Current()
  if not raid or not P:InRaid() then return end
  local who, link
  if PAT.otherN then who, link = msg:match(PAT.otherN) end
  if not who and PAT.other then who, link = msg:match(PAT.other) end
  if not who and PAT.selfN then link = msg:match(PAT.selfN); who = link and P.player end
  if not who and PAT.self then link = msg:match(PAT.self); who = link and P.player end
  if not who or not link then return end
  local id = tonumber(link:match("item:(%d+)"))
  if not id or IGNORE[id] or db().ignore[id] then return end
  local _, _, q = GetItemInfo(link)
  if (q or 0) < db().minQuality then return end
  local x = R.expect[id .. ":" .. who]
  R.expect[id .. ":" .. who] = nil
  R:AddLoot(link, who, x and x.kind or "AUTO", x and x.value)
end)

P:On("RAID_ROSTER_UPDATE", function() if P:Active("registro") then R:Check(); R:Roster() end end)
P:On("PLAYER_ENTERING_WORLD", function() P:After(3, function() R:Check() end) end)
P:On("ZONE_CHANGED_NEW_AREA", function() P:After(2, function() R:Check() end) end)

-- Quién ganó este objeto (texto de ayuda de los objetos)
P:OnLogin(function()
  GameTooltip:HookScript("OnTooltipSetItem", function(tt)
    if not P:Active("registro") or not db().tooltip then return end
    local _, link = tt:GetItem()
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then return end
    local n = 0
    for _, raid in ipairs(db().raids) do
      for i = #raid.loot, 1, -1 do
        local e = raid.loot[i]
        if e.id == id then
          if n == 0 then tt:AddLine("Pathwatch: ganado por", C.accent[1], C.accent[2], C.accent[3]) end
          tt:AddDoubleLine("  " .. P:ColorName(e.winner, raid.players[e.winner] and raid.players[e.winner].class), (R.KINDS[e.kind] or e.kind) .. "  " .. date("%d/%m", e.t), 1, 1, 1, 0.6, 0.65, 0.7)
          n = n + 1
          if n >= 3 then return end
        end
      end
    end
  end)
end)

-------------------------------------------------------------------------------
-- Exportar y asistencia
-------------------------------------------------------------------------------
function R:Export(raid, fmt)
  local lines = {}
  for _, e in ipairs(raid.loot) do
    local boss = e.boss and raid.bosses[e.boss]
    local name = GetItemInfo(e.link) or e.link
    local s = fmt:gsub("{(%w+)}", {
      fecha = date("%d/%m/%Y", e.t), hora = date("%H:%M", e.t), banda = raid.zone .. " " .. raid.size .. (raid.heroic and "H" or ""),
      jefe = boss and boss.name or "Limpieza", jugador = e.winner or "", objeto = name, id = tostring(e.id or ""),
      tipo = R.KINDS[e.kind] or e.kind or "", valor = tostring(e.value or ""), enlace = e.link,
    })
    lines[#lines + 1] = s
  end
  return table.concat(lines, "\n")
end

function R:Attendance()
  local total, per = 0, {}
  for _, raid in ipairs(db().raids) do
    for _, b in ipairs(raid.bosses) do
      total = total + 1
      for _, n in ipairs(b.players or {}) do per[n] = (per[n] or 0) + 1 end
    end
  end
  local list = {}
  for n, c in pairs(per) do list[#list + 1] = { name = n, count = c, pct = total > 0 and c / total or 0 } end
  table.sort(list, function(a, b) return a.count > b.count or a.count == b.count and a.name < b.name end)
  return list, total
end

P:Slash({ "registro", "log" }, "abre el registro de bandas", function() P.Hub:Open("registro") end)
P:Slash({ "nuevabanda" }, "empieza una banda nueva en el registro", function()
  local zone, _, size, heroic = P:InstanceInfo()
  R:Start(zone or GetRealZoneText() or "?", size or P:GroupSize(), heroic)
end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local VIEWS = { { "jefes", "Jefes" }, { "asistentes", "Asistentes" }, { "botin", "Botín" }, { "asistencia", "Asistencia global" } }

function R.build(page)
  page.sel, page.view, page.boss = 1, "botin", nil
  -- izquierda: bandas
  local left = UI.Card(page, "Bandas", "Interface\\Icons\\INV_Misc_Book_09")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(290)
  local tools = UI.ButtonRow(left, {
    { "Nueva", "ghost", function() local z, _, s, h = P:InstanceInfo(); R:Start(z or GetRealZoneText() or "?", s or P:GroupSize(), h); page.sel = 1; R.show(page) end, { "Nueva banda", "Empieza una banda nueva aquí." } },
    { "Actual", "ghost", function() db().current = page.sel; R.show(page) end, { "Fijar como actual", "Lo nuevo se apuntará en esta banda (útil si se duplicó)." } },
    { "Borrar", "danger", function()
      local raid = db().raids[page.sel]; if not raid then return end
      UI.Confirm(("¿Borrar la banda %s del %s?"):format(raid.zone, date("%d/%m", raid.start)), function()
        table.remove(db().raids, page.sel)
        local cur = db().current
        if cur == page.sel then db().current = nil elseif cur and cur > page.sel then db().current = cur - 1 end
        page.sel = math.max(1, page.sel - 1); R.show(page)
      end)
    end },
  }, 22)
  tools[1]:SetPoint("TOPLEFT", 12, -40)
  page.raidList = UI.List(left, 42, function(r)
    r.t1 = UI.Text(r, 12, C.text); r.t1:SetPoint("TOPLEFT", 10, -7); r.t1:SetPoint("RIGHT", -10, 0)
    r.t2 = UI.Text(r, 10, C.dim); r.t2:SetPoint("BOTTOMLEFT", 10, 7)
    r.cur = UI.Chip(r, "Actual", C.accent); r.cur:SetPoint("BOTTOMRIGHT", -8, 5)
    r:SetScript("OnClick", function(self) page.sel = self.index; page.boss = nil; R.show(page) end)
  end, function(r, raid, i)
    r.t1:SetText(raid.zone .. "  |cff8c99a8" .. raid.size .. (raid.heroic and " H" or "") .. "|r")
    r.t2:SetText(date("%d/%m/%Y %H:%M", raid.start) .. "  ·  " .. #raid.bosses .. " jefes  ·  " .. #raid.loot .. " objetos")
    UI.Shown(r.cur, db().current == i)
    r:SetSelected(i == page.sel)
  end)
  page.raidList:SetPoint("TOPLEFT", 12, -72); page.raidList:SetPoint("BOTTOMRIGHT", -16, 12)
  page.raidList:SetEmpty("Aún no hay bandas. Entra en una banda o pulsa Nueva.")

  -- derecha
  local right = UI.Card(page)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 0); right:SetPoint("BOTTOMRIGHT")
  page.right = right
  page.tabs = {}
  local prev
  for _, v in ipairs(VIEWS) do
    local b = UI.Button(right, v[2], 90, 26, "ghost", function() page.view = v[1]; R.show(page) end)
    UI.Fit(b, 28, 80)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 14, -14) end
    page.tabs[v[1]] = b; prev = b
  end
  page.actions = CreateFrame("Frame", nil, right); page.actions:SetPoint("TOPRIGHT", -14, -14); page.actions:SetSize(10, 26)
  page.info = UI.Text(right, 10, C.dim); page.info:SetPoint("TOPLEFT", 16, -50); page.info:SetPoint("RIGHT", -16, 0)
  page.list = UI.List(right, 30, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 6, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.c1 = UI.Text(r, 11, C.text); r.c1:SetPoint("LEFT", r.icon, "RIGHT", 8, 0); r.c1:SetWidth(260)
    r.c2 = UI.Text(r, 11, C.text); r.c2:SetPoint("LEFT", r.c1, "RIGHT", 8, 0); r.c2:SetWidth(150)
    r.c3 = UI.Text(r, 10, C.dim); r.c3:SetPoint("LEFT", r.c2, "RIGHT", 8, 0); r.c3:SetWidth(110)
    r.c4 = UI.Text(r, 10, C.dim); r.c4:SetPoint("RIGHT", -10, 0); r.c4:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function(self, btn) if self.click then self.click(self, btn) end end)
    r.onEnter = function(self) if self.link then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show() end end
  end, function(r, d)
    r.icon:SetTexture(d.icon); UI.Shown(r.icon, d.icon ~= nil)
    r.c1:SetText(d[1] or ""); r.c2:SetText(d[2] or ""); r.c3:SetText(d[3] or ""); r.c4:SetText(d[4] or "")
    r.link, r.click = d.link, d.click
    r:SetSelected(d.selected)
  end)
  page.list:SetPoint("TOPLEFT", 14, -72); page.list:SetPoint("BOTTOMRIGHT", -20, 12)
end

local function ActionButtons(page, defs)
  local a = page.actions
  a.btns = a.btns or {}
  for _, b in ipairs(a.btns) do b:Hide() end
  local x = 0
  for i = #defs, 1, -1 do
    local d = defs[i]
    local b = a.btns[i] or UI.Button(a, "", 80, 24, "ghost")
    a.btns[i] = b
    b.text:SetText(d[1]); b:SetStyle(d[2] or "ghost"); b:SetScript("OnClick", d[3]); b.tip = d[4]
    UI.Fit(b, 24, 60)
    b:ClearAllPoints(); b:SetPoint("TOPRIGHT", -x, 0); b:Show()
    x = x + b:GetWidth() + 6
  end
end

function R.show(page)
  local d = db()
  page.raidList:SetData(d.raids)
  for k, b in pairs(page.tabs) do b:SetActive(k == page.view) end
  local raid = d.raids[page.sel]
  local rows = {}
  if page.view == "asistencia" then
    local list, total = R:Attendance()
    page.info:SetText(("%d jefes en %d bandas. Porcentaje de jefes a los que asistió cada uno."):format(total, #d.raids))
    for _, a in ipairs(list) do rows[#rows + 1] = { P:ColorName(a.name), a.count .. " jefes", ("%d%%"):format(a.pct * 100 + 0.5) } end
    ActionButtons(page, {})
    page.list:SetData(rows)
    return
  end
  if not raid then page.info:SetText("Elige una banda."); ActionButtons(page, {}); page.list:SetData({}) return end
  page.info:SetText(("%s %d%s  ·  %s  ·  reinicio %s"):format(raid.zone, raid.size, raid.heroic and " heroica" or "", date("%d/%m/%Y %H:%M", raid.start), date("%d/%m %H:%M", raid.reset or 0)))

  if page.view == "jefes" then
    for i, b in ipairs(raid.bosses) do
      rows[#rows + 1] = { b.name .. (b.heroic and " |cffff6666(H)|r" or ""), #(b.players or {}) .. " asistentes", date("%H:%M", b.t), "",
        icon = "Interface\\Icons\\Achievement_Boss_LichKing", selected = page.boss == i,
        click = function(_, btn)
          if btn == "RightButton" then
            UI.Menu():Open(nil, {
              { text = b.name, title = true },
              { text = "Renombrar", func = function() UI.Prompt("Nombre del jefe:", b.name, function(t) if t ~= "" then b.name = t; R.show(page) end end) end },
              { text = "Cambiar dificultad", func = function() b.heroic = not b.heroic; R.show(page) end },
              { text = "Borrar", color = C.bad, func = function() UI.Confirm("¿Borrar este jefe?", function() table.remove(raid.bosses, i); R.show(page) end) end },
            })
          else page.boss = (page.boss == i) and nil or i; page.view = "botin"; R.show(page) end
        end }
    end
    ActionButtons(page, { { "Añadir jefe", "ghost", function()
      UI.Prompt("Nombre del jefe (vacío = limpieza):", "", function(t)
        table.insert(raid.bosses, { name = t ~= "" and t or "Limpieza", t = time(), heroic = raid.heroic, players = Attendees() }); R.show(page)
      end)
    end } })
  elseif page.view == "asistentes" then
    local boss = page.boss and raid.bosses[page.boss]
    if boss then
      for _, n in ipairs(boss.players or {}) do rows[#rows + 1] = { P:ColorName(n, raid.players[n] and raid.players[n].class), "en " .. boss.name } end
    else
      local names = {}
      for n in pairs(raid.players) do names[#names + 1] = n end
      table.sort(names)
      for _, n in ipairs(names) do
        local p = raid.players[n]
        rows[#rows + 1] = { P:ColorName(n, p.class), "entró " .. date("%H:%M", p.join[1] or raid.start), (#p.leave >= #p.join and #p.leave > 0) and ("salió " .. date("%H:%M", p.leave[#p.leave])) or "en la banda",
          click = function(_, btn)
            if btn == "RightButton" then UI.Confirm("¿Quitar a " .. n .. " de la banda?", function() raid.players[n] = nil; R.show(page) end) end
          end }
      end
    end
    ActionButtons(page, { { "Añadir jugador", "ghost", function()
      UI.Prompt("Nombre del jugador:", "", function(t)
        if t == "" then return end
        raid.players[t] = raid.players[t] or { join = { time() }, leave = {} }
        local boss2 = page.boss and raid.bosses[page.boss]
        if boss2 then table.insert(boss2.players, t) end
        R.show(page)
      end)
    end } })
  else -- botín
    for i, e in ipairs(raid.loot) do
      if not page.boss or e.boss == page.boss then
        local _, _, q, _, _, _, _, _, _, tex = GetItemInfo(e.link)
        local boss = e.boss and raid.bosses[e.boss]
        rows[#rows + 1] = { e.link, P:ColorName(e.winner or "?", raid.players[e.winner or ""] and raid.players[e.winner].class), (R.KINDS[e.kind] or e.kind) .. (e.value and (" · " .. e.value) or ""),
          (boss and boss.name or "Limpieza") .. "  " .. date("%H:%M", e.t),
          icon = tex or "Interface\\Icons\\INV_Misc_QuestionMark", link = e.link,
          click = function(_, btn)
            if btn ~= "RightButton" then return end
            local kinds = {}
            for _, k in ipairs(R.KIND_LIST) do kinds[#kinds + 1] = { text = "Tipo: " .. k[2], checked = e.kind == k[1], func = function() e.kind = k[1]; R.show(page) end } end
            local items = { { text = GetItemInfo(e.link) or "Objeto", title = true },
              { text = "Cambiar ganador", func = function() UI.Prompt("Nombre del ganador:", e.winner, function(t) if t ~= "" then e.winner = t; R.show(page) end end) end },
              { text = "Cambiar valor", func = function() UI.Prompt("Valor de la tirada o puntos:", tostring(e.value or ""), function(t) e.value = tonumber(t) or (t ~= "" and t or nil); R.show(page) end) end } }
            for _, k in ipairs(kinds) do items[#items + 1] = k end
            items[#items + 1] = { text = "No apuntar más este objeto", func = function() if e.id then db().ignore[e.id] = true end end }
            items[#items + 1] = { text = "Borrar", color = C.bad, func = function() table.remove(raid.loot, i); R.show(page) end }
            UI.Menu():Open(nil, items)
          end }
      end
    end
    ActionButtons(page, {
      { "Añadir", "ghost", function()
        UI.Prompt("Objeto (ID o Mayús+clic) y ganador, separados por coma:", "", function(t)
          local item, who = t:match("^(.-)%s*,%s*(.-)$")
          item = item or t
          local id = tonumber(item) or tonumber(item:match("item:(%d+)"))
          local _, link = GetItemInfo(id or item)
          if not link then P:Print("el juego no conoce ese objeto (míralo una vez en un enlace).") return end
          local e = R:AddLoot(link, (who and who ~= "") and who or P.player, "AUTO", nil, page.boss)
          if e and not page.boss then e.boss = nil end
          R.show(page)
        end)
      end, { "Añadir botín a mano", "ID del objeto o enlace, y el ganador." } },
      { "Exportar", "primary", function()
        UI.Prompt("Formato: {fecha} {hora} {banda} {jefe} {jugador} {objeto} {id} {tipo} {valor} {enlace}", db().exportFmt, function(fmt)
          if fmt ~= "" then db().exportFmt = fmt end
          UI.CopyBox("Botín de " .. raid.zone, R:Export(raid, db().exportFmt))
        end)
      end },
    })
    if page.boss then page.info:SetText(page.info:GetText() .. "   |cff40dcc8Filtrado por " .. raid.bosses[page.boss].name .. " (clic en Jefes para quitar)|r") end
  end
  page.list:SetData(rows)
end

function R.status()
  local raid = R:Current()
  if not raid then return "Sin banda activa" end
  return ("%s · %d jefes · %d objetos"):format(raid.zone, #raid.bosses, #raid.loot)
end
