--[[ Wargames Raid Tools - Modules/Bendiciones.lua
     Asignación de bendiciones y auras (la idea de PallyPower, con código propio):
       * Rejilla paladín × clase con la bendición mayor de cada uno, y el aura de cada paladín.
       * «Repartir solas»: reparte según cuántos paladines haya (Reyes, Poderío o Sabiduría según la clase, Salvaguardia).
       * El líder o un paladín la comparte con la banda.
       * Si eres paladín: ventanita con tus clases, cuántos no la tienen y un clic para lanzar la bendición mayor.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = WRT.UI
local C = UI.C

local B = {}
WRT.Bendiciones = B
local function db() return WRT.db.bendiciones end

local CLASSES = { "WARRIOR", "ROGUE", "PRIEST", "DRUID", "PALADIN", "HUNTER", "MAGE", "WARLOCK", "SHAMAN", "DEATHKNIGHT" }
local CASTER = { PRIEST = true, MAGE = true, WARLOCK = true }
local MELEE = { WARRIOR = true, ROGUE = true, DEATHKNIGHT = true, HUNTER = true }
-- key, mayor, menor
local BLESS = {
  { "kings", 25898, 20217, "Reyes" }, { "might", 48934, 48932, "Poderío" }, { "wisdom", 48938, 48936, "Sabiduría" }, { "sanc", 25899, 20911, "Salvaguardia" },
}
local AURAS = { { "dev", 48942, "Devoción" }, { "ret", 54043, "Reprensión" }, { "conc", 19746, "Concentración" }, { "shadow", 48943, "Sombras" },
                { "frost", 48945, "Escarcha" }, { "fire", 48947, "Fuego" }, { "crus", 32223, "Cruzado" } }
local BK, AK = {}, {}
for _, b in ipairs(BLESS) do BK[b[1]] = b end
for _, a in ipairs(AURAS) do AK[a[1]] = a end
local function Icon(id) return select(3, GetSpellInfo(id)) or "Interface\\Icons\\INV_Misc_QuestionMark" end
local function Name(id) return GetSpellInfo(id) end

local function Paladins()
  local t = {}
  for _, u in ipairs(WRT:GroupUnits()) do
    local _, cl = UnitClass(u)
    if cl == "PALADIN" then t[#t + 1] = UnitName(u) end
  end
  if #t == 0 and select(2, UnitClass("player")) == "PALADIN" then t[1] = UnitName("player") end
  table.sort(t)
  return t
end

function B:Auto()
  local pals = Paladins()
  if #pals == 0 then return WRT:Print("no hay paladines en el grupo.") end
  local d = db()
  wipe(d.assign)
  -- orden de prioridad por clase
  local order = {}
  for _, cl in ipairs(CLASSES) do
    local p = { "kings" }
    p[#p + 1] = CASTER[cl] and "wisdom" or (MELEE[cl] and "might" or "wisdom")
    if cl == "PALADIN" or cl == "DRUID" or cl == "SHAMAN" then p[2] = "wisdom"; p[3] = "might" end
    p[#p + 1] = "sanc"
    if not p[3] then p[3] = CASTER[cl] and "might" or "wisdom" end
    order[cl] = p
  end
  for i, pal in ipairs(pals) do
    d.assign[pal] = {}
    for _, cl in ipairs(CLASSES) do d.assign[pal][cl] = order[cl][i] end
  end
  local aorder = { "dev", "ret", "conc", "crus", "shadow", "frost", "fire" }
  for i, pal in ipairs(pals) do d.auras[pal] = aorder[i] end
  if B.page then B.page:Fill() end
  B:Apply()
end

-- compartir: pal=CLASS:key,CLASS:key|aura;pal=...
function B:Share()
  local parts = {}
  for pal, t in pairs(db().assign) do
    local l = {}
    for cl, k in pairs(t) do l[#l + 1] = cl .. ":" .. k end
    parts[#parts + 1] = pal .. "=" .. table.concat(l, ",") .. "|" .. (db().auras[pal] or "")
  end
  if WRT:Send("PB", table.concat(parts, ";")) then WRT:Print("bendiciones enviadas a la banda.") end
end
WRT.comm.PB = function(data, sender)
  sender = sender:match("^[^%-]+")
  local _, cl = UnitClass(sender)
  if not (WRT:IsPromoted(sender) or cl == "PALADIN") then return end
  local d = db()
  wipe(d.assign)
  for pal, list, aura in data:gmatch("([^=;]+)=([^|]*)|([^;]*)") do
    d.assign[pal] = {}
    for c, k in list:gmatch("([%u]+):(%a+)") do d.assign[pal][c] = k end
    d.auras[pal] = aura ~= "" and aura or nil
  end
  WRT:Print(sender .. " ha compartido las bendiciones.")
  if B.page and B.page:IsVisible() then B.page:Fill() end
  B:Apply()
end

-------------------------------------------------------------------------------
-- Ventanita del paladín (botones seguros: clic = bendición mayor sobre esa clase)
-------------------------------------------------------------------------------
local frame
local function UnitOfClass(cl)
  for _, u in ipairs(WRT:GroupUnits()) do
    local _, c = UnitClass(u)
    if c == cl and UnitIsConnected(u) and not UnitIsDeadOrGhost(u) then return u end
  end
end
local function Missing(cl, key)
  local b = BK[key]
  if not b then return 0, 0 end
  local big, small = Name(b[2]), Name(b[3])
  local miss, tot = 0, 0
  for _, u in ipairs(WRT:GroupUnits()) do
    local _, c = UnitClass(u)
    if c == cl then
      tot = tot + 1
      if not (UnitAura(u, big or "") or UnitAura(u, small or "")) then miss = miss + 1 end
    end
  end
  return miss, tot
end

function B:Apply()
  local d = db()
  if WRT.off.bendiciones then if frame and not InCombatLockdown() then frame:Hide() end return end
  local me = UnitName("player")
  local isPal = select(2, UnitClass("player")) == "PALADIN"
  if not isPal or not d.window then if frame and not InCombatLockdown() then frame:Hide() end return end
  if InCombatLockdown() then self.pendingApply = true return end
  if not frame then
    frame = CreateFrame("Frame", "WargamesRTBless", UIParent)
    frame:SetSize(190, 30); frame:SetClampedToScreen(true); frame:SetMovable(true); frame:EnableMouse(true)
    frame.bg = UI.Tex(frame, "BACKGROUND", C.bg, 0.8); frame.bg:SetAllPoints(); frame.edge = UI.Border(frame, C.edge)
    frame.h = UI.Text(frame, 11, C.gold, nil, "OUTLINE"); frame.h:SetPoint("TOPLEFT", 6, -5)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(s) if not d.locked then s:StartMoving() end end)
    frame:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); local p, _, rp, x, y = s:GetPoint(); d.point = { p, rp, x, y } end)
    frame.btns = {}
    frame:SetScript("OnUpdate", function(s, el)
      s.t = (s.t or 0) + el
      if s.t < 1 then return end
      s.t = 0
      for _, b in ipairs(s.btns) do
        if b:IsShown() and b.cl then
          local m, t = Missing(b.cl, b.key)
          b.n:SetText(t == 0 and "|cff888888-|r" or (m > 0 and ("|cffff5555" .. m .. "/" .. t .. "|r") or "|cff55ff55OK|r"))
        end
      end
    end)
  end
  local p = d.point
  frame:ClearAllPoints(); frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  local mine = d.assign[me] or {}
  local aura = d.auras[me]
  frame.h:SetText("Tus bendiciones" .. (aura and AK[aura] and (" · aura: " .. AK[aura][3]) or ""))
  local i = 0
  for _, cl in ipairs(CLASSES) do
    local key = mine[cl]
    local unit = key and UnitOfClass(cl)
    if key and BK[key] then
      i = i + 1
      local b = frame.btns[i]
      if not b then
        b = CreateFrame("Button", "WargamesRTBless" .. i, frame, "SecureActionButtonTemplate")
        b:SetSize(180, 20)
        b.bg = UI.Tex(b, "BACKGROUND", C.row, 0.9); b.bg:SetAllPoints()
        b.ic = b:CreateTexture(nil, "ARTWORK"); b.ic:SetSize(18, 18); b.ic:SetPoint("LEFT", 1, 0); b.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        b.t = UI.Text(b, 11, C.text, nil, "OUTLINE"); b.t:SetPoint("LEFT", b.ic, "RIGHT", 5, 0)
        b.n = UI.Text(b, 11, C.text, nil, "OUTLINE"); b.n:SetPoint("RIGHT", -4, 0)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        frame.btns[i] = b
      end
      b.cl, b.key = cl, key
      b.ic:SetTexture(Icon(BK[key][2]))
      local cc = RAID_CLASS_COLORS[cl]
      b.t:SetText((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cl] or cl) .. ": " .. BK[key][4])
      if cc then b.t:SetTextColor(cc.r, cc.g, cc.b) end
      b:SetAttribute("type", "spell")
      b:SetAttribute("spell", Name(BK[key][2]))
      b:SetAttribute("unit", unit or "none")
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", 5, -20 - (i - 1) * 21)
      b:Show()
    end
  end
  for k = i + 1, #frame.btns do frame.btns[k]:Hide() end
  frame:SetHeight(26 + math.max(1, i) * 21)
  UI.Shown(frame, i > 0 and (GetNumRaidMembers() + GetNumPartyMembers() > 0 or not d.onlyGroup))
end
WRT:On("PLAYER_REGEN_ENABLED", function() if B.pendingApply then B.pendingApply = nil; B:Apply() end end)
WRT:On("RAID_ROSTER_UPDATE", function() if WRT.db then B:Apply() end end)
WRT:On("PARTY_MEMBERS_CHANGED", function() if WRT.db then B:Apply() end end)
WRT:On("PLAYER_LOGIN", function() B:Apply() end)

-- (3.0.0) entra en «Mover todo» y «Recolocar ventanitas» de Pathwatch
ns.P:OnLogin(function()
  ns.P.panels.wg_bendiciones = { d = db(), ResetPos = function() db().point = { "RIGHT", "RIGHT", -240, 60 }; B:Apply() end }
end)
WRT:OnLoad(function()
  WRT.db.bendiciones = WRT.db.bendiciones or {}
  local d = WRT.db.bendiciones
  local DEF = { assign = {}, auras = {}, window = true, onlyGroup = true, point = { "RIGHT", "RIGHT", -240, 60 } }
  for k, v in pairs(DEF) do if d[k] == nil then d[k] = v end end
end)

-------------------------------------------------------------------------------
-- Página (pestaña Banda)
-------------------------------------------------------------------------------
local function Build(p)
  B.page = p
  local d = db()
  local top = UI.Box(p, "Bendiciones y auras", "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings")
  top:SetPoint("TOPLEFT"); top:SetPoint("RIGHT", -6, 0); top:SetHeight(76)
  UI.Button(top, "Repartir solas", 130, 26, "gold", function() B:Auto() end):SetPoint("TOPLEFT", 14, -38)
  UI.Button(top, "Compartir con la banda", 180, 26, "dark", function() B:Share() end):SetPoint("TOPLEFT", 150, -38)
  local s = UI.SwitchRow(top, "Ventanita del paladín", nil, d.window, function(v) d.window = v; B:Apply() end); s:SetPoint("TOPLEFT", 346, -40); s:SetWidth(200)
  local info = UI.Text(top, 10, C.dim); info:SetPoint("TOPLEFT", 556, -38); info:SetPoint("RIGHT", -14, 0)
  info:SetText("Clic en una casilla para cambiar la bendición. En la ventanita, clic en una clase para lanzarle la mayor.")
  local sf, ch = UI.Scroll(p); sf:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -10); sf:SetPoint("BOTTOMRIGHT", -10, 0)
  p.rows = {}
  local hdr = CreateFrame("Frame", nil, ch); hdr:SetHeight(26); hdr:SetPoint("TOPLEFT"); hdr:SetPoint("RIGHT")
  for j, cl in ipairs(CLASSES) do
    local t = hdr:CreateTexture(nil, "ARTWORK"); t:SetSize(22, 22); t:SetPoint("LEFT", 150 + (j - 1) * 40 + 9, 0)
    t:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cl] then t:SetTexCoord(unpack(CLASS_ICON_TCOORDS[cl])) end
  end
  local at = UI.Text(hdr, 10, C.goldDim); at:SetPoint("LEFT", 150 + #CLASSES * 40 + 10, 0); at:SetText("AURA")
  function p:Fill()
    for _, r in ipairs(self.rows) do r:Hide() end
    local pals = Paladins()
    for k in pairs(d.assign) do local f; for _, x in ipairs(pals) do if x == k then f = true end end; if not f then pals[#pals + 1] = k end end
    for i, pal in ipairs(pals) do
      local r = self.rows[i]
      if not r then
        r = UI.Row(ch, 40)
        r.n = UI.Text(r, 12, C.text); r.n:SetPoint("LEFT", 8, 0); r.n:SetWidth(136)
        r.c = {}
        for j = 1, #CLASSES do
          local b = CreateFrame("Button", nil, r); b:SetSize(34, 34); b:SetPoint("LEFT", 150 + (j - 1) * 40, 0)
          b.t = b:CreateTexture(nil, "ARTWORK"); b.t:SetAllPoints(); b.t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
          b.e = UI.Border(b, C.edge)
          r.c[j] = b
        end
        r.a = CreateFrame("Button", nil, r); r.a:SetSize(34, 34); r.a:SetPoint("LEFT", 150 + #CLASSES * 40 + 6, 0)
        r.a.t = r.a:CreateTexture(nil, "ARTWORK"); r.a.t:SetAllPoints(); r.a.t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.a.e = UI.Border(r.a, C.edgeHi)
        self.rows[i] = r
      end
      r.n:SetText(pal); r.n:SetTextColor(UI.ClassRGB("PALADIN"))
      d.assign[pal] = d.assign[pal] or {}
      for j, cl in ipairs(CLASSES) do
        local b = r.c[j]
        local key = d.assign[pal][cl]
        if key and BK[key] then b.t:SetTexture(Icon(BK[key][2])); b.t:SetAlpha(1) else b.t:SetTexture("Interface\\Buttons\\UI-EmptySlot-Disabled"); b.t:SetAlpha(0.5) end
        b:SetScript("OnClick", function()
          local items = { { text = "Nada", func = function() d.assign[pal][cl] = nil; p:Fill(); B:Apply() end } }
          for _, bl in ipairs(BLESS) do items[#items + 1] = { text = bl[4], checked = key == bl[1], func = function() d.assign[pal][cl] = bl[1]; p:Fill(); B:Apply() end } end
          UI.Menu():Open(b, items)
        end)
      end
      local ak = d.auras[pal]
      r.a.t:SetTexture(ak and AK[ak] and Icon(AK[ak][2]) or "Interface\\Buttons\\UI-EmptySlot-Disabled")
      r.a:SetScript("OnClick", function()
        local items = { { text = "Nada", func = function() d.auras[pal] = nil; p:Fill(); B:Apply() end } }
        for _, a in ipairs(AURAS) do items[#items + 1] = { text = a[3], checked = ak == a[1], func = function() d.auras[pal] = a[1]; p:Fill(); B:Apply() end } end
        UI.Menu():Open(r.a, items)
      end)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -30 - (i - 1) * 44); r:SetPoint("RIGHT", ch, "RIGHT", -4, 0); r:Show()
    end
    if not self.none then self.none = UI.Text(ch, 12, C.dim); self.none:SetPoint("TOPLEFT", 8, -40); self.none:SetText("No hay paladines en el grupo.") end
    UI.Shown(self.none, #pals == 0)
    sf:SetContentHeight(40 + #pals * 44)
  end
end

ns.BandaItems = ns.BandaItems or {}
table.insert(ns.BandaItems, { key = "bendiciones", name = "Bendiciones", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings", build = Build, show = function(p) p:Fill() end })
