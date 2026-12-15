-- Copyright (C) 2026 Johannes Himmelreich
-- SPDX-License-Identifier: GPL-2.0-or-later
--[[
hugin_stitch: darktable export target "stitch panorama (Hugin)".

Exports the selected images as 16-bit TIFF, stitches them with stitch-pano
(control points, optimisation and blending with the self-contained Hugin
bundle), and imports the panorama next to the first source image.

Install: see ../README.md ("Panoramas from darktable"); use: README.md here. Needs no lua-scripts library.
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

-- Crop factor of a camera from the lensfun database that darktable ships, for
-- cameras stitch-pano's own table lacks. model is the EXIF Model; maker (may be
-- nil) only decides between entries of the same model. Returns nil when the
-- camera is not listed or its entries disagree.
local function lensfun_dirs()
  local dirs = {}
  local env = os.getenv("HUGIN_STITCH_LENSFUN_DIR")   -- for tests
  if env and env ~= "" then return { env } end
  dirs[#dirs + 1] = HOME .. "/.local/share/lensfun/updates"   -- lensfun-update-data
  -- darktable puts <its share folder>/darktable/lua on package.path
  for entry in package.path:gmatch("[^;]+") do
    local share = entry:match("^(.*/share)/darktable/lua/")
    if share then dirs[#dirs + 1] = share .. "/lensfun" end
  end
  for _, d in ipairs { "/Applications/darktable.app/Contents/Resources/share/lensfun",
      HOME .. "/Applications/darktable.app/Contents/Resources/share/lensfun",
      "/opt/homebrew/share/lensfun", "/usr/local/share/lensfun" } do
    dirs[#dirs + 1] = d
  end
  return dirs
end

local function lensfun_crop(model, maker)
  local function norm(s) return (s:gsub("&amp;", "&"):gsub("^%s+", ""):gsub("%s+$", "")):lower() end
  model, maker = norm(model), maker and maker ~= "" and norm(maker) or nil
  for _, dir in ipairs(lensfun_dirs()) do
    local p = io.popen("cat " .. q(dir) .. "/version_*/*.xml " .. q(dir) .. "/*.xml 2>/dev/null")
    local xml = p and p:read("a") or ""
    if p then p:close() end
    local all, same_maker = {}, {}
    for cam in xml:gmatch("<camera>(.-)</camera>") do
      local crop = tonumber(cam:match("<cropfactor>%s*([%d.]+)%s*</cropfactor>"))
      local hit = false
      for m in cam:gmatch("<model>([^<]*)</model>") do hit = hit or norm(m) == model end
      if hit and crop and crop > 0 then
        all[#all + 1] = crop
        for m in cam:gmatch("<maker[^>]*>([^<]*)</maker>") do
          if maker and norm(m) == maker then same_maker[#same_maker + 1] = crop break end
        end
      end
    end
    local found = #same_maker > 0 and same_maker or all
    if #found > 0 then
      local lo, hi = math.min(table.unpack(found)), math.max(table.unpack(found))
      if hi / lo > 1.02 then return nil end   -- entries disagree: do not guess
      return found[1]
    end
  end
  return nil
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
  local function run(crop)
    local cmd = q(script) .. (review.value and " --review" or "")
      .. (crop and string.format(" --crop %.4f", crop) or "") .. " -o " .. q(out)
      .. " " .. table.concat(args, " ") .. " > " .. q(log) .. " 2>&1"
    return pcall(dt.control.execute, cmd)
  end

  dt.print(review.value
    and "stitch panorama: review in Hugin, then save (cmd-S) and quit Hugin"
    or string.format("stitch panorama: stitching %d images...", #files))
  -- system() wait status: 0 success, -1 not run, low 7 bits a signal, else exit code << 8
  local ok, status = run()
  -- A camera that stitch-pano's table lacks (exit 3, before any stitching):
  -- take its crop factor from darktable's lensfun database and run again.
  local note = ""
  if ok and status == 3 << 8 then
    local model = (last_message(log) or ""):match("^unknown camera '(.*)': pass")
    if model then
      local has_maker, maker = pcall(function() return first.exif_maker end)
      local crop = lensfun_crop(model, has_maker and maker or nil)
      if crop then
        dt.print(string.format("stitch panorama: %s, crop factor %.2f from the lens database", model, crop))
        ok, status = run(crop)
      else
        note = "; the camera is not in darktable's lens database either"
      end
    end
  end
  cleanup()
  if not ok or status ~= 0 then
    local why
    if not ok then why = "could not run: " .. tostring(status)
    elseif status == -1 then why = "could not start the shell"
    elseif status & 127 ~= 0 then why = "stopped by signal " .. (status & 127)
    else why = string.format("exit %d: %s", status >> 8, last_message(log) or "no message") end
    dt.print(string.format("stitch panorama failed (%s%s); log: %s", why, note, log))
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
