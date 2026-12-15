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
# DMG; copy Hugin out of a quarantined copy of the DMG and test it; unpack the
# tarball and check it; write .sha256 files and BUILD-INFO.txt.
# The assets appear in release/<name>/ only when every step passed; notary logs
# go to release/<name>.logs/. With --no-notarize the name ends in -UNNOTARIZED:
# signed, but not for distribution.
set -euo pipefail

ROOT=${0:A:h}
die() { print -ru2 -- "release.sh: $*"; exit 1 }
is_macho() { [[ $(head -c 4 "$1" | xxd -p) == (cffaedfe|cafebabe) ]] }  # check-bundle.py checks arm64

NOTARIZE=1
if [[ ${1:-} == --no-notarize ]]; then NOTARIZE=0; shift; fi
(( $# == 1 )) || { print -u2 "usage: release.sh [--no-notarize] LABEL"; exit 2 }
LABEL=$1
[[ $LABEL =~ '^[A-Za-z0-9._-]+$' ]] || die "LABEL may hold only letters, digits, '.', '_' and '-'"
ID=${HUGIN_SIGN_ID:?set HUGIN_SIGN_ID to a Developer ID Application identity}
[[ $ID =~ '^Developer ID Application: .* \(([A-Z0-9]{10})\)$' ]] \
  || die "HUGIN_SIGN_ID is not a Developer ID Application identity"
TEAM=$match[1]
identities=$(security find-identity -v -p codesigning)
[[ $identities == *"\"$ID\""* ]] || die "no valid identity \"$ID\" in the keychain"
if (( NOTARIZE )); then PROFILE=${HUGIN_NOTARY_PROFILE:?set HUGIN_NOTARY_PROFILE}; fi

# --- Provenance: a clean tree, and a bundle built from a commit with the same build inputs ---
BUNDLE=$ROOT/dist/Hugin
[[ -f $BUNDLE/BUILD-INFO.txt ]] || die "no $BUNDLE/BUILD-INFO.txt: run build.sh"
dirty=$(git -C $ROOT status --porcelain --untracked-files=no)
[[ -z $dirty ]] || die "the work tree has uncommitted changes"
HEAD=$(git -C $ROOT rev-parse HEAD)

WORK=$(mktemp -d ${TMPDIR:-/tmp}/hugin-release.XXXXXX)
MNT=$WORK/mnt
MOUNTED=0 OK=0 PART=
cleanup() {
  local st=$?
  if (( MOUNTED )); then hdiutil detach -quiet $MNT || print -u2 "release.sh: could not detach $MNT"; fi
  if (( OK )); then rm -rf $WORK; else
    [[ -n $PART && -d $PART ]] && rm -rf $PART   # only once this run has created it
    print -u2 "release.sh: failed; work folder kept: $WORK"
  fi
  return $st
}
trap cleanup EXIT

# Copy first; from here on every check reads the copy, so a rebuild meanwhile cannot mix in.
STAGE=$WORK/stage
mkdir $STAGE
ditto $BUNDLE $STAGE/Hugin          # ditto keeps the tools_mac symlinks
INFO=$STAGE/Hugin/BUILD-INFO.txt
BUILT=$(sed -n 's/^Build commit: \([0-9a-f]\{40\}\)$/\1/p' $INFO)
[[ $BUILT =~ '^[0-9a-f]{40}$' ]] || die "BUILD-INFO.txt names no clean build commit: run build.sh on a clean tree"
# Commits after the build may change docs or this script, not the build inputs.
git -C $ROOT diff --quiet $BUILT HEAD -- build.sh patches stitch-pano check-bundle.py \
  || die "build inputs changed since the build ($BUILT): run build.sh"
cmp -s $ROOT/stitch-pano $STAGE/Hugin/stitch-pano || die "dist/Hugin/stitch-pano differs from ./stitch-pano"
[[ -x $STAGE/Hugin/stitch-pano ]] || die "stitch-pano is not executable"
VER=$(sed -n 's/^Hugin \([0-9][0-9.]*\);.*/\1/p' $INFO)
MACOS=$(sed -n 's/.*deployment target \([0-9][0-9]*\)\..*/\1/p' $INFO)
[[ $VER =~ '^[0-9]+(\.[0-9]+)+$' && $MACOS =~ '^[0-9]+$' ]] \
  || die "cannot read the version or deployment target from BUILD-INFO.txt"
NAME=Hugin-$VER-arm64-macOS$MACOS-$LABEL
(( NOTARIZE )) || NAME=$NAME-UNNOTARIZED
OUT=$ROOT/release/$NAME
LOGS=$ROOT/release/$NAME.logs
mkdir -p $ROOT/release
[[ ! -e $OUT ]] || die "$OUT exists"
mkdir $ROOT/release/$NAME.part 2>/dev/null || die "$ROOT/release/$NAME.part exists: another run is going"
PART=$ROOT/release/$NAME.part
mkdir $LOGS 2>/dev/null || die "$LOGS exists: delete it"
print "release: $NAME (built from $BUILT, HEAD $HEAD)"

# Mach-O files of a tree, as a checked list (a failed find must not shorten it).
list_machos() {  # list_machos <dir> <list file>
  local f files=$WORK/files.$$
  find $1 -type f -print0 > $files
  : > $2
  while IFS= read -r -d '' f; do
    if is_macho "$f"; then print -rN -- "$f" >> $2; fi
  done < $files
  [[ -s $2 ]] || die "no Mach-O files in $1"
}

# --- Sign the copy: every Mach-O file, then each app ---
xattr -cr $STAGE/Hugin
list_machos $STAGE/Hugin $WORK/machos
print "signing $(tr -cd '\0' < $WORK/machos | wc -c | tr -d ' ') Mach-O files"
# Each file gets its own signature, so their order does not matter; the apps seal them afterwards.
xargs -0 -n 20 -P 8 codesign --force --sign "$ID" --options runtime --timestamp < $WORK/machos
for app in $STAGE/Hugin/*.app; do
  codesign --force --sign "$ID" --options runtime --timestamp $app
done

REQ="anchor apple generic and certificate leaf[subject.OU] = \"$TEAM\""
verify_signatures() {  # verify_signatures <Hugin folder>
  local app f info list=$WORK/verify.$$
  for app in $1/*.app; do codesign --verify --deep --strict -R="$REQ" $app; done
  # Every Mach-O on its own: valid, our team, hardened runtime, secure timestamp.
  list_machos $1 $list
  while IFS= read -r -d '' f; do
    codesign --verify --strict -R="$REQ" "$f" || die "bad signature: $f"
    info=$(codesign -d --verbose=2 "$f" 2>&1)
    [[ $info == *"(runtime)"* && $info == *$'\nTimestamp='* ]] \
      || die "no hardened runtime or timestamp: $f"
  done < $list
}
verify_signatures $STAGE/Hugin
python3 -I $ROOT/check-bundle.py $STAGE/Hugin
$ROOT/test/stitch-test.sh $STAGE/Hugin

# --- Notarization ---
notarize() {  # notarize <file> <log name>
  local base=$LOGS/$2 rc=0 id st
  print "notarizing ${1:t} (this takes a few minutes)"
  xcrun notarytool submit $1 --keychain-profile $PROFILE --wait --output-format json \
    > $base-submit.json 2> $base-submit.err || rc=$?
  id=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("id") or "")' \
         $base-submit.json 2>/dev/null) || id=
  st=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status") or "")' \
         $base-submit.json 2>/dev/null) || st=
  [[ -n $id ]] || die "notarytool submit failed (exit $rc), no submission ID; see $base-submit.err"
  print "  submission $id: ${st:-no status} (notarytool exit $rc)"
  # Fetch the log even on success: it lists warnings.
  if xcrun notarytool log $id --keychain-profile $PROFILE $base-log.json > /dev/null 2> $base-log.err; then
    python3 -I -c '
import json, sys
for i in json.load(open(sys.argv[1])).get("issues") or []:
    print("  notary:", i.get("severity"), i.get("path"), i.get("message"))' $base-log.json \
      || print -u2 "release.sh: could not read $base-log.json"
  else
    print -u2 "release.sh: could not fetch the notary log; see $base-log.err"
  fi
  # Accepted is the only success. If --wait was cut off, ask: xcrun notarytool info <id>.
  [[ $st == Accepted ]] || die "notarization of ${1:t}: status ${st:-unknown}; see $LOGS"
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
TARBALL=$PART/$NAME.tar.xz
COPYFILE_DISABLE=1 tar -C $STAGE -cJf $TARBALL Hugin
tar -tJf $TARBALL > $WORK/tar-members.txt
if grep -Eq '(^|/)\._' $WORK/tar-members.txt; then die "the tarball holds AppleDouble (._) files"; fi
DMGSRC=$WORK/dmg
mkdir $DMGSRC
tar -C $DMGSRC -xJf $TARBALL
ln -s /Applications $DMGSRC/Applications
DMG=$PART/$NAME.dmg
hdiutil create -quiet -volname "Hugin $VER" -srcfolder $DMGSRC -fs HFS+ -format UDZO $DMG
codesign --sign "$ID" --timestamp $DMG
if (( NOTARIZE )); then
  notarize $DMG dmg
  xcrun stapler staple -q $DMG
  xcrun stapler validate -q $DMG
  spctl --assess --type open --context context:primary-signature --verbose=2 $DMG
fi
codesign --verify --verbose=2 -R="$REQ" $DMG

# --- Check what a user gets: mount the DMG, copy Hugin out, test the copy ---
# With notarization, the DMG gets a quarantine flag first, as a browser download would.
CHECK=$WORK/check
mkdir $CHECK $MNT
cp $DMG $WORK/download.dmg
if (( NOTARIZE )); then
  stamp=$(printf %x $(date +%s)); uuid=$(uuidgen)
  xattr -w com.apple.quarantine "0081;$stamp;Safari;$uuid" $WORK/download.dmg
fi
hdiutil attach -quiet -nobrowse -readonly -mountpoint $MNT $WORK/download.dmg
MOUNTED=1
top=$(ls -A $MNT | grep -v '^\.' | tr '\n' ' ')
[[ $top == "Applications Hugin " ]] || die "unexpected DMG contents: $top"
[[ -L $MNT/Applications && $(readlink $MNT/Applications) == /Applications ]] \
  || die "Applications in the DMG is not a link to /Applications"
[[ -d $MNT/Hugin && ! -L $MNT/Hugin ]] || die "Hugin in the DMG is not a folder"
ditto $MNT/Hugin $CHECK/Hugin
hdiutil detach -quiet $MNT
MOUNTED=0
if (( NOTARIZE )); then
  for f in Hugin.app PTBatcherGUI.app/Contents/MacOS/nona stitch-pano; do
    xattr -p com.apple.quarantine $CHECK/Hugin/$f > /dev/null \
      || die "$f copied from the DMG carries no quarantine flag"
  done
fi
verify_signatures $CHECK/Hugin
python3 -I $ROOT/check-bundle.py $CHECK/Hugin
if (( NOTARIZE )); then
  for app in $CHECK/Hugin/*.app; do
    spctl --assess --type execute --verbose=2 $app
    xcrun stapler validate -q $app
    syspolicy_check distribution $app
  done
fi
$ROOT/test/stitch-test.sh $CHECK/Hugin

# The tarball as a user unpacks it (no quarantine: that path is covered above).
mkdir $WORK/untar
tar -C $WORK/untar -xJf $TARBALL
verify_signatures $WORK/untar/Hugin
python3 -I $ROOT/check-bundle.py $WORK/untar/Hugin
if (( NOTARIZE )); then
  for app in $WORK/untar/Hugin/*.app; do xcrun stapler validate -q $app; done
fi

# --- Checksums and build manifest, then publish the folder in one rename ---
cp $INFO $PART/BUILD-INFO.txt
(cd $PART && for f in $NAME.dmg $NAME.tar.xz; do shasum -a 256 $f > $f.sha256; done)
mv $PART $OUT
OK=1
(( NOTARIZE )) || print "NOT NOTARIZED: not for distribution."
print "Done: $OUT"
ls -l $OUT
