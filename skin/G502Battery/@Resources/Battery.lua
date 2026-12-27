-- Schedules readings and draws the battery.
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
  local k = Num('BatterySize', 60) / 60 -- everything below is drawn for a 60 px wide battery
  local known = percent >= 0 and state ~= 'none'
  local low = known and state ~= 'charging' and state ~= 'full' and percent <= Num('LowLevel', 20)
  local alpha = Num('Opacity', 240)
  if state == 'sleep' then alpha = alpha * 0.5 end
  local function rgba(name, a) return SKIN:GetVariable(name) .. ',' .. math.floor(alpha * a + 0.5) end
  local function px(v) return string.format('%.2f', v * k) end
  local function list(...)
    local out = {}
    for i, v in ipairs({ ... }) do out[i] = px(v) end
    return table.concat(out, ',')
  end
  local line = rgba(low and 'LowColor' or 'TextColor', 1)
  local none = 'Rectangle 0,0,1,1 | StrokeWidth 0 | Fill Color 0,0,0,0'

  -- Body x 2-62, y 2-30, with the terminal on the right.
  set('MeterBattery', 'Shape', 'Rectangle ' .. list(3, 3, 58, 26, 8) .. ' | Fill Color 0,0,0,60 | StrokeWidth ' .. px(2) .. ' | Stroke Color ' .. line)
  set('MeterBattery', 'Shape2', 'Rectangle ' .. list(64, 11.5, 3, 9, 1.5) .. ' | StrokeWidth 0 | Fill Color ' .. line)

  local width = known and 52 * math.min(100, percent) / 100 or 0
  if width > 0 then
    set('MeterFill', 'Shape', 'Rectangle ' .. list(6, 6, width, 20, math.min(5, width / 2)) .. ' | StrokeWidth 0 | Fill Color ' .. rgba(low and 'LowColor' or 'FillColor', 0.85))
  else
    set('MeterFill', 'Shape', none)
  end

  local solid = ' | StrokeWidth 0 | Fill Color ' .. rgba('TextColor', 1)
  local textX = 32
  set('MeterBadge', 'Shape2', ''); set('MeterBadge', 'Shape3', '')
  if state == 'sleep' and known then
    textX = 37.5
    set('MeterBadge', 'Shape', 'Ellipse ' .. list(15, 16.5, 5) .. solid)
    set('MeterBadge', 'Shape2', 'Ellipse ' .. list(17.8, 14.4, 4.5) .. solid)
    set('MeterBadge', 'Shape3', 'Combine Shape | Exclude Shape2')
  elseif state == 'charging' then
    textX = 37.5
    set('MeterBadge', 'Bolt', list(16, 9.5) .. ' | LineTo ' .. list(10.5, 17) .. ' | LineTo ' .. list(14.2, 17) .. ' | LineTo ' .. list(13, 22.5)
      .. ' | LineTo ' .. list(18.5, 15) .. ' | LineTo ' .. list(14.8, 15) .. ' | ClosePath 1')
    set('MeterBadge', 'Shape', 'Path Bolt' .. solid)
  else
    set('MeterBadge', 'Shape', none)
  end

  local text = '--'
  if state == nil then text = '' elseif known then text = percent .. '%' end
  set('MeterText', 'Text', text)
  set('MeterText', 'FontFace', SKIN:GetVariable('FontFace'))
  set('MeterText', 'FontSize', px(Num('FontSize', 11)))
  set('MeterText', 'FontColor', rgba('TextColor', 1))
  set('MeterText', 'X', px(textX))
  set('MeterText', 'Y', px(16.5))

  for _, m in ipairs({ 'MeterBackground', 'MeterFill', 'MeterBattery', 'MeterBadge' }) do
    set(m, 'W', math.ceil(69 * k)); set(m, 'H', math.ceil(32 * k))
  end
  local words = { normal = 'On battery', charging = 'Charging (level is approximate)', full = 'Fully charged',
    sleep = 'Sleeping, switched off or out of range', none = 'No reading: is the receiver plugged in?' }
  local tip = words[state] or 'Reading...'
  if stamp > 0 then tip = tip .. '#CRLF#Last reading: ' .. os.date('%b %d, %I:%M %p', stamp) end
  set('MeterBackground', 'ToolTipText', tip)
  SKIN:Bang('!UpdateMeter', '*')
  SKIN:Bang('!Redraw')
end
