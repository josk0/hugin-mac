--[[
hugin_stitch: darktable export target "stitch panorama (Hugin)".

Exports the selected images as 16-bit TIFF, stitches them with stitch-pano
(control points, optimisation and blending with the self-contained Hugin
bundle), and imports the panorama next to the first source image.

Install: see ../README.md ("darktable"). Needs no lua-scripts library.
Settings: darktable preferences > Lua options > "stitch-pano script".
]]

local dt = require "darktable"

local NS = "hugin_stitch"
local HOME = os.getenv("HOME") or ""

dt.preferences.register(NS, "script", "file",
  "hugin stitch: stitch-pano script",
  "path to stitch-pano, from the hugin-mac build",
  HOME .. "/Applications/Hugin/stitch-pano")

-- shell-quote one argument
local function q(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function basename_noext(path)
  local s = (path:match("([^/]+)$") or path):gsub("%.[^.]*$", "")
  return s
end

local function exists(path)
  local f = io.open(path, "r")
  if f then f:close() return true end
  return false
end

-- last line starting with "stitch-pano:" in the log, for the error toast
local function last_message(log)
  local msg
  local f = io.open(log, "r")
  if not f then return nil end
  for line in f:lines() do
    if line:match("^stitch%-pano: ") and not line:match("^stitch%-pano: log:") then
      msg = line:gsub("^stitch%-pano: ", "")
    end
  end
  f:close()
  return msg
end

local review = dt.new_widget("check_button") {
  label = "review in Hugin before stitching",
  tooltip = "opens the prepared project in Hugin; save it (cmd-S) and quit Hugin to stitch",
  value = dt.preferences.read(NS, "review", "bool"),
  clicked_callback = function(w) dt.preferences.write(NS, "review", "bool", w.value) end,
}

local function supported(storage, format)
  return format.extension == "tif"
end

local function initialize(storage, format, images, high_quality, extra)
  extra.abort = nil
  if format.bpp ~= 16 then
    dt.print("stitch panorama: set the TIFF bit depth to 16 bit")
    extra.abort = true
    return {}
  end
  if #images < 2 then
    dt.print("stitch panorama: select at least two images")
    extra.abort = true
    return {}
  end
  return images
end

local function store(storage, image, format, filename, number, total, high_quality, extra)
  dt.print(string.format("stitch panorama: exported %d of %d", number, total))
end

local function finalize(storage, image_table, extra)
  if extra.abort then return end
  local files = {}
  for image, path in pairs(image_table) do
    files[#files + 1] = { image = image, path = path }
  end
  local function cleanup()
    for _, f in ipairs(files) do os.remove(f.path) end
  end
  if #files < 2 then
    dt.print("stitch panorama: fewer than two images exported")
    cleanup()
    return
  end
  table.sort(files, function(a, b) return a.path < b.path end)

  local script = dt.preferences.read(NS, "script", "file")
  if script == "" or not exists(script) then
    dt.print("stitch panorama: stitch-pano not found; set it in preferences > Lua options")
    cleanup()
    return
  end

  -- <first>-<last>_pano.tif in the first image's folder, never overwriting
  local first, last = files[1].image, files[#files].image
  local stem = first.path .. "/" .. basename_noext(first.filename) .. "-"
    .. basename_noext(last.filename) .. "_pano"
  local out, n = stem .. ".tif", 1
  while exists(out) do
    out = stem .. "_" .. n .. ".tif"
    n = n + 1
  end

  local log = dt.configuration.tmp_dir .. "/hugin_stitch.log"
  local args = {}
  for _, f in ipairs(files) do args[#args + 1] = q(f.path) end
  local cmd = q(script) .. (review.value and " --review" or "") .. " -o " .. q(out)
    .. " " .. table.concat(args, " ") .. " > " .. q(log) .. " 2>&1"

  dt.print(string.format("stitch panorama: stitching %d images...", #files))
  local status = dt.control.execute(cmd)   -- system(): wait status
  local code = (status or -1) // 256
  cleanup()

  if code ~= 0 or not exists(out) then
    dt.print(string.format("stitch panorama failed (%d): %s; log: %s",
      code, last_message(log) or "no message", log))
    return
  end
  local pano = dt.database.import(out)
  if pano then
    dt.print("stitch panorama: imported " .. pano.filename)
  else
    dt.print("stitch panorama: stitched, but import failed: " .. out)
  end
end

dt.register_storage(NS, "stitch panorama (Hugin)", store, finalize, supported, initialize,
  dt.new_widget("box") { orientation = "vertical", review })
