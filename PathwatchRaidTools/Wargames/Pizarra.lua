--[[ Wargames Raid Tools - Modules/Pizarra.lua
     Pizarra táctica (la idea de la nota visual del clásico, escrita desde cero): un tablero donde colocar marcas de
     banda, jugadores (por clase) y textos, arrastrarlos y enseñárselo a la banda. Clic derecho en una pieza: quitarla.
     Creado por Don Arequipa - Líder de la Comunidad Wargames. ]]
local _, ns = ...
local WRT = ns.WRT
local UI = WRT.UI
local C = UI.C

local PZ = {}
WRT.Pizarra = PZ
local function db() return WRT.db.pizarra end
local CLASSES = { "WARRIOR", "PALADIN", "DEATHKNIGHT", "DRUID", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "HUNTER", "ROGUE" }

local board
local pieces = {}
local function PieceTex(p)
  if p.k == "m" then return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. p.v end
  if p.k == "c" then return "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes", CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[p.v] end
end

function PZ:Draw()
  if not board then return end
  for _, f in ipairs(pieces) do f:Hide() end
  local W, H = board:GetWidth(), board:GetHeight()
  for i, p in ipairs(db().items) do
    local f = pieces[i]
    if not f then
      f = CreateFrame("Button", nil, board)
      f:SetMovable(true); f:RegisterForDrag("LeftButton"); f:RegisterForClicks("RightButtonUp")
      f.t = f:CreateTexture(nil, "ARTWORK"); f.t:SetAllPoints()
      f.l = UI.Text(f, 13, C.text, nil, "OUTLINE"); f.l:SetPoint("CENTER")
      f:SetScript("OnDragStart", function(s) s:StartMoving() end)
      f:SetScript("OnDragStop", function(s)
        s:StopMovingOrSizing()
        local it = db().items[s.idx]
        local bx, by = board:GetLeft(), board:GetTop()
        local cx, cy = s:GetCenter()
        it.x = math.max(0, math.min(1, (cx - bx) / board:GetWidth()))
        it.y = math.max(0, math.min(1, (by - cy) / board:GetHeight()))
        PZ:Draw()
      end)
      f:SetScript("OnClick", function(s) table.remove(db().items, s.idx); PZ:Draw() end)
      pieces[i] = f
    end
    f.idx = i
    local tex, tc = PieceTex(p)
    if tex then
      f.t:SetTexture(tex); f.t:SetTexCoord(unpack(tc or { 0, 1, 0, 1 })); f.t:Show(); f.l:SetText(p.n or "")
      f.l:ClearAllPoints(); f.l:SetPoint("TOP", f, "BOTTOM", 0, -1); f:SetSize(28, 28)
    else
      f.t:Hide(); f.l:ClearAllPoints(); f.l:SetPoint("CENTER"); f.l:SetText(p.v or "")
      f:SetSize(math.max(30, f.l:GetStringWidth() + 8), 20)
    end
    f:ClearAllPoints(); f:SetPoint("CENTER", board, "TOPLEFT", p.x * W, -p.y * H); f:Show()
  end
end

function PZ:Add(k, v, n)
  table.insert(db().items, { k = k, v = v, n = n, x = 0.45 + math.random() * 0.1, y = 0.45 + math.random() * 0.1 })
  self:Draw()
end

-- compartir: k,v,n,x,y por pieza
function PZ:Share()
  local t = {}
  for _, p in ipairs(db().items) do t[#t + 1] = table.concat({ p.k, tostring(p.v):gsub("[,;]", " "), (p.n or ""):gsub("[,;]", " "), ("%.3f"):format(p.x), ("%.3f"):format(p.y) }, ",") end
  if WRT:Send("PZ", table.concat(t, ";")) then WRT:Print("pizarra enviada a la banda.") end
end
WRT.comm.PZ = function(data, sender)
  sender = sender:match("^[^%-]+")
  if not WRT:IsPromoted(sender) then return end
  local items = {}
  for k, v, n, x, y in data:gmatch("([^,;]*),([^,;]*),([^,;]*),([^,;]*),([^,;]*)") do
    items[#items + 1] = { k = k, v = (k == "m") and tonumber(v) or v, n = n ~= "" and n or nil, x = tonumber(x) or 0.5, y = tonumber(y) or 0.5 }
  end
  db().items = items
  WRT:Print(sender .. " te enseña su pizarra.")
  WRT:Open("combate", "pizarra")
  PZ:Draw()
end

WRT:OnLoad(function() WRT.db.pizarra = WRT.db.pizarra or { items = {} } end)

local function Build(p)
  local tools = UI.Box(p); tools:SetPoint("TOPLEFT"); tools:SetPoint("RIGHT", -6, 0); tools:SetHeight(84)
  for i = 1, 8 do
    local b = CreateFrame("Button", nil, tools); b:SetSize(26, 26); b:SetPoint("TOPLEFT", 10 + (i - 1) * 30, -8)
    b.t = b:CreateTexture(nil, "ARTWORK"); b.t:SetAllPoints(); b.t:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i)
    b:SetScript("OnClick", function() PZ:Add("m", i) end)
  end
  for j, cl in ipairs(CLASSES) do
    local b = CreateFrame("Button", nil, tools); b:SetSize(26, 26); b:SetPoint("TOPLEFT", 260 + (j - 1) * 30, -8)
    b.t = b:CreateTexture(nil, "ARTWORK"); b.t:SetAllPoints(); b.t:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cl] then b.t:SetTexCoord(unpack(CLASS_ICON_TCOORDS[cl])) end
    b:SetScript("OnClick", function() UI.Prompt("Nombre del jugador (puede ir vacío):", "", function(t) PZ:Add("c", cl, t ~= "" and t or nil) end) end)
    UI.Tip(b, LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cl] or cl, "Clic: añadir un jugador de esta clase.")
  end
  UI.Button(tools, "Texto", 70, 24, "dark", function() UI.Prompt("Texto:", "", function(t) if t ~= "" then PZ:Add("t", t) end end) end):SetPoint("TOPLEFT", 10, -48)
  UI.Button(tools, "Mis jugadores", 120, 24, "dark", function()
    local n = 0
    for _, u in ipairs(WRT:GroupUnits()) do
      local _, cl = UnitClass(u)
      if cl then n = n + 1; table.insert(db().items, { k = "c", v = cl, n = UnitName(u), x = 0.05 + ((n - 1) % 10) * 0.09, y = 0.88 + math.floor((n - 1) / 10) * 0.05 }) end
    end
    PZ:Draw()
  end):SetPoint("TOPLEFT", 86, -48)
  UI.Button(tools, "Vaciar", 80, 24, "dark", function() UI.Confirm("¿Vaciar la pizarra?", function() wipe(db().items); PZ:Draw() end) end):SetPoint("TOPLEFT", 212, -48)
  UI.Button(tools, "Enseñar a la banda", 160, 24, "gold", function() PZ:Share() end):SetPoint("TOPLEFT", 298, -48)
  local tip = UI.Text(tools, 10, C.dim); tip:SetPoint("TOPLEFT", 470, -54); tip:SetText("Arrastra las piezas. Clic derecho: quitar.")
  board = CreateFrame("Frame", nil, p)
  board:SetPoint("TOPLEFT", tools, "BOTTOMLEFT", 0, -8); board:SetPoint("BOTTOMRIGHT", -6, 0)
  board.bg = UI.Tex(board, "BACKGROUND", { 0.06, 0.08, 0.06 }, 0.95); board.bg:SetAllPoints()
  board.edge = UI.Border(board, C.edgeHi)
  for i = 1, 9 do
    local v = UI.Tex(board, "BORDER", { 1, 1, 1 }, 0.05); v:SetWidth(1); v:SetPoint("TOP", board, "TOPLEFT", 0, 0); board["v" .. i] = v
    local h = UI.Tex(board, "BORDER", { 1, 1, 1 }, 0.05); h:SetHeight(1); board["h" .. i] = h
  end
  board:SetScript("OnSizeChanged", function(s, w, h)
    for i = 1, 9 do
      s["v" .. i]:ClearAllPoints(); s["v" .. i]:SetPoint("TOPLEFT", w * i / 10, 0); s["v" .. i]:SetPoint("BOTTOMLEFT", w * i / 10, 0)
      s["h" .. i]:ClearAllPoints(); s["h" .. i]:SetPoint("TOPLEFT", 0, -h * i / 10); s["h" .. i]:SetPoint("TOPRIGHT", 0, -h * i / 10)
    end
    PZ:Draw()
  end)
end

ns.CombateItems = ns.CombateItems or {}
table.insert(ns.CombateItems, { key = "pizarra", name = "Pizarra táctica", icon = "Interface\\Icons\\INV_Misc_Map02", build = Build, show = function() PZ:Draw() end })
