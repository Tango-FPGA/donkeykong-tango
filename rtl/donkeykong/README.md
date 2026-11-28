# Vendored upstream files

Copies from MiSTer-devel/Arcade-DonkeyKong_MiSTer `737a576b0b5510a71f0aea68a3d5b5560ed5d468`, byte-identical except
`hiscore.v` (below). Only the CPU cores and the hi-score module are vendored; the board logic is the Tango authors' own
RTL (`rtl/dk/`), written from the Nintendo TKG4-13 and Radar Scope schematics. Never edit the T80 and T48 files: wrap or replace them.

| File | Upstream path | Licence | sha256 |
| --- | --- | --- | --- |
| `hiscore.v` | rtl/hiscore.v (modified, see below) | GPL-3.0-or-later | `488060e5bcdb26238555562f3aa40fb4818fdda114a2b2088b8d15d8cf0789a8` |
| `T80/T80_Pack.vhd` | rtl/T80/T80_Pack.vhd | BSD-3-style (Daniel Wallner; Sorgelig) | `90d5ea223629b169b25167de9ce2940b29a72cce24ede4a001a508d70ed7b193` |
| `T80/T80_MCode.vhd` | rtl/T80/T80_MCode.vhd | BSD-3-style (Daniel Wallner; Sorgelig) | `0e24fa45984d9a51a8dc7b2608fa6d616c8a52accbad0524a4852f9c78230ed8` |
| `T80/T80_ALU.vhd` | rtl/T80/T80_ALU.vhd | BSD-3-style (Daniel Wallner; Sorgelig) | `823a062b8be873505ac16e627351a5105101243a11483bf8f2446214893b739e` |
| `T80/T80_Reg.vhd` | rtl/T80/T80_Reg.vhd | BSD-3-style (Daniel Wallner; Sorgelig) | `b40f92eb96fc55fa0adc8ca1bbb20d99133ae1dfe3728b146e37ee00ef588783` |
| `T80/T80.vhd` | rtl/T80/T80.vhd | BSD-3-style (Daniel Wallner; Sorgelig) | `9677900c2c28f3ab2404a1c8f039e3421246f78647b3936c841b1d8c43059ebe` |
| `T80/T80pa.vhd` | rtl/T80/T80pa.vhd | BSD-3-style (Daniel Wallner; Sorgelig) | `9100e7e610eea0fe18be6bc81b147da9ed4e53bdd7684586ecbdc98ea33e4a26` |
| `t48/timer.vhd` | rtl/t48/timer.vhd | BSD-3-style (Arnim Laeuger) | `51cb57226ebd9de66f801ceb59a6d56c2a207b31c4fedceecdde6e173734bde5` |
| `t48/t48_pack-p.vhd` | rtl/t48/t48_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `615b622d3d00395d15c41fab8781c8f1d0e23d55f81eb570e43de9769cd20988` |
| `t48/t48_core_comp_pack-p.vhd` | rtl/t48/t48_core_comp_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `77e0d8acbebfd218f058247285ab6bf2c94515d44af09c30927e232fed3d07ed` |
| `t48/t48_core.vhd` | rtl/t48/t48_core.vhd | BSD-3-style (Arnim Laeuger) | `39dc15048b2312216e532d235abcd5d0f05bdb2a13008a2134bdcdc831aefbfb` |
| `t48/t48_comp_pack-p.vhd` | rtl/t48/t48_comp_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `71198edf587223ed82cc9335af1446d52642174352a75dd3039d0198a0bcf150` |
| `t48/syn_ram-e.vhd` | rtl/t48/syn_ram-e.vhd | BSD-3-style (Arnim Laeuger) | `889691c38f0e8ad1e9c5e73dba1e2e60081b3b0733a709ee4b0b83a59deb9db2` |
| `t48/psw.vhd` | rtl/t48/psw.vhd | BSD-3-style (Arnim Laeuger) | `1bbc619a1e0f657c98c1cd2949ce7a3d024b81e8aa27dc0d641e347936c9d5a7` |
| `t48/pmem_ctrl_pack-p.vhd` | rtl/t48/pmem_ctrl_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `44eca3287782e83dd8491fb6d49a109d1d7f1dfd3c4a88be167e037723eefe21` |
| `t48/pmem_ctrl.vhd` | rtl/t48/pmem_ctrl.vhd | BSD-3-style (Arnim Laeuger) | `10636ac2e34d6416ccdd581f2b6094cf3a13c44414d5ebbd1cb18aab5a698487` |
| `t48/p2.vhd` | rtl/t48/p2.vhd | BSD-3-style (Arnim Laeuger) | `70b84e615ff51699a613adc33138a911bd2a996857c264c4037f5a5cd78fd768` |
| `t48/p1.vhd` | rtl/t48/p1.vhd | BSD-3-style (Arnim Laeuger) | `a78886dc5aa44a9deae8537a2d39a3c05199f29731c71bfd99202e949b231952` |
| `t48/opc_table.vhd` | rtl/t48/opc_table.vhd | BSD-3-style (Arnim Laeuger) | `73ca3e972c43605828105d751586b0df8cf40680ff2edf10365f61cfeba41c72` |
| `t48/opc_decoder.vhd` | rtl/t48/opc_decoder.vhd | BSD-3-style (Arnim Laeuger) | `5b592203e15524a6d120afa969e724a74e99a20604d6f1a6124290572647abf2` |
| `t48/int.vhd` | rtl/t48/int.vhd | BSD-3-style (Arnim Laeuger) | `499c1823a320505917f77379d9348d70d4b16ce3a25b71b03a13c3eace1292a9` |
| `t48/dmem_ctrl_pack-p.vhd` | rtl/t48/dmem_ctrl_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `079bc451ae89b3d50c7d0ec4fcefcd6a34cfa2dbf452739828fe2edd38df47b6` |
| `t48/dmem_ctrl.vhd` | rtl/t48/dmem_ctrl.vhd | BSD-3-style (Arnim Laeuger) | `160a0c27bada985c9c54d713954f5bd7de8605c42e45a42f698d1baac66e353d` |
| `t48/decoder_pack-p.vhd` | rtl/t48/decoder_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `1079a9fab26703015744d891fbdf0af8a0da300fb03faef7a0c283010e33da1b` |
| `t48/decoder.vhd` | rtl/t48/decoder.vhd | BSD-3-style (Arnim Laeuger) | `22dbb494fb3a78cbeed9483122dbffe00d3e387ef0a12ba8092592350165fbd0` |
| `t48/db_bus.vhd` | rtl/t48/db_bus.vhd | BSD-3-style (Arnim Laeuger) | `18f76c393691d2333746056016f5edd1b2146dcfb2ee9801fd2cebe885b48468` |
| `t48/cond_branch_pack-p.vhd` | rtl/t48/cond_branch_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `113fdddad734d1dce478ca859c7053fe97dacb29152bb41c7bf1ef4304682978` |
| `t48/cond_branch.vhd` | rtl/t48/cond_branch.vhd | BSD-3-style (Arnim Laeuger) | `03dc54847467be4c2ac1f8f237f9e3510e3002b38e5f239e55b379180fb9d7f4` |
| `t48/clock_ctrl.vhd` | rtl/t48/clock_ctrl.vhd | BSD-3-style (Arnim Laeuger) | `738be6090081d8a6a4eb6bbbfdb3bea51e1f07b2fdf35291395f6aa1ee8eb0f4` |
| `t48/bus_mux.vhd` | rtl/t48/bus_mux.vhd | BSD-3-style (Arnim Laeuger) | `6b8ec40405b1f50f99ea87047bbaf75aba52ca43900c988e1d724d2dde5e2606` |
| `t48/alu_pack-p.vhd` | rtl/t48/alu_pack-p.vhd | GPL (Arnim Laeuger; "All rights reserved" only, `NOTICE`) | `b60ba7aa23ff1b5c2f674bd49104db3730901bef6d601cf6fd03bbf06a1d3c5f` |
| `t48/alu.vhd` | rtl/t48/alu.vhd | BSD-3-style (Arnim Laeuger) | `1399a68018be53a251f8becbb2feb5dd8d18d60a6d970f9b4d1744ec133d6bf2` |
| `t48/COPYING` | rtl/t48/COPYING | (the T48 project's licence document, GPL-2) | `dcc100d4161cc0b7177545ab6e47216f84857cda3843847c792a25289852dcaa` |
| `t48/README.upstream` | rtl/t48/README | (document) | `1ccba2d8a85c44a71dcf051bc960b900576dab970d95f71891b3164d38c792ef` |

## Use

- **Z80:** `T80pa` (the top upstream instantiates, with CEN_p/CEN_n enables). Compile order: T80_Pack, T80_MCode,
  T80_ALU, T80_Reg, T80, T80pa. Unused T80 variants are not vendored.
- **8035 (MB8884):** `t48_core` and the 25 files of upstream's T48.qip. Upstream wraps it in i8035ip.v (non-commercial
  licence, not vendored) with a 64x8 data RAM; here `rtl/dk/dk_top.v` instantiates it directly. The GHDL compile
  order is `build/donkeykong_files.sh`'s. `syn_ram-e.vhd` is an entity only; the data RAM is `dk_top.v`'s `dk_dpram`.
- **Hi-scores:** `hiscore.v`, paused through the CPU WAIT as galaga-tango does (upstream's pause.v is not used).
  It is the Tango-modified copy (changes T1-T5, made first in galaga-tango's copy), not upstream's: upstream's file
  (version 0014, sha256 `668f30e01f0062e1fc120c9b1d6f7228dd428ede5943c2ff649ebfcb3364e697`) mishandles a saved
  table restored at start-up. The changes are listed in the file's header after the version history. T4 adds a
  `vblank` input (restore checks once per frame, at the start of vertical blank); the other ports and the parameters
  are unchanged. The wrapper resets it with the core reset OR the watchdog reset, as galaga-tango's does.

## Licence notes

- The T80 files and 17 of the 25 T48 files carry BSD-3-style headers; their notices are reproduced in the top-level
  `NOTICE` and in every bitstream release.
- The 8 T48 package files (`*_pack-p.vhd`) carry only "Copyright ... Arnim Laeuger / All rights reserved", with no
  licence text. The T48 project's only licence document is its `COPYING`, the GPL version 2 text, kept here unchanged
  (`t48/COPYING`); it names no version for the project, so under its section 9 these files are used under the GPL
  version 3 in this GPL-3.0-or-later core. `NOTICE` sets this out.
- `hiscore.v` is GPL-3.0-or-later (Alan Steremberg, Jim Gregory).
