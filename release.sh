#!/bin/zsh
# Copyright (C) 2026 Johannes Himmelreich
# SPDX-License-Identifier: GPL-2.0-or-later
# Sign, notarize and package dist/Hugin as release assets in ./release/<name>/.
#
# Usage: release.sh [--no-notarize] LABEL        e.g. release.sh test2
#   HUGIN_SIGN_ID          a "Developer ID Application" identity in the keychain
#   HUGIN_NOTARY_PROFILE   a notarytool keychain profile (not needed with --no-notarize)
#
# Steps: copy dist/Hugin; sign every Mach-O file, then each app (hardened runtime,
# secure timestamp); check and stitch-test the signed copy; notarize the apps and
# staple them; tarball; DMG built from the tarball; sign, notarize and staple the
# DMG; copy Hugin out of the DMG with a quarantine flag set and test that copy;
# write .sha256 files and BUILD-INFO.txt. Notary logs go to release/<name>.logs/.
# --no-notarize stops short of Apple: the result is signed but Gatekeeper rejects it.
set -euo pipefail

ROOT=${0:A:h}
die() { print -ru2 -- "release.sh: $*"; exit 1 }

NOTARIZE=1
if [[ ${1:-} == --no-notarize ]]; then NOTARIZE=0; shift; fi
(( $# == 1 )) || { print -u2 "usage: release.sh [--no-notarize] LABEL"; exit 2 }
LABEL=$1
[[ $LABEL =~ '^[A-Za-z0-9._-]+$' ]] || die "LABEL may hold only letters, digits, '.', '_' and '-'"
ID=${HUGIN_SIGN_ID:?set HUGIN_SIGN_ID to a Developer ID Application identity}
security find-identity -v -p codesigning | grep -qF "\"$ID\"" || die "no valid identity \"$ID\""
[[ $ID == "Developer ID Application: "* ]] || die "HUGIN_SIGN_ID is not a Developer ID Application identity"
if (( NOTARIZE )); then PROFILE=${HUGIN_NOTARY_PROFILE:?set HUGIN_NOTARY_PROFILE}; fi

# --- Provenance: a clean tree, and a bundle built from a commit with the same build inputs ---
BUNDLE=$ROOT/dist/Hugin
INFO=$BUNDLE/BUILD-INFO.txt
[[ -f $INFO ]] || die "no $INFO: run build.sh"
[[ -z $(git -C $ROOT status --porcelain --untracked-files=no) ]] || die "the work tree has uncommitted changes"
BUILT=$(sed -n 's/^Build commit: \([0-9a-f]\{40\}\)$/\1/p' $INFO)
[[ -n $BUILT ]] || die "BUILD-INFO.txt names no clean build commit: run build.sh on a clean tree"
git -C $ROOT diff --quiet $BUILT HEAD -- build.sh patches stitch-pano \
  || die "build.sh, patches/ or stitch-pano changed since the build ($BUILT): run build.sh"
cmp -s $ROOT/stitch-pano $BUNDLE/stitch-pano || die "dist/Hugin/stitch-pano differs from ./stitch-pano"

VER=$(sed -n 's/^Hugin \([^;]*\);.*/\1/p' $INFO)
MACOS=$(sed -n 's/.*deployment target \([0-9]*\).*/\1/p' $INFO)
[[ -n $VER && -n $MACOS ]] || die "cannot read the version or deployment target from $INFO"
NAME=Hugin-$VER-arm64-macOS$MACOS-$LABEL
OUT=$ROOT/release/$NAME
LOGS=$ROOT/release/$NAME.logs
[[ ! -e $OUT && ! -e $LOGS ]] || die "$OUT or $LOGS exists"
mkdir -p $OUT $LOGS
WORK=$(mktemp -d ${TMPDIR:-/tmp}/hugin-release.XXXXXX)
MNT=$WORK/mnt
cleanup() {
  [[ -d $MNT ]] && hdiutil detach -quiet $MNT 2>/dev/null
  if (( ${OK:-0} )); then rm -rf $WORK; else print -u2 "release.sh: failed; work folder kept: $WORK"; fi
}
trap cleanup EXIT
print "release: $NAME (built from $BUILT)"

# --- Sign a copy: every Mach-O file, then each app ---
STAGE=$WORK/stage
mkdir $STAGE
ditto $BUNDLE $STAGE/Hugin          # ditto keeps the tools_mac symlinks
xattr -cr $STAGE/Hugin
machos=()
while IFS= read -r -d '' f; do
  magic=$(head -c 4 "$f" | xxd -p)
  if [[ $magic == (cffaedfe|cafebabe) ]]; then machos+=("$f"); fi
done < <(find $STAGE/Hugin -type f -print0)
(( ${#machos} > 0 )) || die "no Mach-O files found"
print "signing ${#machos} Mach-O files"
# Each file gets its own signature, so their order does not matter; the apps seal them afterwards.
print -rN -- $machos | xargs -0 -n 20 -P 8 \
  codesign --force --sign "$ID" --options runtime --timestamp
for app in $STAGE/Hugin/*.app; do
  codesign --force --sign "$ID" --options runtime --timestamp $app
done

verify_signatures() {  # verify_signatures <Hugin folder>
  local app f info
  for app in $1/*.app; do codesign --verify --deep --strict $app; done
  # Every Mach-O: Developer ID, hardened runtime, secure timestamp.
  while IFS= read -r -d '' f; do
    [[ $(head -c 4 "$f" | xxd -p) == (cffaedfe|cafebabe) ]] || continue
    info=$(codesign -d --verbose=2 "$f" 2>&1)
    [[ $info == *"Authority=Developer ID Application: "* && $info == *"(runtime)"* \
       && $info == *$'\nTimestamp='* ]] || die "bad signature: $f"
  done < <(find $1 -type f -print0)
}
verify_signatures $STAGE/Hugin
python3 -I $ROOT/check-bundle.py $STAGE/Hugin
$ROOT/test/stitch-test.sh $STAGE/Hugin

# --- Notarization ---
notarize() {  # notarize <file> <log name>
  local json id st
  print "notarizing ${1:t} (this takes a few minutes)"
  json=$(xcrun notarytool submit $1 --keychain-profile $PROFILE --wait --output-format json) || true
  print -r -- $json > $LOGS/$2-submit.json
  read -r id st < <(print -r -- $json | python3 -I -c '
import json, sys
try: d = json.load(sys.stdin)
except ValueError: d = {}
print(d.get("id") or "-", d.get("status") or "-")')
  if [[ $id != - ]]; then
    xcrun notarytool log $id --keychain-profile $PROFILE $LOGS/$2-log.json || true
  fi
  [[ $st == Accepted ]] || die "notarization of ${1:t}: status $st; see $LOGS"
  if [[ -f $LOGS/$2-log.json ]]; then
    python3 -I -c '
import json, sys
issues = json.load(open(sys.argv[1])).get("issues") or []
for i in issues: print("  notary:", i.get("severity"), i.get("path"), i.get("message"))' $LOGS/$2-log.json
  fi
}

if (( NOTARIZE )); then
  ditto -c -k --keepParent $STAGE/Hugin $WORK/apps.zip
  notarize $WORK/apps.zip apps
  for app in $STAGE/Hugin/*.app; do
    xcrun stapler staple -q $app
    xcrun stapler validate -q $app
  done
fi

# --- Tarball, then the DMG from the tarball, so both hold the same build ---
TARBALL=$OUT/$NAME.tar.xz
COPYFILE_DISABLE=1 tar -C $STAGE -cJf $TARBALL Hugin
tar -tJf $TARBALL | grep -q '/\._' && die "the tarball holds AppleDouble (._) files"
DMGSRC=$WORK/dmg
mkdir $DMGSRC
tar -C $DMGSRC -xJf $TARBALL
ln -s /Applications $DMGSRC/Applications
DMG=$OUT/$NAME.dmg
hdiutil create -quiet -volname "Hugin $VER" -srcfolder $DMGSRC -format UDZO $DMG
codesign --sign "$ID" --timestamp $DMG
if (( NOTARIZE )); then
  notarize $DMG dmg
  xcrun stapler staple -q $DMG
  xcrun stapler validate -q $DMG
  spctl --assess --type open --context context:primary-signature --verbose=2 $DMG
fi

# --- Check what a user gets: mount the DMG, copy Hugin out, test the copy ---
# With notarization, the DMG gets a quarantine flag first, as a browser download would,
# so the copy carries it and Gatekeeper judges every tool the stitch test runs.
CHECK=$WORK/check
mkdir $CHECK $MNT
cp $DMG $WORK/download.dmg
if (( NOTARIZE )); then
  xattr -w com.apple.quarantine "0081;$(printf %x $(date +%s));Safari;$(uuidgen)" $WORK/download.dmg
fi
hdiutil attach -quiet -nobrowse -readonly -mountpoint $MNT $WORK/download.dmg
[[ $(ls $MNT | tr '\n' ' ') == "Applications Hugin " ]] || die "unexpected DMG contents: $(ls $MNT)"
ditto $MNT/Hugin $CHECK/Hugin
hdiutil detach -quiet $MNT
rmdir $MNT
if (( NOTARIZE )); then
  xattr -p com.apple.quarantine $CHECK/Hugin/Hugin.app >/dev/null \
    || die "the copy from the DMG carries no quarantine flag, so the check would prove nothing"
fi
verify_signatures $CHECK/Hugin
python3 -I $ROOT/check-bundle.py $CHECK/Hugin
if (( NOTARIZE )); then
  for app in $CHECK/Hugin/*.app; do
    spctl --assess --type execute --verbose=2 $app
    xcrun stapler validate -q $app
  done
fi
$ROOT/test/stitch-test.sh $CHECK/Hugin

# --- Checksums and build manifest ---
cp $INFO $OUT/BUILD-INFO.txt
(cd $OUT && for f in $NAME.dmg $NAME.tar.xz; do shasum -a 256 $f > $f.sha256; done)
OK=1
(( NOTARIZE )) || print "NOT NOTARIZED: Gatekeeper rejects these files; for testing only."
print "Done: $OUT"
ls -l $OUT
