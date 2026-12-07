#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
# donkeykong_ghdl.sh -- the core's VHDL (the T80 and the T48, build/donkeykong_files.sh) as Verilog netlists made by
# GHDL's synthesis, so the Gowin build and the sims compile the same logic instead of handing GowinSynthesis the VHDL
# directly (its VHDL front end has built designs wrongly on silicon; galaxian-tango, scramble-tango and galaga-tango
# use the same route).
#   build/donkeykong_ghdl.sh <outdir>   -> <outdir>/T80pa.v, t48_core.v, ghdl_version.txt, sha256.txt, *.log
#
# Each unit's files are synthesised from copies in <outdir>/work/<unit>/src; rtl/donkeykong/ itself is never edited.
# The T80 copies get two changes:
#   1. T80.vhd's block-I/O flag line `ioq := (ioq and x"7") xor ('0'&BusA);` ANDs the 9-bit ioq with a 4-bit literal;
#      GHDL requires equal lengths, so the copy reads `9x"7"` (bits 2:0 kept, the Z80's (sum & 7) xor B).
#   2. T80.vhd's `Auto_Wait <= '1' when (IntCycle = '1' or NMICycle = '1') and MCycle = "001"` gives the NMI
#      acknowledge M1 the two automatic wait states of the INT acknowledge, so an NMI response takes 13 T.  The Z80's
#      NMI response is 11 T (a 5-T M1 whose data is ignored, then the two 3-T PC pushes; Zilog Z80 CPU User Manual,
#      "Non-Maskable Interrupt Response"; MAME's Z80 agrees), so the copy reads
#      `Auto_Wait <= '1' when IntCycle = '1' and MCycle = "001"`.
# The T48 copies get two changes (Intel, MCS-48 Family of Single Chip Microcomputers User's Manual, AFN-01300A-1,
# September 1980, Single Component System chapter: 2.1.9 Interrupt, 2.1.10 Timer/Counter, Instruction Timing Diagram):
#   3. timer.vhd's `pre_inc_s <= clk_mstate_i = MSTATE4 and prescaler_q = 31;` increments the counter in MSTATE4 of
#      the cycle in which the prescaler reaches 31.  STRT T clears the prescaler in MSTATE3 of its own cycle and it
#      counts in MSTATE3 of every later cycle, so the first increment after STRT T comes in the 31st machine cycle and
#      every 32nd after that.  The manual resets the prescaler during STRT T and increments the counter every 32
#      machine cycles (ALE / 32), in S4, after S3 where a conditional jump samples its condition.  The copy reads
#      `pre_inc_s <= clk_mstate_i = MSTATE3 and prescaler_q = 31 and not start_t_i;`: the counter steps when the
#      prescaler wraps 31 -> 0 (the 32nd cycle after STRT T, the new count from S4 on), never in the STRT T cycle.
#   4. int.vhd's interrupt FSM goes IDLE -> PENDING at MSTATE5 of an instruction's last cycle only if
#      int_in_progress_q is already set; /INT is sampled into int_q at the fall of ALE in that same last cycle and
#      int_in_progress_q follows one state later, after MSTATE5, so the call to location 3 came one instruction after
#      the instruction in which /INT was sampled.  The manual samples /INT by ALE in every machine cycle except the
#      first cycle of a 2-cycle instruction and makes the call as soon as all cycles of the current instruction are
#      complete.  The copy's condition is `if (int_in_progress_q or (int_q and int_enable_q) or timer_overflow_q) and`
#      (the same request that sets int_in_progress_q, taken in the same MSTATE5), with int_q, int_enable_q and
#      timer_overflow_q added to the process's sensitivity list.
# The script checks that each change applied exactly once.
#
# The files go to ghdl --synth directly (-fsynopsys --std=08 -frelaxed), not through a separate ghdl -a: analysed
# that way GHDL honours the sources' `-- pragma translate_off` regions, which hold the T48's testbench-only
# t48_tb_pack references.  Then tools/ghdl_fix_verilog.py for GHDL 4.1's Verilog-printer defects, and a
# verilator --lint-only of the result (0 errors is the gate).  GHDL runs under sys/build_tools/tango_capped.sh (a
# memory cap, TANGO_MEM_CAP).
set -eu
[ $# -eq 1 ] || { sed -n "4,/^set -eu/{/^#/p}" "$0"; exit 2; }
OUT="$1"; mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
. "$ROOT/build/donkeykong_files.sh"
CAPPED="$ROOT/sys/build_tools/tango_capped.sh"
export TANGO_MEM_CAP="${TANGO_MEM_CAP:-4G}"
(cd "$OUT" && rm -rf work ./*.v ./*.log ghdl_version.txt sha256.txt)
VER="$(ghdl --version | head -1)"
echo "$VER" > "$OUT/ghdl_version.txt"
for u in $DK_UNITS; do
    eval "files=\"\$DK_VHDL_$u\""
    eval "spec=\"\${DK_UNIT_$u:-$u}\""
    ent="${spec%% *}"; gen="${spec#"$ent"}"
    W="$OUT/work/$u"; mkdir -p "$W/src"
    COPIES=""
    for f in $files; do
        [ -f "$f" ] || { echo "donkeykong_ghdl.sh: missing $f" >&2; exit 1; }
        c="$W/src/$(basename "$f")"
        if [ "$(basename "$f")" = T80.vhd ]; then
            sed -e 's/ioq and x"7"/ioq and 9x"7"/' \
                -e "s/Auto_Wait <= '1' when (IntCycle = '1' or NMICycle = '1') and MCycle/Auto_Wait <= '1' when IntCycle = '1' and MCycle/" \
                "$f" > "$c"
            [ "$(grep -c 'ioq and 9x"7"' "$c")" = 1 ] ||
                { echo "donkeykong_ghdl.sh: the T80.vhd ioq rewrite did not match exactly once" >&2; exit 1; }
            [ "$(grep -c "Auto_Wait <= '1' when IntCycle = '1' and MCycle" "$c")" = 1 ] ||
                { echo "donkeykong_ghdl.sh: the T80.vhd NMI Auto_Wait rewrite did not match exactly once" >&2; exit 1; }
        elif [ "$(basename "$f")" = timer.vhd ]; then
            sed -e 's/pre_inc_s <= clk_mstate_i = MSTATE4 and prescaler_q = 31;/pre_inc_s <= clk_mstate_i = MSTATE3 and prescaler_q = 31 and not start_t_i;/' \
                "$f" > "$c"
            [ "$(grep -c 'pre_inc_s <= clk_mstate_i = MSTATE3 and prescaler_q = 31 and not start_t_i;' "$c")" = 1 ] ||
                { echo "donkeykong_ghdl.sh: the timer.vhd prescaler rewrite did not match exactly once" >&2; exit 1; }
        elif [ "$(basename "$f")" = int.vhd ]; then
            sed -e 's/^  nstate: process (int_state_q,$/  nstate: process (int_state_q, int_q, int_enable_q, timer_overflow_q,/' \
                -e 's/^        if int_in_progress_q and$/        if (int_in_progress_q or (int_q and int_enable_q) or timer_overflow_q) and/' \
                "$f" > "$c"
            [ "$(grep -c '^  nstate: process (int_state_q, int_q, int_enable_q, timer_overflow_q,$' "$c")" = 1 ] ||
                { echo "donkeykong_ghdl.sh: the int.vhd sensitivity-list rewrite did not match exactly once" >&2; exit 1; }
            [ "$(grep -c '^        if (int_in_progress_q or (int_q and int_enable_q) or timer_overflow_q) and$' "$c")" = 1 ] ||
                { echo "donkeykong_ghdl.sh: the int.vhd PENDING rewrite did not match exactly once" >&2; exit 1; }
        else
            cp "$f" "$c"
        fi
        COPIES="$COPIES $c"
    done
    GF="-fsynopsys --std=08 -frelaxed --workdir=$W"
    # shellcheck disable=SC2086  # $gen: zero or more -g options; $COPIES: the file list
    "$CAPPED" ghdl --synth $GF $gen --out=verilog $COPIES -e $ent > "$W/${u}_raw.v" 2> "$OUT/synth_$u.log" ||
        { tail -40 "$OUT/synth_$u.log"; exit 1; }
    python3 tools/ghdl_fix_verilog.py "$W/${u}_raw.v" "$W/${u}.v" 2>> "$OUT/fix_$u.log" ||
        { cat "$OUT/fix_$u.log"; exit 1; }
    { echo "// $u.v -- GENERATED by build/donkeykong_ghdl.sh; do not edit.  GHDL synthesis of the VHDL below (licences:"
      echo "// the sources' headers, NOTICE), post-processed by tools/ghdl_fix_verilog.py."
      echo "// $VER"
      echo "// ghdl --synth -fsynopsys --std=08 -frelaxed$gen --out=verilog <files> -e $ent"
      for f in $files; do echo "// sha256 $(sha256sum "$f" | cut -c1-64) ${f#$ROOT/}"; done
      for c in $COPIES; do echo "// sha256 $(sha256sum "$c" | cut -c1-64) (synthesised copy) $(basename "$c")"; done
      cat "$W/$u.v"; } > "$OUT/$u.v"
    TOP=$(grep -oE '^module [A-Za-z0-9_]+' "$W/$u.v" | tail -1 | cut -d' ' -f2)   # GHDL prints the top last
    [ "$(echo "$TOP" | tr A-Z a-z)" = "$(echo "$u" | tr A-Z a-z)" ] ||
        { echo "donkeykong_ghdl.sh: last module in $u.v is $TOP, not $u" >&2; exit 1; }
    verilator --lint-only -Wno-fatal --top-module "$TOP" "$OUT/$u.v" > "$OUT/lint_$u.log" 2>&1 ||
        { echo "donkeykong_ghdl.sh: verilator --lint-only FAILED on $u:"; cat "$OUT/lint_$u.log"; exit 1; }
    NERR=$(grep -c '^%Error' "$OUT/lint_$u.log" || true)
    [ "$NERR" = 0 ] || { echo "donkeykong_ghdl.sh: $NERR verilator error(s) in $u:"; cat "$OUT/lint_$u.log"; exit 1; }
    echo "donkeykong_ghdl.sh: $u.v (module $TOP): verilator --lint-only 0 errors ($(grep -c '^%Warning' "$OUT/lint_$u.log" || true) warnings)"
    grep -h -E 'renamed|tied|merged|dropped|assigns|cast' "$OUT/fix_$u.log" | sed 's/^/  /' || true
done
(cd "$OUT" && sha256sum $(for u in $DK_UNITS; do echo $u.v; done) > sha256.txt)
echo "donkeykong_ghdl.sh: $OUT: $(for u in $DK_UNITS; do printf '%s.v ' $u; done)($VER)"
