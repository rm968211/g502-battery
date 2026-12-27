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

local hover = 0 -- 0 = at rest, 1 = fully lit

-- Called repeatedly by MeasureAnim while the pointer enters or leaves.
function Fade(step)
  local new = math.max(0, math.min(1, hover + step))
  if new ~= hover then hover = new; Render() end
end

-- Status color: green from 80% up (a dock may stop charging in the 80s), then through amber to red at 0.
local STOPS = { { 0, 220, 50, 47 }, { 20, 232, 104, 52 }, { 45, 240, 190, 64 }, { 80, 72, 207, 120 } }
local function statusColor(p)
  if p >= 80 then return { 72, 207, 120 } end
  for i = 2, #STOPS do
    local a, b = STOPS[i - 1], STOPS[i]
    if p <= b[1] then
      local f = (p - a[1]) / (b[1] - a[1])
      return { a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f, a[4] + (b[4] - a[4]) * f }
    end
  end
end

local function rgb(name)
  local r, g, b = (SKIN:GetVariable(name) or ''):match('(%d+)%s*,%s*(%d+)%s*,%s*(%d+)')
  return { tonumber(r) or 255, tonumber(g) or 255, tonumber(b) or 255 }
end

local function mix(a, b, f)
  return { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f }
end

local function css(c, alpha)
  return string.format('%d,%d,%d,%d', c[1] + 0.5, c[2] + 0.5, c[3] + 0.5, math.max(0, math.min(255, alpha + 0.5)))
end

function Render()
  local k = Num('BatterySize', 60) / 60 -- everything below is drawn for a 60 px wide battery
  local e = hover * hover * (3 - 2 * hover) -- ease in and out
  local known = percent >= 0 and state ~= 'none'
  local low = known and state ~= 'charging' and state ~= 'full' and percent <= Num('LowLevel', 20)
  local full = Num('Opacity', 240)
  local rest = state == 'sleep' and full * 0.5 or full
  local alpha = rest + (full - rest) * e
  local white, black = { 255, 255, 255 }, { 0, 0, 0 }
  local textColor = rgb('TextColor')
  local status = known and statusColor(percent) or textColor
  local function px(v) return string.format('%.2f', v * k) end
  local function list(...)
    local out = {}
    for i, v in ipairs({ ... }) do out[i] = px(v) end
    return table.concat(out, ',')
  end
  local none = 'Rectangle 0,0,1,1 | StrokeWidth 0 | Fill Color 0,0,0,0'

  -- Glow: stacked outlines, each wider and fainter than the last.
  for i = 1, 7 do
    local shape = none
    if e > 0 and known then
      shape = 'Rectangle ' .. list(9, 9, 58, 26, 8) .. ' | Fill Color 0,0,0,0 | StrokeWidth ' .. px(2 + i * 2) .. ' | Stroke Color ' .. css(status, 26 * e)
    end
    set('MeterGlow', i == 1 and 'Shape' or 'Shape' .. i, shape)
  end

  local line = css(mix(low and rgb('LowColor') or textColor, mix(status, white, 0.55), known and e or 0), alpha)
  set('MeterBattery', 'Shape', 'Rectangle ' .. list(9, 9, 58, 26, 8) .. ' | Fill Color 0,0,0,60 | StrokeWidth ' .. px(2) .. ' | Stroke Color ' .. line)
  set('MeterBattery', 'Shape2', 'Rectangle ' .. list(70, 17.5, 3, 9, 1.5) .. ' | StrokeWidth 0 | Fill Color ' .. line)

  -- The fill is lighter on top and darker below, which gives it some depth.
  local width = known and 52 * math.min(100, percent) / 100 or 0
  if width > 0 then
    local base = mix(low and rgb('LowColor') or rgb('FillColor'), status, e)
    local a = alpha * (0.85 + 0.13 * e)
    set('MeterFill', 'Depth', '270 | ' .. css(mix(base, white, 0.22), a) .. ' ; 0.0 | ' .. css(base, a) .. ' ; 0.5 | ' .. css(mix(base, black, 0.28), a) .. ' ; 1.0')
    set('MeterFill', 'Shape', 'Rectangle ' .. list(12, 12, width, 20, math.min(5, width / 2)) .. ' | StrokeWidth 0 | Fill LinearGradient Depth')
  else
    set('MeterFill', 'Shape', none)
  end

  -- Charging and sleeping icons sit in the middle at rest and slide left to make room for the number.
  local bx = 38 - 18 * e
  local solid = ' | StrokeWidth 0 | Fill Color ' .. css(textColor, alpha)
  set('MeterBadge', 'Shape2', ''); set('MeterBadge', 'Shape3', '')
  local badge = known and (state == 'sleep' or state == 'charging')
  if badge and state == 'sleep' then
    set('MeterBadge', 'Shape', 'Ellipse ' .. list(bx, 22.4, 5.5) .. solid)
    set('MeterBadge', 'Shape2', 'Ellipse ' .. list(bx + 3, 20.2, 4.9) .. solid)
    set('MeterBadge', 'Shape3', 'Combine Shape | Exclude Shape2')
  elseif badge then
    set('MeterBadge', 'Bolt', list(bx + 1.6, 14.7) .. ' | LineTo ' .. list(bx - 4.6, 23.2) .. ' | LineTo ' .. list(bx - 0.4, 23.2) .. ' | LineTo ' .. list(bx - 1.6, 29.3)
      .. ' | LineTo ' .. list(bx + 4.6, 20.8) .. ' | LineTo ' .. list(bx + 0.4, 20.8) .. ' | ClosePath 1')
    set('MeterBadge', 'Shape', 'Path Bolt' .. solid)
  else
    set('MeterBadge', 'Shape', none)
  end

  -- The number rises into place in front of the battery and casts a soft shadow on it.
  local text = known and percent .. '%' or '--'
  set('MeterText', 'Text', e > 0 and text or '')
  set('MeterText', 'FontFace', SKIN:GetVariable('FontFace'))
  set('MeterText', 'FontSize', px(Num('FontSize', 13)))
  set('MeterText', 'FontColor', css(textColor, 255 * e))
  set('MeterText', 'InlineSetting', 'Shadow | 0 | ' .. px(1 + 2 * e) .. ' | ' .. px(1.6) .. ' | ' .. css(black, 230 * e))
  set('MeterText', 'X', px(badge and 44 or 38))
  set('MeterText', 'Y', px(26 - 5 * e))

  for _, m in ipairs({ 'MeterBackground', 'MeterGlow', 'MeterFill', 'MeterBattery', 'MeterBadge' }) do
    set(m, 'W', math.ceil(80 * k)); set(m, 'H', math.ceil(44 * k))
  end
  -- Only states that need explaining get a tooltip, so it does not cover the hover effect.
  local words = { charging = 'Charging (level is approximate)', full = 'Fully charged',
    sleep = 'Sleeping, switched off or out of range', none = 'No reading: is the receiver plugged in?' }
  local tip = words[state] or ''
  if state == 'sleep' and stamp > 0 then tip = tip .. '#CRLF#Last reading: ' .. os.date('%b %d, %I:%M %p', stamp) end
  set('MeterBackground', 'ToolTipText', tip)
  set('MeterBackground', 'ToolTipHidden', tip == '' and 1 or 0)
  SKIN:Bang('!UpdateMeter', '*')
  SKIN:Bang('!Redraw')
end
