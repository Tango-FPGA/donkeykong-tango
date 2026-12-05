# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the Tango authors
# donkeykong_files.sh -- the core's source lists (sourced by build/donkeykong_ghdl.sh).
# $ROOT = the repo.
#
# DK_UNITS: the netlists made by GHDL from the vendored VHDL (rtl/donkeykong/, byte-identical to upstream;
# rtl/donkeykong/README.md), one Verilog module each:
#   T80pa      the main Z80 (Mode 0 = Z80; CEN_p / CEN_n enables from the H counter, rtl/dk/dk_hv.v)
#   t48_core   the 8035 (MB8884) sound CPU, the T48 MCS-48 core with its default generics (upstream's use)
# DK_VHDL_<unit>: that unit's VHDL in compile order.  DK_UNIT_<unit>: "<entity> <ghdl -g options>", or the unit's own
# name with the default generics when unset.
# DK_VERILOG: the Tango authors' Verilog game logic (rtl/dk/).
# DK_RS_SND (the one switch for the Radar Scope sound): 1 = rtl/dk/dk_rs_snd_chain.v and its seven leaves
# rtl/dk/dk_rs_snd_{noise,laser,lpulse,expl,s7,s7out,mix}.v are in DK_VERILOG (each must be there); 0 = they are left
# out and DK_DEFINES has DK_RS_SND_MUTE, so the wrapper has no chain and Radar Scope plays silence.
# DK_DEFINES: Verilog defines of the build (build/build_donkeykong.sh writes them into a first source file; a
# simulator or linter takes them as -D).
# DK_LINT_VERILOG: the list for a lint pass (not used by the build): DK_VERILOG, plus with DK_RS_SND=0 the sound
# leaves already in rtl/dk/ (and dk_rs_snd_chain.v once all seven are there).
D=$ROOT/rtl/donkeykong
DK_UNITS="T80pa t48_core"
DK_VHDL_T80pa="$D/T80/T80_Pack.vhd $D/T80/T80_ALU.vhd $D/T80/T80_MCode.vhd $D/T80/T80_Reg.vhd $D/T80/T80.vhd
 $D/T80/T80pa.vhd"
T=$D/t48
DK_VHDL_t48_core="$T/t48_pack-p.vhd $T/alu_pack-p.vhd $T/cond_branch_pack-p.vhd $T/decoder_pack-p.vhd
 $T/dmem_ctrl_pack-p.vhd $T/pmem_ctrl_pack-p.vhd $T/t48_comp_pack-p.vhd $T/t48_core_comp_pack-p.vhd $T/alu.vhd
 $T/bus_mux.vhd $T/clock_ctrl.vhd $T/cond_branch.vhd $T/db_bus.vhd $T/dmem_ctrl.vhd $T/int.vhd $T/opc_table.vhd
 $T/opc_decoder.vhd $T/p1.vhd $T/p2.vhd $T/pmem_ctrl.vhd $T/psw.vhd $T/timer.vhd $T/decoder.vhd $T/syn_ram-e.vhd
 $T/t48_core.vhd"
DK_RS_SND=1
DK_RS_SND_LEAVES="noise laser lpulse expl s7 s7out mix"
_rs_snd_re='/dk_rs_snd_(chain|noise|laser|lpulse|expl|s7|s7out|mix)\.v$'
DK_RS_SND_ALL=1
for _l in $DK_RS_SND_LEAVES; do [ -f "$ROOT/rtl/dk/dk_rs_snd_$_l.v" ] || DK_RS_SND_ALL=0; done
if [ "$DK_RS_SND" = 1 ]; then
    if [ "$DK_RS_SND_ALL" != 1 ]; then
        echo "donkeykong_files.sh: DK_RS_SND=1 needs rtl/dk/dk_rs_snd_{$(echo $DK_RS_SND_LEAVES | tr ' ' ',')}.v" >&2
        return 1 2>/dev/null || exit 1
    fi
    DK_DEFINES=""
    DK_VERILOG="$(ls "$ROOT"/rtl/dk/*.v | tr '\n' ' ')"
    DK_LINT_VERILOG="$DK_VERILOG"
else
    DK_DEFINES="DK_RS_SND_MUTE"
    DK_VERILOG="$(ls "$ROOT"/rtl/dk/*.v | grep -vE "$_rs_snd_re" | tr '\n' ' ')"
    if [ "$DK_RS_SND_ALL" = 1 ]; then
        DK_LINT_VERILOG="$(ls "$ROOT"/rtl/dk/*.v | tr '\n' ' ')"
    else
        DK_LINT_VERILOG="$(ls "$ROOT"/rtl/dk/*.v | grep -v '/dk_rs_snd_chain\.v$' | tr '\n' ' ')"
    fi
fi
