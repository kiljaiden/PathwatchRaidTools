--[[ Pathwatch Raid Tools - Core/Util.lua
     Utilidades compartidas: serializador propio de tablas, base64 (texto seguro para copiar, pegar y mandar por el
     canal de addons), huella corta de un texto y tiempos «1:30» <-> segundos. ]]
local _, ns = ...
local P = ns.P
local U = {}
P.Util = U

-------------------------------------------------------------------------------
-- Serializador
-------------------------------------------------------------------------------
local function ser(v, out)
  local t = type(v)
  if t == "nil" then out[#out + 1] = "n"
  elseif t == "boolean" then out[#out + 1] = v and "T" or "F"
  elseif t == "number" then out[#out + 1] = "N" .. tostring(v) .. ";"
  elseif t == "string" then out[#out + 1] = "S" .. #v .. ":" .. v
  elseif t == "table" then
    out[#out + 1] = "{"
    -- claves ordenadas: el mismo plan da siempre el mismo texto (sirve para la huella)
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
      local ta, tb = type(a), type(b)
      if ta ~= tb then return ta < tb end
      if ta == "number" or ta == "string" then return a < b end
      return tostring(a) < tostring(b)
    end)
    for _, k in ipairs(keys) do ser(k, out); ser(v[k], out) end
    out[#out + 1] = "}"
  end
end
function U.Serialize(v) local out = {}; ser(v, out); return table.concat(out) end

local function des(s, i)
  local c = s:sub(i, i)
  if c == "n" then return nil, i + 1
  elseif c == "T" then return true, i + 1
  elseif c == "F" then return false, i + 1
  elseif c == "N" then local j = s:find(";", i, true); return tonumber(s:sub(i + 1, j - 1)), j + 1
  elseif c == "S" then
    local j = s:find(":", i, true)
    local len = tonumber(s:sub(i + 1, j - 1))
    return s:sub(j + 1, j + len), j + len + 1
  elseif c == "{" then
    local t = {}
    i = i + 1
    while s:sub(i, i) ~= "}" do
      if i > #s then error("texto incompleto") end
      local k, v
      k, i = des(s, i)
      v, i = des(s, i)
      if k ~= nil then t[k] = v end
    end
    return t, i + 1
  end
  error("texto no válido")
end
function U.Deserialize(s) if type(s) ~= "string" then return end local ok, v = pcall(des, s, 1); if ok then return v end end

-------------------------------------------------------------------------------
-- base64 (por tablas: rápido también con planes grandes)
-------------------------------------------------------------------------------
local ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local ENC, DEC = {}, {}
for i = 1, 64 do local ch = ALPHA:sub(i, i); ENC[i - 1] = ch; DEC[ch] = i - 1 end
function U.B64(s)
  local out, n = {}, #s
  for i = 1, n, 3 do
    local a, b, c = s:byte(i, i + 2)
    local v = a * 65536 + (b or 0) * 256 + (c or 0)
    out[#out + 1] = ENC[math.floor(v / 262144) % 64] .. ENC[math.floor(v / 4096) % 64]
      .. (b and ENC[math.floor(v / 64) % 64] or "=") .. (c and ENC[v % 64] or "=")
  end
  return table.concat(out)
end
function U.UnB64(s)
  s = (s or ""):gsub("[^%w%+/=]", "")
  local out = {}
  for i = 1, #s, 4 do
    local a, b, c, d = DEC[s:sub(i, i)], DEC[s:sub(i + 1, i + 1)], DEC[s:sub(i + 2, i + 2)], DEC[s:sub(i + 3, i + 3)]
    if not a or not b then break end
    local v = a * 262144 + b * 4096 + (c or 0) * 64 + (d or 0)
    out[#out + 1] = string.char(math.floor(v / 65536) % 256)
    if c then out[#out + 1] = string.char(math.floor(v / 256) % 256) end
    if d then out[#out + 1] = string.char(v % 256) end
  end
  return table.concat(out)
end

--- Tabla -> texto para copiar ("!PRT2!tipo!base64").
function U.Export(kind, t) return "!PRT2!" .. kind .. "!" .. U.B64(U.Serialize(t)) end
function U.Import(text, want)
  text = (text or ""):gsub("%s", "")
  local kind, data = text:match("^!PRT2!([%w_]+)!(.+)$")
  if not kind then return nil, "no es un texto de Pathwatch Raid Tools" end
  if want and kind ~= want then return nil, "es un texto de otro tipo (" .. kind .. ")" end
  local t = U.Deserialize(U.UnB64(data))
  if type(t) ~= "table" then return nil, "el texto está dañado" end
  return t, kind
end

--- Huella corta (djb2) para saber si un plan ha cambiado.
function U.Hash(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
  return ("%08x"):format(h)
end

-------------------------------------------------------------------------------
-- Tiempos
-------------------------------------------------------------------------------
--- "1:30" -> 90, "90" -> 90, "1:02:03" -> 3723
function U.ParseTime(s)
  s = tostring(s or ""):gsub("%s", "")
  if s == "" then return nil end
  local h, m, sec = s:match("^(%d+):(%d+):(%d+%.?%d*)$")
  if h then return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(sec) end
  m, sec = s:match("^(%d+):(%d+%.?%d*)$")
  if m then return tonumber(m) * 60 + tonumber(sec) end
  return tonumber(s)
end
--- Lista "0:30, 1:15, 90" -> {30, 75, 90}
function U.ParseTimes(s)
  local t = {}
  for part in tostring(s or ""):gmatch("[^,;]+") do local v = U.ParseTime(part); if v then t[#t + 1] = v end end
  table.sort(t)
  return t
end
function U.MMSS(s)
  s = math.max(0, math.floor((s or 0) + 0.5))
  return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

function U.Copy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = U.Copy(v) end
  return c
end

function U.Count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end

--- Número corto: 12345 -> "12,3 mil"
function U.Num(n)
  n = n or 0
  if n >= 1e6 then return (("%.1f M"):format(n / 1e6):gsub("%.", ",")) end
  if n >= 1e4 then return (("%.1f mil"):format(n / 1e3):gsub("%.", ",")) end
  return tostring(math.floor(n + 0.5))
end

--- Oro: 123456 -> "12o 34p 56c"
function U.Money(c)
  c = c or 0
  local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = g .. "o" end
  if s > 0 then t[#t + 1] = s .. "p" end
  if cc > 0 or #t == 0 then t[#t + 1] = cc .. "c" end
  return table.concat(t, " ")
end
