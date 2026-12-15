#!/bin/zsh
# Copyright (C) 2026 Johannes Himmelreich
# SPDX-License-Identifier: GPL-2.0-or-later
# Install the darktable export target "stitch panorama (Hugin)" on this Mac:
# copy hugin_stitch.lua into darktable's Lua folder and load it from luarc.
# Needs stitch-pano in the installed Hugin folder (it is part of every build).
set -euo pipefail
CONFIG=${DARKTABLE_CONFIG_DIR:-$HOME/.config/darktable}
[[ -d $CONFIG ]] || { print -u2 "no darktable config in $CONFIG"; exit 1 }
mkdir -p $CONFIG/lua
install -m 644 ${0:A:h}/hugin_stitch.lua $CONFIG/lua/hugin_stitch.lua
touch $CONFIG/luarc
if ! grep -qx 'require "hugin_stitch"' $CONFIG/luarc; then
  # start on a new line if luarc lacks a final newline
  [[ ! -s $CONFIG/luarc || $(tail -c 1 $CONFIG/luarc | xxd -p) == 0a ]] || print >> $CONFIG/luarc
  print 'require "hugin_stitch"' >> $CONFIG/luarc
fi
[[ -x $HOME/Applications/Hugin/stitch-pano || -x /Applications/Hugin/stitch-pano ]] \
  || print -u2 "warning: no Hugin folder in ~/Applications or /Applications; set the path to stitch-pano in darktable's Lua options"
print "installed; restart darktable"
