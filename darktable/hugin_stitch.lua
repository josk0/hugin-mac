-- Copyright (C) 2026 Johannes Himmelreich
-- SPDX-License-Identifier: GPL-2.0-or-later
--[[
hugin_stitch: darktable export target "stitch panorama (Hugin)".

Exports the selected images as 16-bit TIFF, stitches them with stitch-pano
(control points, optimisation and blending with the self-contained Hugin
bundle), and imports the panorama next to the first source image.

Install: see ../README.md ("darktable"). Needs no lua-scripts library.
Settings: darktable preferences > Lua options > "stitch-pano script"; needed
only when Hugin is in neither ~/Applications/Hugin nor /Applications/Hugin.
]]

local dt = require "darktable"

local NS = "hugin_stitch"
local HOME = os.getenv("HOME") or ""

-- where the Hugin folder usually sits: a local build, then a copy from the DMG
local SCRIPTS = {
  HOME .. "/Applications/Hugin/stitch-pano",
  "/Applications/Hugin/stitch-pano",
}

dt.preferences.register(NS, "script", "file",
  "hugin stitch: stitch-pano script",
  "path to stitch-pano in the Hugin folder; when that file is missing, "
    .. "~/Applications/Hugin and /Applications/Hugin are searched",
  SCRIPTS[1])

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
  local last
  for line in f:lines() do
    if line:match("^stitch%-pano: ") and not line:match("^stitch%-pano: log:") then
      msg = line:gsub("^stitch%-pano: ", "")
    end
    if line:match("%S") then last = line end
  end
  msg = msg or last   -- e.g. the shell's "permission denied"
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
  extra.abort, extra.order, extra.expected = nil, {}, #images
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
  extra.order[filename] = number   -- export order = selection order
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
  if #files ~= extra.expected then
    dt.print(string.format("stitch panorama: only %d of %d images exported", #files, extra.expected))
    cleanup()
    return
  end
  -- image 0 (position anchor, metadata donor, output name) is the first selected
  table.sort(files, function(a, b)
    return (extra.order[a.path] or math.huge) < (extra.order[b.path] or math.huge)
  end)

  local script = dt.preferences.read(NS, "script", "file")
  if script == "" or not exists(script) then
    for _, s in ipairs(SCRIPTS) do
      if exists(s) then script = s break end
    end
  end
  if script == "" or not exists(script) then
    dt.print("stitch panorama: stitch-pano not found; set it in preferences > Lua options")
    cleanup()
    return
  end

  -- <first>-<last>_pano.tif in the first image's folder; skip names in use,
  -- also by a leftover darktable sidecar (<name>.xmp). stitch-pano itself
  -- never writes over a file (exit 7 if the name was taken meanwhile).
  local first, last = files[1].image, files[#files].image
  local stem = first.path .. "/" .. basename_noext(first.filename) .. "-"
    .. basename_noext(last.filename) .. "_pano"
  local out, n = stem .. ".tif", 1
  while exists(out) or exists(out .. ".xmp") do
    out = stem .. "_" .. n .. ".tif"
    n = n + 1
  end

  -- one log per run; removed on success
  local log = string.format("%s/hugin_stitch-%d-%d.log", dt.configuration.tmp_dir,
    os.time(), math.random(1000000))
  local args = {}
  for _, f in ipairs(files) do args[#args + 1] = q(f.path) end
  local cmd = q(script) .. (review.value and " --review" or "") .. " -o " .. q(out)
    .. " " .. table.concat(args, " ") .. " > " .. q(log) .. " 2>&1"

  dt.print(review.value
    and "stitch panorama: review in Hugin, then save (cmd-S) and quit Hugin"
    or string.format("stitch panorama: stitching %d images...", #files))
  -- system() wait status: 0 success, -1 not run, low 7 bits a signal, else exit code << 8
  local ok, status = pcall(dt.control.execute, cmd)
  cleanup()
  if not ok or status ~= 0 then
    local why
    if not ok then why = "could not run: " .. tostring(status)
    elseif status == -1 then why = "could not start the shell"
    elseif status & 127 ~= 0 then why = "stopped by signal " .. (status & 127)
    else why = string.format("exit %d: %s", status >> 8, last_message(log) or "no message") end
    dt.print(string.format("stitch panorama failed (%s); log: %s", why, log))
    return
  end
  os.remove(log)
  local imported, pano = pcall(dt.database.import, out)
  if imported and pano then
    dt.print("stitch panorama: imported " .. pano.filename)
  else
    dt.print(string.format("stitch panorama: stitched but not imported (%s): %s",
      imported and "no image" or tostring(pano), out))
  end
end

dt.register_storage(NS, "stitch panorama (Hugin)", store, finalize, supported, initialize,
  dt.new_widget("box") { orientation = "vertical", review })
