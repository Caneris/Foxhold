-- Converts one sprite to indexed colour with a fixed palette (no dithering)
-- and saves a copy; the input file is never written.
--
-- Params (--script-param, before --script):
--   input    source .ase/.aseprite
--   palette  palette file (.aseprite, .gpl, ...): 16 opaque colours,
--            optionally plus one fully transparent entry
--   output   target file (copy)
--   preview  optional PNG: first frame of the "idle" tag, scaled
--   scale    preview scale (default 4)
--   fit      fitCriteria for the colour match (default "cielab")

local p = app.params
local function fail(msg)
  print("[index_to_palette] ERROR " .. msg)
  os.exit(1)
end
if not p.input or not p.palette or not p.output then
  fail("need --script-param input=... palette=... output=...")
end

-- load the palette (fromFile, else via the palette sprite)
local ok, pal = pcall(function() return Palette{ fromFile = p.palette } end)
if not ok or pal == nil or #pal == 0 then
  local palSpr = app.open(p.palette)
  if not palSpr then fail("cannot open palette " .. p.palette) end
  pal = Palette(palSpr.palettes[1])
  palSpr:close()
end

-- count opaque colours and find the transparent entry
local opaque, transparentIndex = 0, nil
for i = 0, #pal - 1 do
  if pal:getColor(i).alpha == 0 then
    transparentIndex = transparentIndex or i
  else
    opaque = opaque + 1
  end
end
if opaque ~= 16 then fail("palette has " .. opaque .. " opaque colours, expected 16") end

local spr = app.open(p.input)
if not spr then fail("cannot open " .. p.input) end
app.activeSprite = spr

if spr.colorMode == ColorMode.INDEXED then
  app.command.ChangePixelFormat{ ui = false, format = "rgb" }
end
spr:setPalette(pal)
if transparentIndex then spr.transparentColor = transparentIndex end
-- no "dithering" parameter: plain nearest colour
app.command.ChangePixelFormat{
  ui = false, format = "indexed", rgbmap = "rgb5a3", fitCriteria = p.fit or "cielab",
}
spr:saveCopyAs(p.output)

if p.preview and p.preview ~= "" then
  local frame = 1
  for _, tag in ipairs(spr.tags) do
    if tag.name:lower() == "idle" then frame = tag.fromFrame.frameNumber break end
  end
  local img = Image(spr.spec)
  img:drawSprite(spr, frame)
  local s = tonumber(p.scale or "4")
  img:resize(img.width * s, img.height * s)
  img:saveAs{ filename = p.preview, palette = spr.palettes[1] }
end

print(string.format("[index_to_palette] %s -> %s (%d frames, %d tags)",
  app.fs.fileName(p.input), p.output, #spr.frames, #spr.tags))
spr:close()
