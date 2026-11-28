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
DK_VERILOG="$(ls "$ROOT"/rtl/dk/*.v | tr '\n' ' ')"
