#!/usr/bin/env python3
# Copyright (C) 2026 Johannes Himmelreich
# SPDX-License-Identifier: GPL-2.0-or-later
"""Check that every Mach-O file in a folder of .app bundles is self-contained.

For each Mach-O image (found by magic bytes, not by name or mode):
- every LC_LOAD/WEAK/REEXPORT dylib must be a system library (/usr/lib, /System)
  or resolve, via @executable_path or @loader_path, to an existing file inside the
  same .app bundle; @rpath and other absolute paths are errors;
- no LC_RPATH at all (the build strips them; dependencies must not need one);
- the architecture must be arm64, and the image must state a minimum macOS;
- every symlink must be relative and resolve to an existing file inside the root.
@executable_path is resolved against the app's Contents/MacOS, which is right for
the flat layout Hugin builds (all executables of an app in Contents/MacOS).
Reports the highest nominal minimum macOS. Exit 1 on any error; unreadable files fail.
With --strip-rpaths, first deletes every LC_RPATH: once all dependencies are
@executable_path/@loader_path, runpaths are dead weight, and absolute ones point
into Homebrew or the build tree. Signatures must be renewed afterwards.
Usage: check-bundle.py [--strip-rpaths] <folder with .app bundles>
"""
import os
import re
import subprocess
import sys

MACHO_MAGIC = {b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca",
               b"\xfe\xed\xfa\xcf", b"\xfe\xed\xfa\xce"}
LOAD_CMDS = {"LC_LOAD_DYLIB", "LC_LOAD_WEAK_DYLIB", "LC_REEXPORT_DYLIB", "LC_LAZY_LOAD_DYLIB",
             "LC_LOAD_UPWARD_DYLIB"}


def is_macho(path):
    with open(path, "rb") as f:  # an unreadable file is an error, not "not Mach-O"
        return f.read(4) in MACHO_MAGIC


def load_commands(path):
    """Yield (cmd, fields) for each load command in `otool -l` output."""
    out = subprocess.run(["otool", "-l", path], capture_output=True, text=True, check=True).stdout
    cmd, fields = None, {}
    for line in out.splitlines():
        line = line.strip()
        if line.startswith("Load command"):
            if cmd:
                yield cmd, fields
            cmd, fields = None, {}
        elif line.startswith("cmd "):
            cmd = line.split(None, 1)[1]
        else:
            m = re.match(r"(name|path|minos|version|platform)\s+(.*?)(\s+\(offset \d+\))?$", line)
            if m:
                fields[m.group(1)] = m.group(2)
    if cmd:
        yield cmd, fields


def app_of(path):
    m = re.match(r"(.*\.app)/", path)  # innermost .app
    return m.group(1) if m else None


def strip_rpaths(path):
    for cmd, f in list(load_commands(path)):
        if cmd == "LC_RPATH":
            subprocess.run(["install_name_tool", "-delete_rpath", f["path"], path],
                           check=True, capture_output=True)


def raise_error(err):
    raise err


def main(root, strip=False):
    root = os.path.realpath(root)
    errors, minos, images = [], set(), 0
    # does not follow symlinked dirs; scan errors are fatal
    for dirpath, dirs, files in os.walk(root, onerror=raise_error):
        for name in dirs + files:
            path = os.path.join(dirpath, name)
            if os.path.islink(path):
                rel = os.path.relpath(path, root)
                target = os.readlink(path)
                real = os.path.realpath(path)
                if os.path.isabs(target):
                    errors.append(f"{rel}: absolute symlink -> {target}")
                elif not os.path.exists(real):
                    errors.append(f"{rel}: dangling symlink -> {target}")
                elif not real.startswith(root + "/"):
                    errors.append(f"{rel}: symlink leaves the root -> {real}")
        for name in files:
            path = os.path.join(dirpath, name)
            if os.path.islink(path) or not is_macho(path):
                continue
            images += 1
            if strip:
                strip_rpaths(path)
            rel = os.path.relpath(path, root)
            app = app_of(path)
            if app is None:
                errors.append(f"{rel}: Mach-O outside any .app")
                continue
            archs = subprocess.run(["lipo", "-archs", path], capture_output=True, text=True, check=True).stdout.split()
            if archs != ["arm64"]:
                errors.append(f"{rel}: architectures {archs}")
            image_min = None
            for cmd, f in load_commands(path):
                if cmd == "LC_BUILD_VERSION" and "minos" in f:
                    image_min = f["minos"]
                elif cmd == "LC_VERSION_MIN_MACOSX" and "version" in f:
                    image_min = f["version"]
                elif cmd == "LC_RPATH":
                    errors.append(f"{rel}: LC_RPATH {f.get('path')}")
                elif cmd in LOAD_CMDS:
                    dep = f["name"]
                    if dep.startswith(("/usr/lib/", "/System/")):
                        continue
                    if dep.startswith("@executable_path/"):
                        target = os.path.join(app, "Contents/MacOS", dep[len("@executable_path/"):])
                    elif dep.startswith("@loader_path/"):
                        target = os.path.join(dirpath, dep[len("@loader_path/"):])
                    else:
                        errors.append(f"{rel}: unbundled dependency {dep}")
                        continue
                    real = os.path.realpath(target)
                    if not os.path.isfile(real):
                        errors.append(f"{rel}: missing {dep}")
                    elif not real.startswith(os.path.realpath(app) + "/"):
                        errors.append(f"{rel}: {dep} resolves outside its app: {real}")
            if image_min is None:
                errors.append(f"{rel}: no minimum macOS version")
            else:
                minos.add(image_min)
    for e in errors:
        print("ERROR", e)
    vers = sorted(minos, key=lambda v: [int(x) for x in v.split(".")])
    print(f"{images} Mach-O images checked, {len(errors)} errors; nominal minimum macOS: {vers[-1] if vers else '?'}")
    return 1 if errors or images == 0 else 0


if __name__ == "__main__":
    args = sys.argv[1:]
    strip = "--strip-rpaths" in args
    args = [a for a in args if a != "--strip-rpaths"]
    if len(args) != 1:
        sys.exit(__doc__)
    sys.exit(main(args[0], strip))
