--[[ Pathwatch Raid Tools - Modules/Botin.lua
     Maestro despojador (idea de KaderRaidTools, mejorada): objetos de la ventana de botín o de las bolsas,
     tiradas Principal / Secundaria / Libre / Reserva, cuenta atrás, una tirada por jugador, varios ganadores
     si hay copias, entrega directa o por comercio, guardar / banco / desencantar, reservas importadas,
     lista negra y aviso de cambios de especialización. Todo queda en el Registro de bandas. ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C

local B = P:Module({
  key = "botin", name = "Maestro despojador", group = "botin", order = 10,
  icon = "Interface\\Icons\\INV_Misc_Coin_02",
  desc = "Tiradas con cuenta atrás, reservas, entrega por botín o comercio, guardar, banco y desencantar.",
  owner = { "RaidRollRemix", "EternalReapers" },
  defaults = {
    chan = "RAID_WARNING", countdown = 5, blockLate = true, ascending = false, whisper = true, screenshot = false,
    minQuality = 4, announceWin = true, announceHold = true, announceBank = false, announceDE = false,
    holder = "", banker = "", disenchanter = "", reserves = {}, reserveText = "", banned = {}, autoTrade = true,
  },
})
P.Botin = B

local S = { items = {}, sel = nil, rolls = {}, rolled = {}, kind = nil, open = false, winners = {} }
B.S = S

local function db() return P.db.botin end
-- (3.0.1) Olvida la tirada anterior si no hay una abierta (antes seguía en pantalla con el botín nuevo)
local function ResetRolls(force)
  if S.open and not force then return end
  S.open, S.rolls, S.rolled, S.winners, S.kind, S.rollItem, S.endAt = false, {}, {}, {}, nil, nil, nil
end
B.ResetRolls = ResetRolls
local function link2id(l) return l and tonumber(l:match("item:(%d+)")) end

-------------------------------------------------------------------------------
-- Objetos
-------------------------------------------------------------------------------
local function AddItem(link, slot, count)
  if not link then return end
  for _, it in ipairs(S.items) do
    if it.link == link and it.slot == slot then return end
  end
  local name, _, q, _, _, _, _, _, _, tex = GetItemInfo(link)
  S.items[#S.items + 1] = { link = link, id = link2id(link), slot = slot, count = count or 1, name = name, q = q, tex = tex }
  if not S.sel then S.sel = 1 end
end

function B:LootOpened()
  local method, mlParty, mlRaid = GetLootMethod()
  local isML = method == "master" and ((mlRaid and UnitIsUnit("raid" .. mlRaid, "player")) or (mlParty == 0))
  if not isML then return end
  for i = #S.items, 1, -1 do if S.items[i].slot then table.remove(S.items, i) end end
  -- botín de otro jefe: la tirada anterior ya no vale (si se reabre el mismo cadáver para entregar, se conserva)
  if S.rollItem and S.rollItem.slot then
    local sigue = false
    for slot = 1, GetNumLootItems() do if GetLootSlotLink(slot) == S.rollItem.link then sigue = true end end
    if not sigue then ResetRolls(true) end
  end
  for slot = 1, GetNumLootItems() do
    if LootSlotIsItem(slot) then
      local link = GetLootSlotLink(slot)
      local _, _, qty, q = GetLootSlotInfo(slot)
      if link and (q or 0) >= db().minQuality then AddItem(link, slot, qty) end
    end
  end
  -- la tirada que sigue abierta o pendiente apunta al objeto recién leído
  if S.rollItem and S.rollItem.slot then
    for _, x in ipairs(S.items) do if x.link == S.rollItem.link and x.slot then S.rollItem = x break end end
  end
  if #S.items > 0 then
    S.sel = S.sel and math.min(S.sel, #S.items) or 1
    P.Hub:Open("botin")
  end
end

function B:Current() return S.sel and S.items[S.sel] end

--- Anuncia todo el botín del jefe.
function B:SpamLoot()
  if #S.items == 0 then return end
  P:Say("Botín:", "GROUP")
  local line = ""
  for _, it in ipairs(S.items) do
    local add = it.link .. (it.count > 1 and ("x" .. it.count) or "")
    if #line + #add > 230 then P:Say(line, "GROUP"); line = "" end
    line = line .. add .. " "
  end
  if line ~= "" then P:Say(line, "GROUP") end
end

-------------------------------------------------------------------------------
-- Reservas: «Nombre: objeto, objeto» o «Nombre;id» por línea. Acepta enlaces, ids o nombres.
-------------------------------------------------------------------------------
function B:ParseReserves(text)
  local res = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    local who, rest = line:match("^%s*([^:;,]+)%s*[:;]%s*(.+)$")
    if who then
      who = who:gsub("%s+$", "")
      for piece in (rest .. ","):gmatch("(.-)[,;]") do
        piece = piece:gsub("^%s+", ""):gsub("%s+$", "")
        local id = tonumber(piece) or link2id(piece)
        local key = id or piece:lower()
        if piece ~= "" then
          res[key] = res[key] or {}
          table.insert(res[key], who)
        end
      end
    end
  end
  db().reserves = res
  db().reserveText = text
  return res
end

function B:Reservers(it)
  if not it then return {} end
  local r = db().reserves
  local list = r[it.id] or (it.name and r[it.name:lower()]) or {}
  return list
end

-------------------------------------------------------------------------------
-- Tiradas
-------------------------------------------------------------------------------
B.ROLL_TEXT = {
  MS = "Tirad por PRINCIPAL: %s", OS = "Tirad por SECUNDARIA: %s", LIBRE = "Tirada LIBRE: %s", SR = "Tirad SOLO quien lo reservó: %s",
}

function B:StartRoll(kind)
  local it = self:Current()
  if not it then return end
  S.kind, S.open, S.rolls, S.rolled, S.winners, S.endAt = kind, true, {}, {}, {}, nil
  S.rollItem = it
  if P.Utiles and P.Utiles.NewRound then P.Utiles:NewRound(it.link) end
  local msg = (self.ROLL_TEXT[kind]):format(it.link)
  if it.count > 1 then msg = msg .. (" (ganan las %d más altas)"):format(it.count) end
  if kind == "SR" then
    local rs = self:Reservers(it)
    if #rs > 0 then msg = msg .. "  Reservas: " .. table.concat(rs, ", ") end
  end
  P:Say(msg, db().chan)
  P:Log(it.tex, ("Tirada %s: %s"):format(P.Registro.KINDS[kind] or kind, it.link))
  P.Hub:Refresh("botin")
end

function B:Countdown()
  if not S.open then return end
  local n = db().countdown
  S.endAt = GetTime() + n
  local ch = db().chan
  for i = n, 1, -1 do
    P:After(n - i, function() if S.open and S.endAt then P:Say(("Fin de la tirada en %d"):format(i), ch) end end)
  end
  P:After(n, function()
    if not S.endAt then return end
    P:Say("¡Fin de la tirada!", ch)
    if db().blockLate then S.open = false end
    S.endAt = nil
    B:AutoPick()
    P.Hub:Refresh("botin")
  end)
end

local ROLL_PAT
P:OnLoad(function()
  local f = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
  f = f:gsub("([%(%)%.%%%+%-%*%?%[%^%$])", "%%%1"):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
  ROLL_PAT = "^" .. f .. "$"
end)

P:On("CHAT_MSG_SYSTEM", function(msg)
  if not S.open or not ROLL_PAT then return end
  local who, roll, lo, hi = msg:match(ROLL_PAT)
  roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
  if not who or lo ~= 1 or hi ~= 100 then return end
  if S.rolled[who] then
    if db().whisper and P:InGroup() then SendChatMessage("Pathwatch > Solo cuenta tu primera tirada.", "WHISPER", nil, who) end
    return
  end
  S.rolled[who] = true
  local flags = {}
  local valid = true
  if db().banned[who] then valid = false; flags[#flags + 1] = "lista negra" end
  if S.kind == "SR" then
    local isRes = false
    for _, n in ipairs(B:Reservers(S.rollItem)) do if n:lower() == who:lower() then isRes = true end end
    if not isRes then valid = false; flags[#flags + 1] = "sin reserva" end
  end
  if P.BiS and P:Active("bis") and S.rollItem and S.rollItem.id then
    for _, n in ipairs(P.BiS:WhoWants(S.rollItem.id)) do if n == who then flags[#flags + 1] = "|cff5cdb75BiS|r" end end
  end
  local change = P.Cambios and P.Cambios:Get(who)
  if change then flags[#flags + 1] = "cambio: " .. change end
  table.insert(S.rolls, { name = who, roll = roll, valid = valid, flags = table.concat(flags, ", ") })
  B:Sort()
  P.Hub:Refresh("botin")
end)

function B:Sort()
  local asc = db().ascending
  table.sort(S.rolls, function(a, b)
    if a.valid ~= b.valid then return a.valid end
    if asc then return a.roll < b.roll end
    return a.roll > b.roll
  end)
end

--- Elige solos los ganadores (las N tiradas válidas más altas).
function B:AutoPick()
  S.winners = {}
  local it = S.rollItem
  local n = it and it.count or 1
  for _, r in ipairs(S.rolls) do
    if r.valid and #S.winners < n then S.winners[#S.winners + 1] = r.name end
  end
  -- reserva con un solo reservador: gana él aunque no tire
  if S.kind == "SR" and #S.winners == 0 and it then
    local rs = B:Reservers(it)
    if #rs == 1 then S.winners[1] = rs[1] end
  end
end

function B:ToggleWinner(name)
  for i, n in ipairs(S.winners) do if n == name then table.remove(S.winners, i) return end end
  S.winners[#S.winners + 1] = name
end

-------------------------------------------------------------------------------
-- Entregar
-------------------------------------------------------------------------------
local pendingTrade = {}   -- nombre -> { link }

local function GiveTo(it, name)
  if it.slot and GetNumLootItems() > 0 and GetLootSlotLink(it.slot) == it.link then
    for ci = 1, 40 do
      if GetMasterLootCandidate(ci) == name then
        GiveMasterLoot(it.slot, ci)
        return true
      end
    end
    P:Print("no se puede dar a " .. name .. " (no está en la lista de candidatos).")
    return false
  end
  -- desde las bolsas: comercio
  pendingTrade[name] = pendingTrade[name] or {}
  table.insert(pendingTrade[name], it.link)
  if db().screenshot then P:Print("haz una captura antes de comerciar, por si acaso.") end
  P:Print(("comercia con %s para darle %s (se pondrá solo en la ventana)."):format(name, it.link))
  return true
end

function B:Award(kind, names, value)
  local it = S.rollItem or self:Current()
  if not it then return end
  names = names or S.winners
  if #names == 0 then P:Print("elige un ganador.") return end
  kind = kind or S.kind or "MS"
  local ok = false
  for _, name in ipairs(names) do
    local v = value
    if not v then for _, r in ipairs(S.rolls) do if r.name == name then v = r.roll end end end
    P.Registro:Expect(it.id or 0, name, kind, v)
    if not it.slot then P.Registro:AddLoot(it.link, name, kind, v) end
    if GiveTo(it, name) then ok = true end
  end
  if not ok then return end
  local who = table.concat(names, ", ")
  local d = db()
  if kind == "GUARDAR" then
    if d.announceHold then P:Say(("%s guarda %s para más tarde"):format(who, it.link), d.chan) end
  elseif kind == "BANCO" then
    if d.announceBank then P:Say(("%s guarda %s para el banco"):format(who, it.link), d.chan) end
  elseif kind == "DE" then
    if d.announceDE then P:Say(("%s desencantará %s"):format(who, it.link), d.chan) end
  elseif d.announceWin then
    P:Say(("¡Enhorabuena! %s gana %s"):format(who, it.link), d.chan)
  end
  if d.whisper then
    for _, n in ipairs(names) do
      if n ~= P.player then SendChatMessage(("Pathwatch > Te llevas %s (%s)."):format(it.link, P.Registro.KINDS[kind] or kind), "WHISPER", nil, n) end
    end
  end
  P:Log(it.tex, ("%s » %s (%s)"):format(it.link, who, P.Registro.KINDS[kind] or kind))
  -- quitar copias entregadas
  it.count = it.count - #names
  if it.count <= 0 or it.slot then
    for i, x in ipairs(S.items) do if x == it then table.remove(S.items, i) break end end
    S.sel = #S.items > 0 and math.min(S.sel or 1, #S.items) or nil
  end
  S.open, S.rolls, S.rolled, S.winners, S.kind, S.rollItem, S.endAt = false, {}, {}, {}, nil, nil, nil
  P.Hub:Refresh("botin")
end

--- Entrega rápida a la persona de guardar / banco / desencantar.
function B:AssignTo(kind)
  local d = db()
  local name = (kind == "GUARDAR" and d.holder) or (kind == "BANCO" and d.banker) or (kind == "DE" and d.disenchanter) or ""
  if name == "" then name = P.player end
  S.rollItem = S.rollItem or self:Current()
  self:Award(kind, { name })
end

-- comercio automático
P:On("TRADE_SHOW", function()
  if not db().autoTrade then return end
  local who = UnitName("NPC")
  local list = who and pendingTrade[who]
  if not list or #list == 0 then return end
  local slot = 1
  for _, link in ipairs(list) do
    local done = false
    for bag = 0, 4 do
      for s = 1, GetContainerNumSlots(bag) do
        if not done and GetContainerItemLink(bag, s) == link then
          PickupContainerItem(bag, s)
          ClickTradeButton(slot)
          slot = slot + 1
          done = true
        end
      end
    end
  end
  pendingTrade[who] = nil
end)

P:On("LOOT_OPENED", function() if P:Active("botin") then B:LootOpened() end end)
P:On("LOOT_CLOSED", function()
  for i = #S.items, 1, -1 do if S.items[i].slot then table.remove(S.items, i) end end
  if S.sel and S.sel > #S.items then S.sel = #S.items > 0 and #S.items or nil end
  P.Hub:Refresh("botin")
end)

-- objetos desde las bolsas: Mayús+clic con la casilla con foco, o /prt botin <enlace>
P:Slash({ "botin", "loot" }, "[enlace]  abre el maestro despojador o añade un objeto de tus bolsas", function(r)
  if r and r:find("item:") then for l in r:gmatch("|c%x+|Hitem:.-|h.-|h|r") do AddItem(l) end end
  P.Hub:Open("botin")
end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local VIEWS = { { "tiradas", "Tiradas" }, { "reservas", "Reservas" }, { "opciones", "Opciones" } }

function B.build(page)
  page.view = "tiradas"
  -- objetos
  local left = UI.Card(page, "Objetos", "Interface\\Icons\\INV_Misc_Bag_10_Black")
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(290)
  page.add = UI.Edit(left, 262, 24, "Mayús+clic en un objeto de tus bolsas")
  page.add:SetPoint("TOPLEFT", 14, -42)
  page.add.onChange = function(e)
    local t = e:GetText() or ""
    if t:find("|Hitem:") then for l in t:gmatch("|c%x+|Hitem:.-|h.-|h|r") do AddItem(l) end e:SetText(""); B.show(page) end
  end
  hooksecurefunc("ChatEdit_InsertLink", function(link)
    if page.add:HasFocus() and link then page.add:Insert(link) end
  end)
  page.items = UI.List(left, 40, function(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(30, 30); r.icon:SetPoint("LEFT", 6, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.t = UI.Text(r, 11, C.text); r.t:SetPoint("LEFT", r.icon, "RIGHT", 8, 5); r.t:SetPoint("RIGHT", -8, 0)
    r.s = UI.Text(r, 10, C.dim); r.s:SetPoint("LEFT", r.icon, "RIGHT", 8, -8)
    r.onEnter = function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.data.link); GameTooltip:Show() end
    r:SetScript("OnClick", function(self, btn)
      if btn == "RightButton" then
        UI.Menu():Open(nil, { { text = "Quitar de la lista", func = function()
          if S.items[self.index] == S.rollItem then ResetRolls(true) end
          table.remove(S.items, self.index); S.sel = #S.items > 0 and 1 or nil; B.show(page) end } })
      else
        if S.sel ~= self.index and S.rollItem and S.items[self.index] ~= S.rollItem then ResetRolls() end
        S.sel = self.index; B.show(page)
      end
    end)
  end, function(r, it, i)
    r.icon:SetTexture(it.tex or select(10, GetItemInfo(it.link)) or "Interface\\Icons\\INV_Misc_QuestionMark")
    r.t:SetText(it.link)
    local rs = B:Reservers(it)
    r.s:SetText((it.slot and "ventana de botín" or "bolsas") .. (it.count > 1 and ("  ·  x" .. it.count) or "") .. (#rs > 0 and ("  ·  |cff947aff" .. #rs .. " reservas|r") or ""))
    r:SetSelected(i == S.sel)
  end)
  page.items:SetPoint("TOPLEFT", 14, -74); page.items:SetPoint("BOTTOMRIGHT", -18, 48)
  page.items:SetEmpty("Abre el botín siendo maestro despojador\no añade objetos de tus bolsas.")
  local lb = UI.ButtonRow(left, {
    { "Anunciar botín", "ghost", function() B:SpamLoot() end, { "Anunciar botín", "Manda a la banda todos los objetos de la lista." } },
    { "Vaciar", "ghost", function() wipe(S.items); S.sel = nil; B.show(page) end },
  }, 24)
  lb[1]:SetPoint("BOTTOMLEFT", 14, 14)

  -- objeto elegido
  local hero = UI.Card(page)
  hero:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 0); hero:SetPoint("TOPRIGHT"); hero:SetHeight(128)
  hero.glow = hero:CreateTexture(nil, "BORDER"); hero.glow:SetTexture(P.MEDIA .. "Glow"); hero.glow:SetSize(140, 140); hero.glow:SetPoint("LEFT", -20, 0); hero.glow:SetBlendMode("ADD")
  hero.icon = hero:CreateTexture(nil, "ARTWORK"); hero.icon:SetSize(52, 52); hero.icon:SetPoint("TOPLEFT", 18, -16); hero.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  hero.name = UI.Text(hero, 15, C.text); hero.name:SetPoint("TOPLEFT", hero.icon, "TOPRIGHT", 14, -4); hero.name:SetPoint("RIGHT", -16, 0)
  hero.sub = UI.Text(hero, 10, C.dim); hero.sub:SetPoint("TOPLEFT", hero.name, "BOTTOMLEFT", 0, -6); hero.sub:SetPoint("RIGHT", -16, 0)
  hero.state = UI.Chip(hero, "", C.dim); hero.state:SetPoint("TOPRIGHT", -14, -14)
  local hb = UI.ButtonRow(hero, {
    { "Principal", "primary", function() B:StartRoll("MS") end, { "Tirada por principal (MS)" } },
    { "Secundaria", "ghost", function() B:StartRoll("OS") end, { "Tirada por secundaria (OS)" } },
    { "Libre", "ghost", function() B:StartRoll("LIBRE") end, { "Tirada libre" } },
    { "Reserva", "ghost", function() B:StartRoll("SR") end, { "Tirada de reservas", "Solo cuentan las tiradas de quien lo reservó." } },
    { "Cuenta atrás", "ghost", function() B:Countdown() end, { "Cuenta atrás", "Cierra la tirada al acabar (según Opciones)." } },
    { "Volver a tirar", "ghost", function() if S.kind then B:StartRoll(S.kind) end end },
  }, 26)
  hb[1]:SetPoint("BOTTOMLEFT", 16, 14)
  page.rollBtns = hb
  page.hero = hero

  -- vistas
  local right = UI.Card(page)
  right:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -14); right:SetPoint("BOTTOMRIGHT")
  page.right = right
  page.tabs = {}
  local prev
  for _, v in ipairs(VIEWS) do
    local b = UI.Button(right, v[2], 90, 26, "ghost", function() page.view = v[1]; B.show(page) end)
    UI.Fit(b, 28, 80)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 14, -14) end
    page.tabs[v[1]] = b; prev = b
  end

  -- tiradas
  local vt = CreateFrame("Frame", nil, right); vt:SetPoint("TOPLEFT", 14, -50); vt:SetPoint("BOTTOMRIGHT", -14, 14)
  page.vTiradas = vt
  vt.rolls = UI.List(vt, 28, function(r)
    r.check = r:CreateTexture(nil, "ARTWORK"); r.check:SetTexture(P.MEDIA .. "Circle"); r.check:SetSize(10, 10); r.check:SetPoint("LEFT", 10, 0)
    r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 28, 0); r.n:SetWidth(170)
    r.v = UI.Text(r, 14, C.accent, nil, nil, UI.NUM); r.v:SetPoint("LEFT", r.n, "RIGHT", 6, 0); r.v:SetWidth(50)
    r.f = UI.Text(r, 10, C.warn); r.f:SetPoint("LEFT", r.v, "RIGHT", 6, 0); r.f:SetPoint("RIGHT", -8, 0)
    r:SetScript("OnClick", function(self) B:ToggleWinner(self.data.name); B.show(page) end)
  end, function(r, d)
    local win = false
    for _, n in ipairs(S.winners) do if n == d.name then win = true end end
    r.check:SetVertexColor(win and C.accent[1] or 0.25, win and C.accent[2] or 0.28, win and C.accent[3] or 0.32)
    r.n:SetText(P:ColorName(d.name)); r.v:SetText(d.roll); r.f:SetText(d.flags or "")
    r.n:SetAlpha(d.valid and 1 or 0.45); r.v:SetAlpha(d.valid and 1 or 0.45)
    r:SetSelected(win)
  end)
  vt.rolls:SetPoint("TOPLEFT"); vt.rolls:SetPoint("BOTTOMRIGHT", vt, "BOTTOMRIGHT", -230, 0)
  vt.rolls:SetEmpty("Lanza una tirada: las de /roll 1-100 aparecen aquí.\nClic en una fila para marcar o desmarcar ganador.")
  local side = CreateFrame("Frame", nil, vt); side:SetPoint("TOPRIGHT"); side:SetPoint("BOTTOMRIGHT"); side:SetWidth(210)
  side.l = UI.Label(side, "Entregar"); side.l:SetPoint("TOPLEFT", 0, 0)
  local function sb(text, style, y, fn, tip)
    local b = UI.Button(side, text, 210, 28, style, fn); b:SetPoint("TOPLEFT", 0, y); b.tip = tip; return b
  end
  page.awardBtn = sb("Dar al ganador", "primary", -18, function() B:Award() end, { "Dar al ganador", "Con la ventana de botín abierta lo da directo; si es de tus bolsas, al comerciar." })
  sb("Guardar para luego", "ghost", -52, function() B:AssignTo("GUARDAR") end, { "Guardar", "Lo da a quien guarda (Opciones) para tirarlo más tarde." })
  sb("Banco", "ghost", -86, function() B:AssignTo("BANCO") end, { "Banco", "Lo da al banquero (Opciones)." })
  sb("Desencantar", "ghost", -120, function() B:AssignTo("DE") end, { "Desencantar", "Lo da al desencantador (Opciones)." })
  sb("Dar a...", "ghost", -154, function()
    UI.Prompt("¿A quién se lo das?", "", function(t) if t ~= "" then S.rollItem = S.rollItem or B:Current(); B:Award(S.kind or "AUTO", { t }) end end)
  end)
  side.info = UI.Text(side, 10, C.dim); side.info:SetPoint("TOPLEFT", 0, -196); side.info:SetWidth(210)
  page.side = side

  -- reservas
  local vr = CreateFrame("Frame", nil, right); vr:SetPoint("TOPLEFT", 14, -50); vr:SetPoint("BOTTOMRIGHT", -14, 14)
  page.vReservas = vr
  vr.help = UI.Text(vr, 10, C.dim); vr.help:SetPoint("TOPLEFT"); vr.help:SetPoint("RIGHT")
  vr.help:SetText("Una línea por jugador: |cff40dcc8Nombre: objeto, objeto|r. Vale el ID, el enlace (Mayús+clic) o el nombre exacto del objeto. Puedes pegar la lista de una web de reservas.")
  vr.box = UI.MultiEdit(vr); vr.box:SetPoint("TOPLEFT", 0, -34); vr.box:SetPoint("BOTTOMRIGHT", -250, 36)
  vr.save = UI.Button(vr, "Guardar reservas", 150, 26, "primary", function() B:ParseReserves(vr.box.edit:GetText()); B.show(page) end)
  vr.save:SetPoint("BOTTOMLEFT", 0, 0)
  vr.ann = UI.Button(vr, "Anunciar las de este objeto", 200, 26, "ghost", function()
    local it = B:Current(); if not it then return end
    local rs = B:Reservers(it)
    P:Say(#rs > 0 and ("Reservas de %s: %s"):format(it.link, table.concat(rs, ", ")) or ("Nadie reservó %s"):format(it.link), "GROUP")
  end)
  vr.ann:SetPoint("LEFT", vr.save, "RIGHT", 6, 0)
  vr.sum = UI.Text(vr, 11, C.text); vr.sum:SetPoint("TOPLEFT", vr.box, "TOPRIGHT", 16, 0); vr.sum:SetWidth(230)
  vr.ban = UI.Label(vr, "Lista negra (no cuentan sus tiradas)"); vr.ban:SetPoint("TOPLEFT", vr.box, "TOPRIGHT", 16, -150)
  vr.banEdit = UI.Edit(vr, 230, 24, "Nombres separados por comas"); vr.banEdit:SetPoint("TOPLEFT", vr.ban, "BOTTOMLEFT", 0, -6)
  vr.banEdit.onCommit = function(e)
    wipe(db().banned)
    for n in (e:GetText() .. ","):gmatch("%s*(.-)%s*,") do if n ~= "" then db().banned[n] = true end end
  end

  -- opciones
  local vo = CreateFrame("Frame", nil, right); vo:SetPoint("TOPLEFT", 14, -50); vo:SetPoint("BOTTOMRIGHT", -14, 14)
  page.vOpciones = vo
  local d = db()
  local col1 = CreateFrame("Frame", nil, vo); col1:SetPoint("TOPLEFT"); col1:SetPoint("BOTTOMRIGHT", vo, "BOTTOM", -14, 0)
  local col2 = CreateFrame("Frame", nil, vo); col2:SetPoint("TOPRIGHT"); col2:SetPoint("BOTTOMLEFT", vo, "BOTTOM", 14, 0)
  local function tog(col, title, desc, key)
    local r = UI.Toggle(col, title, desc, function() return d[key] end, function(v) d[key] = v end)
    r:SetPoint("TOPLEFT", 0, -col.y); r:SetPoint("RIGHT"); col.y = col.y + r:GetHeight() + 8
  end
  col1.y, col2.y = 0, 0
  tog(col1, "Cerrar al acabar la cuenta atrás", "Las tiradas que lleguen tarde no cuentan.", "blockLate")
  tog(col1, "Anunciar al ganador", nil, "announceWin")
  tog(col1, "Anunciar lo guardado", nil, "announceHold")
  tog(col1, "Anunciar lo del banco", nil, "announceBank")
  tog(col1, "Anunciar lo que se desencanta", nil, "announceDE")
  tog(col1, "Susurrar a quien se lo lleva", nil, "whisper")
  tog(col1, "Orden ascendente", "Gana la tirada más baja.", "ascending")
  tog(col1, "Poner el objeto solo al comerciar", nil, "autoTrade")
  tog(col1, "Recordar hacer una captura", "Antes de comerciar un objeto.", "screenshot")
  local function lab(col, text) local l = UI.Label(col, text); l:SetPoint("TOPLEFT", 0, -col.y); col.y = col.y + 16; return l end
  lab(col2, "Canal de los anuncios")
  local ch = UI.Choice(col2, 220, { { "RAID_WARNING", "Aviso de banda" }, { "GROUP", "Banda o grupo" }, { "SELF", "Solo a mí" } }, function() return d.chan end, function(v) d.chan = v end)
  ch:SetPoint("TOPLEFT", 0, -col2.y); col2.y = col2.y + 36
  lab(col2, "Segundos de la cuenta atrás")
  local sl = UI.Slider(col2, 180, 3, 15, 1, d.countdown, function(v) d.countdown = v end)
  sl:SetPoint("TOPLEFT", 0, -col2.y); col2.y = col2.y + 34
  lab(col2, "Calidad mínima de la ventana de botín")
  local qc = UI.Choice(col2, 220, { { 2, "|cff1eff00Poco común|r" }, { 3, "|cff0070ddRaro|r" }, { 4, "|cffa335eeÉpico|r" }, { 5, "|cffff8000Legendario|r" } }, function() return d.minQuality end, function(v) d.minQuality = v end)
  qc:SetPoint("TOPLEFT", 0, -col2.y); col2.y = col2.y + 40
  local function name(col, label, key)
    local e = UI.Field(col, label, 220, "vacío = tú")
    col.y = col.y + 16
    e:SetPoint("TOPLEFT", 0, -col.y); col.y = col.y + 34
    e:SetText(d[key] or "")
    e.onCommit = function(x) d[key] = (x:GetText() or ""):gsub("%s", "") end
  end
  name(col2, "Quien guarda", "holder")
  name(col2, "Banquero", "banker")
  name(col2, "Desencantador", "disenchanter")
end

function B.show(page)
  for k, b in pairs(page.tabs) do b:SetActive(k == page.view) end
  UI.Shown(page.vTiradas, page.view == "tiradas"); UI.Shown(page.vReservas, page.view == "reservas"); UI.Shown(page.vOpciones, page.view == "opciones")
  page.items:SetData(S.items)
  local it = B:Current()
  local hero = page.hero
  if it then
    hero.icon:SetTexture(it.tex or select(10, GetItemInfo(it.link)) or "Interface\\Icons\\INV_Misc_QuestionMark")
    hero.name:SetText(it.link .. (it.count > 1 and ("  x" .. it.count) or ""))
    local rs = B:Reservers(it)
    local bis = (P.BiS and P:Active("bis") and it.id) and P.BiS:WhoWants(it.id) or {}
    hero.sub:SetText((it.slot and "En la ventana de botín" or "En tus bolsas: se entrega comerciando") .. (#rs > 0 and ("   ·   Reservas: |cff947aff" .. table.concat(rs, ", ") .. "|r") or "")
      .. (#bis > 0 and ("   ·   BiS de: |cff5cdb75" .. table.concat(bis, ", ") .. "|r") or ""))
    local r, g, b = GetItemQualityColor(it.q or 4)
    hero.glow:SetVertexColor(r, g, b, 0.35); hero.glow:Show()
  else
    hero.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    hero.name:SetText("|cff8c99a8Ningún objeto elegido|r"); hero.sub:SetText("Abre el botín de un jefe siendo maestro despojador, o Mayús+clic en un objeto de tus bolsas.")
    hero.glow:Hide()
  end
  for _, b in ipairs(page.rollBtns) do UI.Enabled(b, it ~= nil) end
  if S.open then hero.state:Set(S.endAt and ("Cerrando en " .. math.max(0, math.ceil(S.endAt - GetTime()))) or ("Tirada abierta: " .. (P.Registro.KINDS[S.kind] or "")), C.good)
  elseif #S.rolls > 0 then hero.state:Set("Tirada cerrada", C.warn)
  else hero.state:Set("Sin tirada", C.dim) end
  page.vTiradas.rolls:SetData(S.rolls)
  page.side.info:SetText(#S.winners > 0 and ("Ganador: |cff40dcc8" .. table.concat(S.winners, ", ") .. "|r") or "Sin ganador elegido.")
  local vr = page.vReservas
  if not vr.box.edit:HasFocus() then vr.box.edit:SetText(db().reserveText or "") end
  local n, items = 0, 0
  for _, list in pairs(db().reserves) do items = items + 1; n = n + #list end
  vr.sum:SetText(("%d reservas en %d objetos."):format(n, items))
  local bans = {}
  for nm in pairs(db().banned) do bans[#bans + 1] = nm end
  if not vr.banEdit:HasFocus() then vr.banEdit:SetText(table.concat(bans, ", ")) end
end

function B.status()
  if S.open then return "Tirada abierta" end
  if #S.items > 0 then return #S.items .. " objetos por repartir" end
  return "Sin objetos"
end

P:OnLogin(function()
  P:Every(0.5, function() if S.endAt and P.Hub.cur == "botin" and P.Hub:IsShown() then local p = P.Hub.pages.botin; if p then B.show(p) end end end)
end)
