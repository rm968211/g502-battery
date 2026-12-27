-- Schedules readings and draws the mouse icon and percentage.
local KEYS = { 'FontFace', 'FontSize', 'TextColor', 'LowColor', 'Opacity', 'IconSize', 'ShowIcon', 'LowLevel', 'PollSeconds' }
local state, percent, stamp = nil, -1, 0
local lastPoll = 0

function Initialize()
  Render()
end

function Update()
  if os.time() - lastPoll >= math.max(10, Num('PollSeconds', 60)) then Poll() end
  return 0
end

function Num(name, default)
  return tonumber(SKIN:GetVariable(name)) or default
end

function Poll()
  lastPoll = os.time()
  SKIN:Bang('!CommandMeasure', 'MeasureReader', 'Run')
end

function OnReading()
  local out = SKIN:GetMeasure('MeasureReader'):GetStringValue() or ''
  local s, p, t = out:match('(%a+)|(%-?%d+)|%-?%d+|(%d+)')
  if s then state, percent, stamp = s, tonumber(p), tonumber(t) else state, percent, stamp = 'none', -1, 0 end
  Render()
end

-- Puts every setting back to its shipped value. The skin's position is not a setting, so it stays.
function Reset()
  for line in io.lines(SKIN:GetVariable('@') .. 'Defaults.inc') do
    local k, v = line:match('^(%w+)=(.-)%s*$')
    if k then
      SKIN:Bang('!WriteKeyValue', 'Variables', k, v, SKIN:GetVariable('@') .. 'Settings.inc')
      SKIN:Bang('!SetVariable', k, v)
    end
  end
  Render()
  SKIN:Bang('!Refresh', SKIN:GetVariable('ROOTCONFIG') .. '\\Settings')
end

local function set(meter, option, value) SKIN:Bang('!SetOption', meter, option, value) end

function Render()
  local S = Num('IconSize', 45)
  local known = percent >= 0 and state ~= 'none'
  local low = known and state ~= 'charging' and state ~= 'full' and percent <= Num('LowLevel', 20)
  local alpha = Num('Opacity', 200)
  if state == 'sleep' then alpha = alpha * 0.55 end
  local color = SKIN:GetVariable(low and 'LowColor' or 'TextColor') .. ',' .. math.floor(alpha + 0.5)
  local show = Num('ShowIcon', 1) == 1
  local function px(v) return string.format('%.2f', v * S) end
  local function rect(x, y, w, h, r) return 'Rectangle ' .. table.concat({ px(x), px(y), px(w), px(h), px(r) }, ',') end
  local stroke = ' | Fill Color 0,0,0,0 | StrokeWidth ' .. px(0.044) .. ' | Stroke Color ' .. color
  local solid = ' | StrokeWidth 0 | Fill Color ' .. color

  for _, m in ipairs({ 'MeterFill', 'MeterMouse', 'MeterBadge' }) do
    set(m, 'W', S); set(m, 'H', S); set(m, 'Hidden', show and 0 or 1)
  end

  -- Mouse: x .14-.58, y .17-.83; everything below the buttons is the battery.
  local top, bottom, split = 0.23, 0.77, 0.45
  local x, y, w, h = 0.14, 0.17, 0.44, 0.66
  local cx = x + w / 2
  set('MeterMouse', 'Shape', rect(x, y, w, h, w / 2) .. stroke)
  set('MeterMouse', 'Shape2', 'Line ' .. px(x) .. ',' .. px(split - 0.04) .. ',' .. px(x + w) .. ',' .. px(split - 0.04) .. stroke)
  set('MeterMouse', 'Shape3', 'Line ' .. px(cx) .. ',' .. px(y) .. ',' .. px(cx) .. ',' .. px(split - 0.04) .. stroke)
  set('MeterMouse', 'Shape4', rect(cx - 0.035, 0.235, 0.07, 0.11, 0.035) .. solid)

  local level = known and math.min(100, percent) / 100 * (bottom - split) or 0
  if level > 0 then
    set('MeterFill', 'Shape', rect(x + 0.06, top, w - 0.12, bottom - top, w / 2 - 0.06) .. solid)
    set('MeterFill', 'Shape2', rect(x, bottom - level, w, level, 0) .. solid)
    set('MeterFill', 'Shape3', 'Combine Shape | Intersect Shape2')
  else
    set('MeterFill', 'Shape', 'Rectangle 0,0,1,1 | StrokeWidth 0 | Fill Color 0,0,0,0')
    set('MeterFill', 'Shape2', ''); set('MeterFill', 'Shape3', '')
  end

  set('MeterBadge', 'Shape2', ''); set('MeterBadge', 'Shape3', '')
  if state == 'sleep' then
    set('MeterBadge', 'Shape', 'Ellipse ' .. px(0.78) .. ',' .. px(0.30) .. ',' .. px(0.13) .. solid)
    set('MeterBadge', 'Shape2', 'Ellipse ' .. px(0.85) .. ',' .. px(0.25) .. ',' .. px(0.115) .. solid)
    set('MeterBadge', 'Shape3', 'Combine Shape | Exclude Shape2')
  elseif state == 'charging' then
    local pts = { { 0.70, 0.38 }, { 0.79, 0.38 }, { 0.76, 0.55 }, { 0.91, 0.31 }, { 0.82, 0.31 }, { 0.86, 0.16 } }
    local path = px(0.82) .. ',' .. px(0.16)
    for _, p in ipairs(pts) do path = path .. ' | LineTo ' .. px(p[1]) .. ',' .. px(p[2]) end
    set('MeterBadge', 'Bolt', path .. ' | ClosePath 1')
    set('MeterBadge', 'Shape', 'Path Bolt' .. solid)
  else
    set('MeterBadge', 'Shape', 'Rectangle 0,0,1,1 | StrokeWidth 0 | Fill Color 0,0,0,0')
  end

  local size = Num('FontSize', 25)
  local text = '--'
  if state == nil then text = '' elseif known then text = (state == 'charging' and '~' or '') .. percent .. '%' end
  set('MeterText', 'Text', text)
  set('MeterText', 'FontFace', SKIN:GetVariable('FontFace'))
  set('MeterText', 'FontSize', size)
  set('MeterText', 'FontColor', color)
  set('MeterText', 'X', show and S or 0)
  -- Centre the text on the icon; at the default sizes this lines up with a 45 px row.
  set('MeterText', 'Y', math.floor(S / 2 - size * 1.02 + 0.5))

  set('MeterBackground', 'W', math.floor((show and S or 0) + size * 3.4))
  set('MeterBackground', 'H', math.max(S, math.floor(size * 1.8)))
  local words = { normal = 'On battery', charging = 'Charging (level is approximate)', full = 'Fully charged',
    sleep = 'Sleeping, switched off or out of range', none = 'No reading: is the receiver plugged in?' }
  local tip = words[state] or 'Reading...'
  if stamp > 0 then tip = tip .. '#CRLF#Last reading: ' .. os.date('%b %d, %I:%M %p', stamp) end
  set('MeterBackground', 'ToolTipText', tip)
  SKIN:Bang('!UpdateMeter', '*')
  SKIN:Bang('!Redraw')
end
