-- Copyright (C) 2026 Johannes Himmelreich
-- SPDX-License-Identifier: GPL-2.0-or-later
-- Offline test: runs hugin_stitch.lua's export callbacks against a mock
-- darktable module. Usage: lua mock_test.lua <hugin_stitch.lua> <stitch-pano> <src dir> <tmp dir> <img>...
-- For a camera outside stitch-pano's table, set HUGIN_STITCH_LENSFUN_DIR=darktable/test/lensfun
-- (it lists "Test Camera A" once and "Test Camera B" with two crop factors).
-- MOCK_MAKER=<text> is the images' exif_maker; MOCK_EXPECT=<text> expects a failure whose message holds the text.
local lua_file, script, srcdir, tmp = arg[1], arg[2], arg[3], arg[4]
local imgs = { table.unpack(arg, 5) }
local storage, prefs, printed, imported = nil, { ["hugin_stitch/script"] = script }, {}, {}
local function widget(kind) return function(t) t.kind = kind; return t end end
package.loaded.darktable = {
  preferences = {
    register = function() end,
    read = function(ns, k) return prefs[ns .. "/" .. k] or false end,
    write = function(ns, k, _, v) prefs[ns .. "/" .. k] = v end,
  },
  new_widget = widget,
  print = function(s) print("dt.print: " .. s); printed[#printed + 1] = s end,
  configuration = { tmp_dir = tmp },
  control = { execute = function(cmd) local ok, how, n = os.execute(cmd); return how == "exit" and n * 256 or 1 end },
  database = { import = function(p) imported[#imported + 1] = p; return { filename = p:match("[^/]+$") } end },
  register_storage = function(ns, label, store, finalize, supported, init, w)
    storage = { store = store, finalize = finalize, supported = supported, init = init, widget = w }
  end,
}
dofile(lua_file)
assert(storage.supported(nil, { extension = "tif" }) == true)
assert(storage.supported(nil, { extension = "jpg" }) == false)
local extra = {}
assert(#storage.init(nil, { bpp = 8 }, { 1, 2 }, true, extra) == 0 and extra.abort)
assert(#storage.init(nil, { bpp = 16 }, { 1 }, true, extra) == 0 and extra.abort)
local images = {}
for i, f in ipairs(imgs) do images[i] = { path = srcdir, filename = f:gsub("%.tif$", ".RAF"), exif_maker = os.getenv("MOCK_MAKER") } end
assert(#storage.init(nil, { bpp = 16 }, images, true, extra) == #imgs and not extra.abort)
-- darktable exports into tmp_dir; copy the test TIFFs there as the "exports"
-- a partial export is refused and its files removed
local part = tmp .. "/partial.tif"
assert(os.execute("touch '" .. part .. "'"))
storage.init(nil, { bpp = 16 }, { 1, 2, 3 }, true, extra)
storage.store(nil, 1, nil, part, 1, 3, true, extra)
storage.finalize(nil, { [1] = part }, extra)
assert(io.open(part) == nil and printed[#printed]:match("only 1 of 3"))
assert(#storage.init(nil, { bpp = 16 }, images, true, extra) == #imgs)
-- store reports in reverse to check that order follows the export number, not the path
local tbl = {}
for i = #imgs, 1, -1 do local f = imgs[i]
  -- names that sort in reverse, so a sort by path would pick the wrong first image
  local dst = tmp .. "/" .. string.format("%02d", #imgs - i) .. "-" .. f
  local function q(x) return "'" .. x:gsub("'", "'\\''") .. "'" end
  assert(os.execute("cp " .. q(srcdir .. "/" .. f) .. " " .. q(dst)))
  tbl[images[i]] = dst
  storage.store(nil, images[i], nil, dst, i, #imgs, true, extra)
end
if os.getenv("MOCK_SIGNAL") then  -- a command killed by SIGTERM: wait status 15
  package.loaded.darktable.control.execute = function() return 15 end
end
storage.finalize(nil, tbl, extra)
if os.getenv("MOCK_SIGNAL") then
  assert(not imported[1] and printed[#printed]:match("stopped by signal 15"))
  for _, dst in pairs(tbl) do assert(io.open(dst) == nil, "export not cleaned up: " .. dst) end
  print("signal case ok"); os.exit(0)
end
if os.getenv("MOCK_EXPECT") then  -- a failure whose message holds this text
  assert(not imported[1] and printed[#printed]:find(os.getenv("MOCK_EXPECT"), 1, true), printed[#printed])
  for _, dst in pairs(tbl) do assert(io.open(dst) == nil, "export not cleaned up: " .. dst) end
  print("expected failure ok"); os.exit(0)
end
print("imported: " .. (imported[1] or "none"))
if imported[1] then
  local first = imgs[1]:gsub("%.tif$", "")
  assert(imported[1]:match("/" .. first .. "%-"), "first image is not the first selected")
end
for _, dst in pairs(tbl) do assert(io.open(dst) == nil, "export not cleaned up: " .. dst) end
os.exit(imported[1] and 0 or 1)
