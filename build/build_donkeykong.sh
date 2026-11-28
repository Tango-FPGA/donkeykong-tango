#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
# build_donkeykong.sh -- build the Donkey Kong core for the Tang Console 138K on the Tango framework, STA-gate it and
# archive it.  The card build: ascal scaler with its frames in DDR3, the framework's video options and processing,
# screen rotation (a counter-clockwise portrait game: TANGO_VIDEO_ROTATE_CCW) and the upload direction (hiscore.v's
# NVRAM save).
#   build/build_donkeykong.sh               release build
#   DK_NOGHDL=1 ...                         reuse build/out/ghdl/ (a previous run's netlists) instead of re-running GHDL
#   DK_SUFFIX=<tag> ...                     a separate build name, output directory and archive name
# Steps: build/donkeykong_ghdl.sh makes the CPU netlists (build/out/ghdl/T80pa.v, t48_core.v);
# sys/board/console138k/build_core.sh builds the board top, the framework and the files below with
# build/donkeykong_ddr3.sdc; sys/build_tools/sta_gate.py gates timing (every clock: no setup/hold violation,
# Fmax >= constraint, fill <= 98%).
# Archive: <repo>/bitstreams/ (git-ignored) <name>_<YYYYMMDD-HHMM>_g<git>[-dirty]_ddr3_rotate.{fs,bin,txt}; a failing
# gate is archived as ..._STA-FAIL and printed as do-not-flash.  Never flashes anything.
# The build refuses to start until the wrapper's leaf modules exist (rtl/tango/dk_dl_ctrl.v, dk_hs_seq.v, dk_pad_map.v).
# Adapted from galaxian-tango build/build_galaxian.sh (the same authors).
set -eu
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
. "$ROOT/build/donkeykong_files.sh"
NAME=tango_donkeykong_138
WRAP="$ROOT/rtl/tango_donkeykong.v"
MISSING=""
for m in dk_dl_ctrl dk_hs_seq dk_pad_map; do [ -f "$ROOT/rtl/tango/$m.v" ] || MISSING="$MISSING rtl/tango/$m.v"; done
grep -qE '^[[:space:]]*dk_top[[:space:]]+u_game' "$WRAP" || MISSING="$MISSING (rtl/tango_donkeykong.v SECTION 7: dk_top u_game)"
[ -z "$MISSING" ] || { echo "build_donkeykong.sh: the wrapper is not assembled yet, missing:$MISSING"; exit 2; }
GHO="$ROOT/build/out/ghdl"
if [ "${DK_NOGHDL:-0}" = 1 ] && [ -f "$GHO/T80pa.v" ] && [ -f "$GHO/t48_core.v" ]; then echo "DK_NOGHDL=1: using $GHO as is"
else "$ROOT/build/donkeykong_ghdl.sh" "$GHO"; fi
[ -n "${DK_SUFFIX:-}" ] && NAME=${NAME}_${DK_SUFFIX}
SHA=$(git rev-parse --short HEAD 2>/dev/null || echo nogit)
DTAG=""; [ -n "$(git status --porcelain --untracked-files=all -- rtl build/*.sh build/*.sdc tools sys 2>/dev/null)" ] && DTAG="-dirty"   # untracked sources count
# rtl/tango/*.v
TANGO_V=""
for f in "$ROOT"/rtl/tango/*.v; do TANGO_V="$TANGO_V $f"; done
FILES="$WRAP $ROOT/rtl/donkeykong_clocks.v $ROOT/rtl/pll_donkeykong_mod.v$TANGO_V $DK_VERILOG $ROOT/rtl/donkeykong/hiscore.v"
for u in $DK_UNITS; do FILES="$FILES $GHO/$u.v"; done
VTAG=""
OPTS="TANGO_VIDEO_ASCAL=1 TANGO_VIDEO_DDR3=1 TANGO_VIDEO_OPTS=1 TANGO_VIDEO_PROC=1 TANGO_VIDEO_ASCAL_MAXW=256 TANGO_IOCTL_UPLOAD=1 TANGO_VIDEO_ROTATE=1 TANGO_VIDEO_ROTATE_CCW=1"
CSDC="$ROOT/build/donkeykong_ddr3.sdc"
START=$(mktemp); trap 'rm -f "$START"' EXIT
set +e
# shellcheck disable=SC2086  # OPTS and FILES are word lists
env $OPTS TANGO_NO_ARCHIVE=1 TANGO_OUT=build/out \
    "$ROOT/sys/board/console138k/build_core.sh" "$NAME" "$CSDC" $FILES
BC=$?
set -e
IMPL="$ROOT/build/out/$NAME/impl/pnr"
FS="$IMPL/$NAME.fs"
[ $BC -eq 0 ] && [ -f "$FS" ] && [ "$FS" -nt "$START" ] || { echo "NO FRESH BITSTREAM (build_core.sh exit $BC)"; exit 1; }
# STRICT gate (no --relax): a DDR3 build has no clk_sdram clock
set +e; GATE=$(python3 "$ROOT/sys/build_tools/sta_gate.py" "$IMPL"); SG=$?; set -e
echo "$GATE"
FSHA=$(git -C sys rev-parse --short=12 HEAD); FDIRTY=$(git -C sys status --porcelain --untracked-files=no | wc -l)
ARCH="$ROOT/bitstreams"; mkdir -p "$ARCH"
STAMP="$ARCH/${NAME%_dbgov}_$(date +%Y%m%d-%H%M)_g${SHA}${DTAG}_ddr3_rotate${VTAG}"; [ $SG -ne 0 ] && STAMP="${STAMP}_STA-FAIL"
cp "$FS" "$STAMP.fs" && cmp "$FS" "$STAMP.fs" && chmod 444 "$STAMP.fs"
python3 "$ROOT/sys/build_tools/fs2bin.py" "$STAMP.fs" "$STAMP.bin" && chmod 444 "$STAMP.bin"
{ echo "donkeykong-tango $SHA$DTAG (scaler+rotate: $OPTS)"
  echo "framework: sys/ = sys-tango $FSHA (uncommitted files in sys/: $FDIRTY)"
  echo "upstream MiSTer-devel/Arcade-DonkeyKong_MiSTer 737a576 (NOTICE)"
  for u in $DK_UNITS; do
      echo "netlist: sha256 $(sha256sum "$GHO/$u.v" | cut -c1-64) build/out/ghdl/$u.v$([ "${DK_NOGHDL:-0}" = 1 ] && echo ' (DK_NOGHDL=1: reused, not rebuilt)')"
  done
  echo "BUILD_DATE v${TANGO_BUILD_DATE:-$(date +%y%m%d)} (in the CONF_STR: a different date is a different netlist and placement)"
  (cd "$ARCH" && sha256sum "$(basename "$STAMP").fs" "$(basename "$STAMP").bin" | sed 's/^/sha256: /')
  echo; echo "$GATE"
  grep -E "^\s*(Logic|CLS|Register|BSRAM|DSP|PLL)\s*\|" "$IMPL/$NAME.rpt.txt" || true; } > "$STAMP.txt"
chmod 444 "$STAMP.txt"
ls -l "$STAMP".*
[ $SG -ne 0 ] && { echo "WARNING: STA GATE FAIL -- do NOT flash"; exit 1; }
exit 0
