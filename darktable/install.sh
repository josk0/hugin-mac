#!/bin/zsh
# Install the darktable export target "stitch panorama (Hugin)" on this Mac:
# copy hugin_stitch.lua into darktable's Lua folder and load it from luarc.
# Needs stitch-pano in the installed Hugin folder (build.sh puts it there).
set -euo pipefail
CONFIG=${DARKTABLE_CONFIG_DIR:-$HOME/.config/darktable}
[[ -d $CONFIG ]] || { print -u2 "no darktable config in $CONFIG"; exit 1 }
mkdir -p $CONFIG/lua
install -m 644 ${0:A:h}/hugin_stitch.lua $CONFIG/lua/hugin_stitch.lua
touch $CONFIG/luarc
grep -qx 'require "hugin_stitch"' $CONFIG/luarc || print 'require "hugin_stitch"' >> $CONFIG/luarc
[[ -x $HOME/Applications/Hugin/stitch-pano ]] \
  || print -u2 "warning: no ~/Applications/Hugin/stitch-pano; set the path in darktable's Lua options"
print "installed; restart darktable"
