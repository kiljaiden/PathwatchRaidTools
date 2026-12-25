--[[ Pathwatch Raid Tools - Modules/Comercios.lua
     Historial de comercios (idea de «Trades» de Nova Raid Companion, código propio): cada comercio que se cierra
     queda apuntado con la hora, la zona, con quién, el oro dado y recibido y los objetos de cada lado.
     Al terminar, una línea en el chat con lo que ha cambiado de manos. Filtro por nombre u objeto, solo los de la
     banda de hoy y exportación a texto (útil para repartir el oro de una banda de pago o comprobar un botín). ]]
local _, ns = ...
local P = ns.P
local UI = P.UI
local C = UI.C
local U = P.Util

local T = P:Module({
  key = "comercios", name = "Historial de comercios", group = "banda", order = 50,
  icon = "Interface\\Icons\\INV_Misc_Coin_02",
  desc = "Cada comercio apuntado: con quién, el oro y los objetos de cada lado. Filtro y exportación.",
  defaults = { list = {}, keep = 500, chat = true, onlyRaidChat = false, filter = "" },
})
local function mdb() return P.db.comercios end

-------------------------------------------------------------------------------
-- Captura
-------------------------------------------------------------------------------
local cur
local function Snapshot()
  if not cur then return end
  cur.give, cur.get = {}, {}
  for i = 1, 6 do
    local l = GetTradePlayerItemLink(i); if l then local _, _, n = GetTradePlayerItemInfo(i); cur.give[#cur.give + 1] = { l, n or 1 } end
    local t = GetTradeTargetItemLink(i); if t then local _, _, n = GetTradeTargetItemInfo(i); cur.get[#cur.get + 1] = { t, n or 1 } end
  end
  cur.moneyOut, cur.moneyIn = GetPlayerTradeMoney() or 0, GetTargetTradeMoney() or 0
end
P:On("TRADE_SHOW", function()
  cur = { who = UnitName("NPC") or "?", zone = GetRealZoneText() or "", t = time() }
  local u = P:UnitByName(cur.who); cur.class = u and select(2, UnitClass(u))
  cur.raid = P.Registro and P.Registro.Current and P.Registro:Current() and P.Registro:Current().zone or nil
end)
for _, e in ipairs({ "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE" }) do P:On(e, Snapshot) end

local function MoneyText(c) return U.Money(c) end
local function Items(list) local t = {}; for _, x in ipairs(list or {}) do t[#t + 1] = x[1] .. (x[2] > 1 and ("x" .. x[2]) or "") end; return table.concat(t, ", ") end
local function Done()
  local c = cur; cur = nil
  if not c or not P:Active("comercios") then return end
  if #c.give == 0 and #c.get == 0 and c.moneyOut == 0 and c.moneyIn == 0 then return end
  table.insert(mdb().list, 1, c)
  while #mdb().list > (mdb().keep or 500) do table.remove(mdb().list) end
  if mdb().chat and (not mdb().onlyRaidChat or P:InRaid()) then
    local parts = {}
    if c.moneyOut > 0 then parts[#parts + 1] = "das " .. MoneyText(c.moneyOut) end
    if c.moneyIn > 0 then parts[#parts + 1] = "recibes " .. MoneyText(c.moneyIn) end
    if #c.give > 0 then parts[#parts + 1] = "das " .. Items(c.give) end
    if #c.get > 0 then parts[#parts + 1] = "recibes " .. Items(c.get) end
    P:Print(("comercio con %s: %s."):format(P:ColorName(c.who, c.class), table.concat(parts, "; ")))
  end
  P:Fire("TRADES")
end
P:On("UI_INFO_MESSAGE", function(msg) if msg == ERR_TRADE_COMPLETE then Done() end end)
P:On("UI_ERROR_MESSAGE", function(msg) if msg == ERR_TRADE_CANCELLED or msg == ERR_TRADE_BAG_FULL or msg == ERR_TRADE_TARGET_BAG_FULL then cur = nil end end)
P:On("TRADE_CLOSED", function() P:After(1, function() cur = nil end) end)

-------------------------------------------------------------------------------
-- Consulta y exportación
-------------------------------------------------------------------------------
local function Match(c, f)
  if f == "" then return true end
  f = f:lower()
  if (c.who or ""):lower():find(f, 1, true) or (c.zone or ""):lower():find(f, 1, true) then return true end
  for _, side in ipairs({ c.give or {}, c.get or {} }) do
    for _, x in ipairs(side) do local n = x[1]:match("%[(.-)%]"); if n and n:lower():find(f, 1, true) then return true end end
  end
end
function T:Filtered(f, today)
  local out = {}
  local day = date("%Y%m%d")
  for _, c in ipairs(mdb().list) do
    if Match(c, f or "") and (not today or date("%Y%m%d", c.t) == day) then out[#out + 1] = c end
  end
  return out
end
function T:Export(list)
  local lines = { "fecha;hora;zona;jugador;oro dado;oro recibido;objetos dados;objetos recibidos" }
  local function names(side) local t = {}; for _, x in ipairs(side or {}) do t[#t + 1] = (x[1]:match("%[(.-)%]") or "?") .. (x[2] > 1 and (" x" .. x[2]) or "") end; return table.concat(t, ", ") end
  for _, c in ipairs(list) do
    lines[#lines + 1] = table.concat({ date("%d/%m/%Y", c.t), date("%H:%M", c.t), c.zone or "", c.who or "",
      ("%.2f"):format((c.moneyOut or 0) / 10000), ("%.2f"):format((c.moneyIn or 0) / 10000), names(c.give), names(c.get) }, ";")
  end
  return table.concat(lines, "\n")
end
P:Slash({ "comercios", "trades" }, "abre el historial de comercios", function() P.Hub:Open("comercios") end)

-------------------------------------------------------------------------------
-- Página
-------------------------------------------------------------------------------
local page, today
function T.build(pg)
  page = pg
  local top = UI.Card(pg, "Historial de comercios", "Interface\\Icons\\INV_Misc_Coin_02")
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(120)
  pg.sum = top.sub
  local f = UI.Field(top, "Buscar (nombre, zona u objeto)", 260, ""); f:SetPoint("TOPLEFT", 16, -60)
  f:SetScript("OnTextChanged", function(e) mdb().filter = e:GetText(); T.show(pg) end)
  pg.filter = f
  local b = UI.ButtonRow(top, {
    { "Solo hoy", "ghost", function() today = not today; T.show(pg) end },
    { "Exportar", "ghost", function() UI.CopyBox("Comercios (para una hoja de cálculo)", T:Export(T:Filtered(mdb().filter, today))) end },
    { "Borrar todo", "danger", function() UI.Confirm("¿Borrar todo el historial de comercios?", function() wipe(mdb().list); T.show(pg) end) end },
  }, 24)
  b[1]:SetPoint("LEFT", f, "RIGHT", 12, 0)
  pg.todayBtn = b[1]
  local t1 = UI.Toggle(top, "Resumen en el chat", nil, function() return mdb().chat end, function(v) mdb().chat = v end)
  t1:SetPoint("TOPLEFT", 16, -90); t1:SetWidth(220)
  local t2 = UI.Toggle(top, "Solo en banda", nil, function() return mdb().onlyRaidChat end, function(v) mdb().onlyRaidChat = v end)
  t2:SetPoint("TOPLEFT", 260, -90); t2:SetWidth(200)
  pg.toggles = { t1, t2 }
  local card = UI.Card(pg)
  card:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12); card:SetPoint("BOTTOMRIGHT")
  pg.list = UI.List(card, 46, function(r)
    r.who = UI.Text(r, 12, C.text); r.who:SetPoint("TOPLEFT", 10, -6); r.who:SetWidth(180)
    r.when = UI.Text(r, 10, C.dim); r.when:SetPoint("BOTTOMLEFT", 10, 6); r.when:SetWidth(180)
    r.give = UI.Text(r, 11, C.text); r.give:SetPoint("TOPLEFT", 200, -6); r.give:SetPoint("RIGHT", -10, 0)
    r.get = UI.Text(r, 11, C.text); r.get:SetPoint("BOTTOMLEFT", 200, 6); r.get:SetPoint("RIGHT", -10, 0)
    r.onEnter = function(self)
      local c = self.data; if not c then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Comercio con " .. c.who, C.accent[1], C.accent[2], C.accent[3])
      GameTooltip:AddLine(date("%d/%m/%Y %H:%M", c.t) .. " · " .. (c.zone or ""), 0.7, 0.7, 0.7)
      if c.moneyOut > 0 or #c.give > 0 then GameTooltip:AddLine("Das:", 1, 0.5, 0.5) end
      if c.moneyOut > 0 then GameTooltip:AddLine("  " .. MoneyText(c.moneyOut), 1, 1, 1) end
      for _, x in ipairs(c.give) do GameTooltip:AddLine("  " .. x[1] .. (x[2] > 1 and (" x" .. x[2]) or "")) end
      if c.moneyIn > 0 or #c.get > 0 then GameTooltip:AddLine("Recibes:", 0.4, 1, 0.5) end
      if c.moneyIn > 0 then GameTooltip:AddLine("  " .. MoneyText(c.moneyIn), 1, 1, 1) end
      for _, x in ipairs(c.get) do GameTooltip:AddLine("  " .. x[1] .. (x[2] > 1 and (" x" .. x[2]) or "")) end
      GameTooltip:Show()
    end
  end, function(r, c)
    r.who:SetText(P:ColorName(c.who, c.class))
    r.when:SetText(date("%d/%m %H:%M", c.t) .. " · " .. (c.zone or ""))
    local g = {}
    if c.moneyOut > 0 then g[#g + 1] = MoneyText(c.moneyOut) end
    if #c.give > 0 then g[#g + 1] = Items(c.give) end
    local h = {}
    if c.moneyIn > 0 then h[#h + 1] = MoneyText(c.moneyIn) end
    if #c.get > 0 then h[#h + 1] = Items(c.get) end
    r.give:SetText(#g > 0 and ("|cffff8080Das|r  " .. table.concat(g, " · ")) or "|cff5c6670No das nada|r")
    r.get:SetText(#h > 0 and ("|cff66ff88Recibes|r  " .. table.concat(h, " · ")) or "|cff5c6670No recibes nada|r")
  end)
  pg.list:SetPoint("TOPLEFT", 12, -12); pg.list:SetPoint("BOTTOMRIGHT", -16, 12)
  pg.list:SetEmpty("Ningún comercio apuntado todavía.")
end
function T.show(pg)
  pg = pg or page
  if not pg then return end
  if pg.filter:GetText() ~= (mdb().filter or "") then pg.filter:SetText(mdb().filter or "") end
  pg.todayBtn:SetActive(today)
  for _, t in ipairs(pg.toggles) do t:Refresh() end
  local list = T:Filtered(mdb().filter, today)
  pg.list:SetData(list)
  local inG, outG = 0, 0
  for _, c in ipairs(list) do inG = inG + (c.moneyIn or 0); outG = outG + (c.moneyOut or 0) end
  pg.sum:SetText(("%d comercios · recibido %s · dado %s"):format(#list, MoneyText(inG), MoneyText(outG)))
end
P:Listen("TRADES", function() if page and page:IsVisible() then T.show(page) end end)
function T.status() return #mdb().list .. " comercios" end
