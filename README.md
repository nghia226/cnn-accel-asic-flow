# 1D-CNN Accelerator ASIC — RTL-to-GDSII Physical Design Flow

A complete, reproducible RTL-to-GDSII implementation of a **20-lane 1D-CNN
accelerator** with an AXI4-Lite slave interface (`myip_v1_0`) and four hard
SRAM macros on the open **FreePDK45 / Nangate45** standard-cell library, built
with [OpenROAD Flow Scripts](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts)
and signed off for timing, power, IR drop and DRC.

![Flow](https://img.shields.io/badge/flow-OpenROAD-blue)
![PDK](https://img.shields.io/badge/PDK-FreePDK45%20%2F%20Nangate45-green)
![Scale](https://img.shields.io/badge/scale-515k%20stdcells%20%2B%204%20SRAM%20macros-orange)
![Signoff](https://img.shields.io/badge/signoff-0%20setup%20%2F%200%20hold%20%2F%200%20DRC-brightgreen)

<p align="center">
  <img src="images/layout_full.webp" width="440" alt="Final routed layout with power grid">
  <img src="images/routing.webp" width="440" alt="Detailed routing">
</p>

## Design at a glance

| Item | Value |
|---|---|
| Function | 1D-CNN accelerator (`CNN_Core_v3`) with AXI4-Lite wrapper (`myip_v1_0`) |
| Architecture | 20-lane parallel ALU array (16-bit signed Q6 MAC, MAC+ReLU, ADD, MaxPool), 4-group × 20-bank LDM, Context/Bias/Weight RAMs |
| RTL | Verilog-2001, 20 source files (`rtl/`) |
| Hard macros | 4 × `fakeram45_1024x32` SRAM macros (8192 × 16-bit `WeightRAM`) |
| Process | FreePDK45, NangateOpenCellLibrary, typical corner |
| Constraint | 20 ns clock (50 MHz), input/output delay 4 ns |
| Die / core area | 2.618 mm² (1617.9 × 1617.9 µm) / 2.608 mm² |
| Instances | 515,343 standard cells (91,540 FFs, 21,340 clock buffers) + 4 macros + 708,082 fill |
| Design area / utilization | 1.085 mm² / **41.6 %** (40.1 % stdcell) |
| Power | 77.66 mW (internal 43.0, switching 11.9, leakage 22.8) |
| Achieved fmax | **158.25 MHz** (min period 6.32 ns) |
| Signoff | WNS 0.00, TNS 0.00, hold +0.035 ns, 0 DRC, 0 antenna, 0 DRV |

## Flow

```mermaid
flowchart LR
    RTL["rtl/*.v (20 files)<br/>AXI4-Lite + 1D-CNN Core"] --> SYN["Synthesis<br/>Yosys + ABC"]
    SYN --> FP["Floorplan & Macro Place<br/>40 % util · 4 SRAM macros"]
    FP --> PL["Placement<br/>global + resizer + detailed"]
    PL --> CTS["Clock tree synthesis<br/>91.5k FFs + 4 macros"]
    CTS --> RT["Global + detailed routing<br/>18.63 m WL · 4.76M vias"]
    RT --> FIN["Fill, merge, GDSII<br/>638 MB stream"]
    FIN --> SGN["Signoff<br/>RCX · STA · power · IR drop · DRC"]
```

Every stage is driven by OpenROAD's flow targets (`synth`, `floorplan`, `place`,
`cts`, `route`, `finish`) with the design settings in `config/config.mk` and the
timing constraints in `constraints/cnn_accel.sdc`. The stage-by-stage
walkthrough, including architectural observations from the layout, is in
[`docs/flow.md`](docs/flow.md). The full stage-by-stage QoR progression, routing
statistics and clock tree data are in [`docs/results.md`](docs/results.md).

## Quality of results

### Timing (post-route RCX, `reports/stages/6_finish.rpt`)

| Check | Result |
|---|---|
| Setup WNS / TNS | 0.00 ns / 0.00 ns |
| Hold WNS / TNS | +0.035 ns / 0.00 ns |
| Worst setup slack | +13.68 ns (input-to-reg) / +15.86 ns (reg-to-reg) |
| Max frequency | 158.25 MHz (period_min 6.32 ns) |
| Setup / hold clock skew | 0.12 ns / 0.12 ns |
| Max slew / cap / fanout violations | 0 / 0 / 0 |
| Setup / hold violation count | 0 / 0 |

### Area and power

| Metric | Value |
|---|---|
| Total instances | 1,223,429 (515,343 stdcells + 4 macros + 708,082 fill) |
| Stdcell / macro area | 1,019,607 µm² / 65,624 µm² |
| Sequential / combinational area | 416,619 µm² / 511,649 µm² |
| Utilization | 41.6 % of a 2.608 mm² core |
| Internal / switching / leakage power | 43.0 mW / 11.9 mW / 22.8 mW |
| Total power | 77.66 mW (Sequential 49.5 %, Clock 28.9 %, Comb 15.5 %, Macro 6.0 %) |

### Reliability

| Check | Result |
|---|---|
| Detailed-route DRC | 0 violations (converged in 6 iterations: 288,847 → 0) |
| Antenna violations | 0 (global and detailed) |
| IR drop, VDD worst / average | 0.40 mV / 0.18 mV (0.04 % of 1.1 V nominal) |
| IR drop, VSS worst / average | 0.54 mV / 0.18 mV (0.05 %) |
| Logic equivalence (post-CTS) | Passed (`Circuits are IDENTICAL`) |
| Flow errors | 0 |

## More views

<details>
<summary>Placement, clock tree, congestion, IR drop and worst path</summary>

| Placement | Clock tree |
|---|---|
| ![Placement](images/placement.webp) | ![Clock tree](images/clock_tree.webp) |

| Congestion | IR drop |
|---|---|
| ![Congestion](images/congestion.webp) | ![IR drop](images/ir_drop.webp) |

| Resizer | Worst setup path |
|---|---|
| ![Resizer](images/resizer.webp) | ![Worst path](images/worst_path.webp) |

</details>

## Reproduce

Requirements: Linux or WSL2 (≥ 16 GB RAM recommended; peak memory ~13.2 GB in
signoff), and
[OpenROAD-flow-scripts](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts)
(OpenROAD 26Q4-2853 was used for the reported run; total wall-clock runtime ~4.5
hours on 12 threads).

```bash
# 1. Get the flow
git clone --depth 1 https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git
cd OpenROAD-flow-scripts && ./setup.sh   # or use the openroad/orfs Docker image

# 2. Register this design and run it
ORFS=$PWD /path/to/cnn-accel-asic-flow/scripts/run_orfs.sh

# 3. Inspect the final layout in the OpenROAD GUI
make DESIGN_CONFIG=./designs/nangate45/cnn_accel/config.mk gui_final
```

`scripts/run_orfs.sh` copies `rtl/`, `constraints/` and `config/config.mk` into
`flow/designs/nangate45/cnn_accel/`, then invokes `make` with that config.

## Repository layout

```text
cnn-accel-asic-flow/
├── config/config.mk          # ORFS design configuration (portable paths)
├── constraints/cnn_accel.sdc # 50 MHz clock and 4 ns I/O delays
├── rtl/                      # 20 synthesizable Verilog-2001 files
├── scripts/run_orfs.sh       # one-command reproduction
├── results/6_final.sdc       # final post-route SDC (large binaries excluded)
├── reports/
│   ├── stages/               # per-stage STA/DRC reports (8 files)
│   ├── metrics/              # per-stage metrics JSON from the run (16 files)
│   ├── synth_stat.txt        # synthesis cell statistics
│   └── synth_check.txt       # Yosys structural check
├── images/                   # layout, routing, clock tree, congestion, IR drop
├── docs/flow.md              # stage-by-stage methodology & layout analysis
└── docs/results.md           # full QoR breakdown per stage
```

Because the final routed databases exceed GitHub's 100 MB per-file limit
(`6_final.gds` 638 MB, `6_final.def` 636 MB, `6_final.spef` 930 MB, `6_final.v`
92 MB), only the signoff reports, machine-readable metrics JSONs, final SDC and
layout screenshots are committed. All binary deliverables are deterministically
reproduced by running `scripts/run_orfs.sh`.

## Scope and limitations

- Academic PDK only: FreePDK45 / Nangate45 typical corner, no foundry DRC/LVS
  signoff deck or multi-corner MCMM analysis.
- **LDM implemented as flip-flop arrays**: `LDM_System_v3` instantiates 4 groups
  × 20 banks of 64×16-bit distributed RAM (`LUTRAM64_2R1W`), which synthesizes
  to ~88k `DFF_X1` cells and ~131k `MUX2_X1` cells. Replacing LDM banks with
  compiled SRAM macros is the highest-leverage area/power optimization.
- **Post-CTS LEC passed; final LEC skipped**: `4_rsz_lec` proved functional
  equivalence after placement/CTS (`Circuits are IDENTICAL`). Final netlist LEC
  (`6_final_lec`) hit host memory limits (~13.9 GB) during PO collection, so
  `LEC_CHECK = 0` was set for final signoff.
- Power numbers are vectorless estimates at default switching activity, not
  gate-level simulation activity.

## Next steps

- Tighten the clock constraint from 20 ns (50 MHz) to 8–10 ns (100–125 MHz) and
  re-characterize area/power/congestion trade-offs.
- Replace the flip-flop-based `LUTRAM64_2R1W` banks with SRAM macros to cut
  sequential/clock power (currently 78.4 % of total) and die area.
- Run final netlist LEC on a ≥ 32 GB RAM host and verify GDSII against LEF in
  KLayout.
- Add multi-corner timing checks (fast/slow) to widen the +35 ps hold margin on
  the `controller -> WeightRAM` path.

## License

MIT — see [LICENSE](LICENSE).
