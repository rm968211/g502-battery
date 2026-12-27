-- Changes settings, saves them to Settings.inc and updates the battery skin live.
local LIMITS = { FontSize = { 6, 60 }, Opacity = { 40, 255 }, BatterySize = { 24, 200 }, LowLevel = { 0, 90 }, PollSeconds = { 30, 3600 },
  GlowStrength = { 0, 200 }, GlowWidth = { 50, 300 }, GlowHeight = { 50, 300 }, GlowSpread = { 30, 300 } }

function Initialize() end
function Update() return 0 end

local function save(key, value)
  local root = SKIN:GetVariable('ROOTCONFIG')
  SKIN:Bang('!WriteKeyValue', 'Variables', key, value, SKIN:GetVariable('@') .. 'Settings.inc')
  SKIN:Bang('!SetVariable', key, value)
  SKIN:Bang('!SetVariable', key, value, root)
  SKIN:Bang('!CommandMeasure', 'MeasureLogic', 'Render()', root)
  SKIN:Bang('!UpdateMeasure', 'MeasureAlwaysNumber')
  SKIN:Bang('!UpdateMeasure', 'MeasureAlwaysGlow')
  SKIN:Bang('!UpdateMeter', '*')
  SKIN:Bang('!Redraw')
end

function Step(key, by)
  local v = (tonumber(SKIN:GetVariable(key)) or 0) + by
  save(key, math.max(LIMITS[key][1], math.min(LIMITS[key][2], v)))
end

function Toggle(key)
  save(key, SKIN:GetVariable(key) == '1' and 0 or 1)
end

function Typed(key)
  local v = (SKIN:GetVariable('Typed') or ''):gsub('^%s+', ''):gsub('%s+$', '')
  if key == 'FontFace' then
    v = v:gsub('[%c"#%[%]%%]', '')
    if v ~= '' then save(key, v) end
    return
  end
  if LIMITS[key] then
    local n = tonumber(v:match('^(%d+%.?%d*)'))
    if n then save(key, math.max(LIMITS[key][1], math.min(LIMITS[key][2], math.floor(n + 0.5)))) end
    return
  end
  local r, g, b = v:match('^(%d+)%s*,%s*(%d+)%s*,%s*(%d+)$')
  if not r then
    local hex = v:match('^#?(%x%x%x%x%x%x)$')
    if not hex then return end
    r, g, b = hex:match('(%x%x)(%x%x)(%x%x)')
    r, g, b = tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
  end
  r, g, b = tonumber(r), tonumber(g), tonumber(b)
  if r <= 255 and g <= 255 and b <= 255 then save(key, r .. ',' .. g .. ',' .. b) end
end
