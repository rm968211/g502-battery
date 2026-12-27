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

local anchorX, anchorY -- where the battery sits inside the window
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
  local k = Num('BatterySize', 56) / 44 -- everything below is drawn for a 44 px wide battery
  local e = hover * hover * (3 - 2 * hover) -- ease in and out
  local shown = Num('AlwaysNumber', 0) == 1 and 1 or e -- how visible the number is
  local lit = Num('AlwaysGlow', 0) == 1 and 1 or e -- how lit the glow and status color are
  local glowW, glowH = 46 * Num('GlowWidth', 100) / 100, 17 * Num('GlowHeight', 100) / 100
  local font = Num('FontSize', 10)
  -- The canvas leaves room around the battery for the glow and the number.
  local W, H = math.max(94, font * 4.6, glowW * 2), math.max(34, font * 1.9, glowH * 2)
  local cx, cy = W / 2, H / 2
  local known = percent >= 0 and state ~= 'none'
  local low = known and state ~= 'charging' and state ~= 'full' and percent <= Num('LowLevel', 20)
  local rest = Num('Opacity', 200)
  if state == 'sleep' then rest = rest * 0.55 end
  local alpha = rest + (255 - rest) * math.max(shown, lit)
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

  -- Glow: light spreading out from the middle of the battery and fading to nothing.
  if lit > 0 and known then
    local grow = 0.35 + 0.65 * lit
    local strength, tightness = 1.7 * Num('GlowStrength', 100) * lit, 100 / Num('GlowSpread', 100)
    local stops = {}
    for i, s in ipairs({ { 0, 1 }, { 0.25, 0.88 }, { 0.5, 0.635 }, { 0.77, 0.235 }, { 1, 0 } }) do
      stops[i] = css(status, strength * s[2] ^ tightness) .. ' ; ' .. s[1]
    end
    set('MeterGlow', 'Light', '0,0 | ' .. table.concat(stops, ' | '))
    set('MeterGlow', 'Shape', 'Ellipse ' .. list(cx, cy, glowW * grow, glowH * grow) .. ' | StrokeWidth 0 | Fill RadialGradient Light')
  else
    set('MeterGlow', 'Shape', none)
  end

  -- Battery: 41 x 21 body with the terminal on the right.
  local left, top = cx - 20.5, cy - 10.5
  local line = css(mix(low and rgb('LowColor') or textColor, mix(status, white, 0.6), known and lit or 0), known and rest + (210 - rest) * math.max(shown, lit) or alpha)
  set('MeterBattery', 'Shape', 'Rectangle ' .. list(left + 0.75, top + 0.75, 39.5, 19.5, 5) .. ' | Fill Color ' .. css(black, 60 + (known and 100 * lit or 0)) .. ' | StrokeWidth ' .. px(1.5) .. ' | Stroke Color ' .. line)
  set('MeterBattery', 'Shape2', 'Rectangle ' .. list(left + 42, cy - 3.5, 2.2, 7, 1) .. ' | StrokeWidth 0 | Fill Color ' .. line)

  local level = known and 34.5 * math.min(100, percent) / 100 or 0
  if level > 0 then
    local base = mix(low and rgb('LowColor') or rgb('FillColor'), status, lit)
    set('MeterFill', 'Depth', '270 | ' .. css(mix(base, white, 0.22 - 0.1 * lit), alpha) .. ' ; 0.0 | ' .. css(base, alpha) .. ' ; 0.5 | ' .. css(mix(base, black, 0.28 * (1 - lit)), alpha) .. ' ; 1.0')
    set('MeterFill', 'Shape', 'Rectangle ' .. list(left + 3.25, top + 3.25, level, 14.5, math.min(2.8, level / 2)) .. ' | StrokeWidth 0 | Fill LinearGradient Depth')
  else
    set('MeterFill', 'Shape', none)
  end

  -- Charging and sleeping icons sit on the battery at rest and slide out beside the battery on hover.
  local bx, by = cx - math.max(28.5, font * 1.05 + 10) * shown, cy
  local solid = ' | StrokeWidth 0 | Fill Color ' .. css(textColor, state == 'sleep' and math.max(alpha, 170) or 255)
  set('MeterBadge', 'Shape2', ''); set('MeterBadge', 'Shape3', '')
  if known and state == 'sleep' then
    set('MeterBadge', 'Shape', 'Ellipse ' .. list(bx, by, 4.2) .. solid)
    set('MeterBadge', 'Shape2', 'Ellipse ' .. list(bx + 2.3, by - 1.7, 3.7) .. solid)
    set('MeterBadge', 'Shape3', 'Combine Shape | Exclude Shape2')
  elseif known and state == 'charging' then
    set('MeterBadge', 'Bolt', list(bx + 1.2, by - 5.8) .. ' | LineTo ' .. list(bx - 3.6, by + 0.9) .. ' | LineTo ' .. list(bx - 0.3, by + 0.9) .. ' | LineTo ' .. list(bx - 1.2, by + 5.8)
      .. ' | LineTo ' .. list(bx + 3.6, by - 0.9) .. ' | LineTo ' .. list(bx + 0.3, by - 0.9) .. ' | ClosePath 1')
    set('MeterBadge', 'Shape', 'Path Bolt' .. solid)
  else
    set('MeterBadge', 'Shape', none)
  end

  -- The number grows and rises into place in front of the battery, casting a soft shadow on it.
  set('MeterText', 'Text', shown > 0 and (known and percent .. '%' or '?') or '')
  set('MeterText', 'FontFace', SKIN:GetVariable('FontFace'))
  local size = font * (percent == 100 and 0.92 or 1) * (0.8 + 0.2 * shown)
  set('MeterText', 'FontSize', px(size))
  set('MeterText', 'InlineSetting2', 'Size | ' .. px(size * 0.7)) -- a smaller percent sign keeps the focus on the number
  set('MeterText', 'InlinePattern2', '%')
  set('MeterText', 'FontColor', css(textColor, 255 * shown))
  set('MeterText', 'InlineSetting', 'Shadow | 0 | ' .. px(1) .. ' | ' .. px(1.2) .. ' | ' .. css(black, 150 * shown))
  set('MeterText', 'X', px(cx))
  set('MeterText', 'Y', px(cy + 4 - 4 * shown))

  for _, m in ipairs({ 'MeterGlow', 'MeterFill', 'MeterBattery', 'MeterBadge' }) do
    set(m, 'W', math.ceil(W * k)); set(m, 'H', math.ceil(H * k))
  end
  -- Only the area around the battery reacts to the pointer, so the empty canvas never blocks other skins.
  set('MeterBackground', 'X', math.floor((cx - 24) * k)); set('MeterBackground', 'W', math.ceil(50 * k)); set('MeterBackground', 'Y', math.floor((cy - 14) * k)); set('MeterBackground', 'H', math.ceil(28 * k))
  -- When the canvas changes size, move the window so the battery itself stays where it is.
  local ax, ay = math.floor(cx * k + 0.5), math.floor(cy * k + 0.5)
  if anchorX and (ax ~= anchorX or ay ~= anchorY) then
    SKIN:MoveWindow(SKIN:GetX() + anchorX - ax, SKIN:GetY() + anchorY - ay)
  end
  anchorX, anchorY = ax, ay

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
