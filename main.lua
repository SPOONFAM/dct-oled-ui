-- Black and white theme: every UI colour becomes grey, dark backgrounds become #000000.
local STYLE = "/Game/DCT/UI/DA_DCT_UIStyle.DA_DCT_UIStyle"
local DARK = 0.1 -- linear colour: every channel below this counts as a dark background

-- Recolours one FLinearColor in place; background = true lets dark colours go black.
-- Returns true if it changed. Running it again changes nothing.
local function mono(c, background)
  local r, g, b = c.R, c.G, c.B
  local v
  if background and r < DARK and g < DARK and b < DARK then
    v = 0
  else
    v = 0.2126 * r + 0.7152 * g + 0.0722 * b
  end
  local a = c.A
  local solid = background and v == 0 and a >= 0.8 and a < 1
  if math.abs(r - v) < 0.001 and math.abs(g - v) < 0.001 and math.abs(b - v) < 0.001 and not solid then return false end
  c.R, c.G, c.B = v, v, v
  if solid then c.A = 1 end -- nearly solid panels become solid, dimming layers stay see-through
  return true
end

-- The style asset: what the game reads for hover states and newly built UI
local function style()
  local asset = DCT.object(STYLE)
  if not DCT.valid(asset) then return end
  asset:GetClass():ForEachProperty(function(prop)
    if prop:GetClass():GetFName():ToString() ~= "StructProperty" then return end
    if prop:GetStruct():GetFName():ToString() ~= "LinearColor" then return end
    local name = prop:GetFName():ToString()
    mono(asset[name], not (name:find("Text") or name:find("Outline") or name:find("Hover")))
  end)
  asset.Panels:ForEach(function(_, value)
    local p = value:get()
    mono(p.Fill, true); mono(p.Outline)
  end)
  asset.Buttons:ForEach(function(_, value)
    local b = value:get()
    mono(b.Fill, true); mono(b.FillHovered); mono(b.FillPressed)
    mono(b.Outline); mono(b.OutlineHovered); mono(b.Text)
  end)
end

-- A brush draws with tint x widget colour, plus an outline
local function brush(b, background)
  local tint = mono(b.TintColor.SpecifiedColor, background)
  local line = mono(b.OutlineSettings.Color.SpecifiedColor)
  return tint or line
end

local WIDGETS = {
  Border = function(w)
    if brush(w.Background, true) then w:SetBrush(w.Background) end
    local c = w.BrushColor
    if mono(c, true) then w:SetBrushColor(c) end
  end,
  Image = function(w)
    if brush(w.Brush, true) then w:SetBrush(w.Brush) end
    local c = w.ColorAndOpacity
    if mono(c, true) then w:SetColorAndOpacity(c) end
  end,
  TextBlock = function(w)
    if mono(w.ColorAndOpacity.SpecifiedColor) then w:SetColorAndOpacity(w.ColorAndOpacity) end
  end,
}

local warned = {}
local function try(what, fn, arg)
  local ok, e = pcall(fn, arg)
  if not ok and not warned[what] then warned[what] = true; DCT.warn("%s: could not recolour: %s", what, tostring(e)) end
end

-- Searching for widgets and recolouring them all at once stalls the game, so it is done in small slices:
-- one class is searched at most every 0.5 s, then at most 2 ms of its widgets are recoloured per tick.
local CLASSES = { "Border", "Image", "TextBlock" }
local list, at, turn = {}, 1, 0
local searched, styled = -1, -5
local passes, seen, busy, search, slice = 0, 0, 0, 0, 0 -- one line in the log per loaded save

local function step()
  local start = os.clock()
  if start - styled >= 5 and DCT.valid(DCT.object(STYLE)) then styled = start; try("style", style) end
  if at > #list then
    if start - searched < 0.5 then return end
    if passes == #CLASSES then
      DCT.log("first pass: %d widgets, %.0f ms recolouring, longest search %.0f ms, longest slice %.0f ms",
        seen, busy * 1000, search * 1000, slice * 1000)
      passes = passes + 1
    end
    searched = start
    turn = turn % #CLASSES + 1
    list, at = FindAllOf(CLASSES[turn]) or {}, 1
    if passes < #CLASSES then
      passes, seen, search = passes + 1, seen + #list, math.max(search, os.clock() - start)
    end
    return -- recolour from the next tick, so a search and a slice never add up
  end
  local class = CLASSES[turn]
  while at <= #list and os.clock() - start < 0.002 do
    local w = list[at]
    at = at + 1
    if DCT.valid(w) then try(class, WIDGETS[class], w) end
  end
  local took = os.clock() - start
  if passes <= #CLASSES then busy, slice = busy + took, math.max(slice, took) end
end

DCT.on("game_ready", function() list, at, turn, passes, seen, busy, search, slice = {}, 1, 0, 0, 0, 0, 0, 0 end)
DCT.on("map_loaded", function() list, at, styled = {}, 1, -5 end) -- a load destroys widgets
DCT.every(50, step)
