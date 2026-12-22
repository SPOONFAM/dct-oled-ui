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

-- the game builds and repaints UI all the time, so keep checking; only changed colours are written
DCT.every(250, function()
  try("style", style)
  for class, fn in pairs(WIDGETS) do
    for _, w in ipairs(FindAllOf(class) or {}) do
      if DCT.valid(w) then try(class, fn, w) end
    end
  end
end)
