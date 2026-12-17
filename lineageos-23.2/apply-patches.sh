#!/bin/bash
# Apply the platform patches for the Lumia 930 to a lineage-23.2 tree, in this
# order:
#   1. Ultra-Legacy-Hippeastrum legacy_support_patches (project order of its
#      apply.sh)
#   2. Moto-Legacy patches (kernels without eBPF), platform projects only
#   3. a selection of the LG F300 port's patches (HAL1 camera and msm8974
#      fixes)
#   4. the patches of this repository (patches/)
# The three sets are cloned at the commits the builds were made with.
# reference-patches.txt lists what steps 1 to 3 applied in the build tree.
#
# Each patch is recorded in .martini-patches-applied once applied, so the
# script can be run again. The commits go onto a branch "martini-23.2" of each
# project: a later "repo sync" leaves that branch behind, check it out again
# or rebase it.
#
# Usage, from the top of the checkout:
#   bash <this directory>/apply-patches.sh [--dry-run]
# REF=<directory> keeps the reference clones somewhere else than .martini-ref.
TOP=$PWD
HERE=$(cd "$(dirname "$0")" && pwd)
REF=${REF:-$TOP/.martini-ref}
STATE=$TOP/.martini-patches-applied
BRANCH=martini-23.2
DRY=0; [ "$1" = "--dry-run" ] && DRY=1
[ -d "$TOP/.repo" ] || { echo "run this from the top of the lineage-23.2 checkout"; exit 1; }
touch "$STATE"
fail=0; applied=0; skipped=0; had=0

# name, URL, commit
fetch_ref() {
  if [ ! -d "$REF/$1/.git" ]; then
    mkdir -p "$REF" && git clone -q "$2" "$REF/$1" || { echo "cannot clone $2"; exit 1; }
  fi
  git -C "$REF/$1" checkout -q "$3" 2>/dev/null || { git -C "$REF/$1" fetch -q origin && git -C "$REF/$1" checkout -q "$3"; } \
    || { echo "cannot check out $3 in $REF/$1"; exit 1; }
}
fetch_ref legacy_support_patches https://github.com/Ultra-Legacy-Hippeastrum/legacy_support_patches 3b03e5d3573603858eaa7295e29eda0c17409e54
fetch_ref moto-legacy-patches https://github.com/Moto-Legacy/patches 1df860a53b68137fd8949e207e500ea997a356ad
fetch_ref f300-main https://github.com/lemmsar/lineage-os-23.2-f300 6e30cf92c8d41e5b2d74b57b91ba4ca5842b0a5d

LEGACY_SKIP=" frameworks/base/0009-allow-microG-on-user-build.patch frameworks/base/0010-SystemUI-Forward-port-HD-wifi-calling-statusbar-icon.patch frameworks/base/0011-SystemUI-restore-roaming-icon-make-HD-a-separate-ico.patch frameworks/base/0012-SystemUI-convert-HD-icon-to-VoLTE.patch "

# F300 patches that are taken (project/file prefix). Everything else of that set is left out.
F300_TAKE="
frameworks/av/00
frameworks/base/0001 frameworks/base/0002 frameworks/base/0003 frameworks/base/0004 frameworks/base/0005
frameworks/base/0006 frameworks/base/0007 frameworks/base/0008 frameworks/base/0009 frameworks/base/0010
frameworks/base/0011 frameworks/base/0012 frameworks/base/0013 frameworks/base/0015 frameworks/base/0016
frameworks/native/0001
frameworks/opt/telephony/00
hardware/interfaces/0001
hardware/lineage/interfaces/0001
packages/apps/Aperture/0001
packages/apps/SetupWizard/0001
system/libhidl/0001
system/memory/libmeminfo/0001
system/memory/lmkd/0001
system/sepolicy/0001
vendor/lineage/0002 vendor/lineage/0003
vendor/qcom/opensource/power/00
external/sony/boringssl-compat/00
"

declare -A BROKEN
apply_one() { # set project patchfile
  local set=$1 project=$2 f=$3 key="$1/$2/$(basename "$3")"
  if grep -qxF "$key" "$STATE"; then had=$((had+1)); return 0; fi
  if [ -n "${BROKEN[$project]}" ]; then echo "   SKIP (project stopped) $key"; return 1; fi
  if [ ! -d "$project/.git" ] && [ ! -e "$project/.git" ]; then echo "   NO PROJECT $project ($key)"; fail=$((fail+1)); BROKEN[$project]=1; return 1; fi
  if [ "$DRY" = 1 ]; then
    if git -C "$project" apply --check --ignore-whitespace "$f" 2>/dev/null; then echo "   would apply $key"; else echo "   NEEDS 3-WAY OR FAILS $key"; fi
    return 0
  fi
  # A named branch, so that the commits are not lost on a later repo sync
  if [ "$(git -C "$project" symbolic-ref -q --short HEAD)" != "$BRANCH" ]; then
    git -C "$project" checkout -q -B "$BRANCH" 2>/dev/null || { echo "   cannot create branch in $project"; fail=$((fail+1)); BROKEN[$project]=1; return 1; }
  fi
  if git -C "$project" am -q -3 --ignore-whitespace "$f" >/tmp/am.$$ 2>&1; then
    echo "$key" >> "$STATE"; applied=$((applied+1)); echo "   ok   $key"
  else
    echo "   FAIL $key"; sed 's/^/        /' /tmp/am.$$ | head -12
    git -C "$project" am --abort >/dev/null 2>&1
    fail=$((fail+1)); BROKEN[$project]=1; return 1
  fi
}

echo "== 1. legacy_support_patches"
projects=$(sed -n 's/^apply_patches_for[[:space:]]\{1,\}\([^[:space:]]\{1,\}\)[[:space:]]*$/\1/p' "$REF/legacy_support_patches/apply.sh")
[ -n "$projects" ] || { echo "cannot read the project list of legacy_support_patches/apply.sh"; exit 1; }
for project in $projects; do
  for f in "$REF/legacy_support_patches/$project"/0*.patch; do
    [ -e "$f" ] || continue
    case "$LEGACY_SKIP" in *" $project/$(basename "$f") "*) skipped=$((skipped+1)); continue ;; esac
    apply_one legacy "$project" "$f"
  done
done

echo "== 2. Moto-Legacy patches (no eBPF)"
for d in $(cd "$REF/moto-legacy-patches" && find . -name '*.patch' -exec dirname {} \; | sort -u | sed 's|^\./||'); do
  [ "$d" = "kernel-3.4" ] && continue
  for f in "$REF/moto-legacy-patches/$d"/*.patch; do apply_one moto "$d" "$f"; done
done

echo "== 3. F300 patches (selection)"
for d in $(cd "$REF/f300-main/patches" && find . -name '*.patch' -exec dirname {} \; | sort -u | sed 's|^\./||'); do
  for f in "$REF/f300-main/patches/$d"/*.patch; do
    b=$(basename "$f"); take=0
    for t in $F300_TAKE; do case "$d/$b" in "$t"*) take=1 ;; esac; done
    if [ "$take" = 1 ]; then apply_one f300 "$d" "$f"; else skipped=$((skipped+1)); fi
  done
done

echo "== 4. patches of this repository"
for d in $(cd "$HERE/patches" && find . -name '*.patch' -exec dirname {} \; | sort -u | sed 's|^\./||'); do
  for f in "$HERE/patches/$d"/*.patch; do apply_one martini "$d" "$f"; done
done

rm -f /tmp/am.$$
echo "== summary: applied now $applied, already applied $had, left out $skipped, failed $fail"
[ "$fail" -eq 0 ]
