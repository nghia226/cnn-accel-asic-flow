# Results and signoff details

All numbers below come from a single end-to-end run of the flow:

| Item | Value |
|---|---|
| Flow | OpenROAD Flow Scripts, OpenROAD 26Q4-2853 |
| Platform | nangate45 (FreePDK45), typical corner |
| Design | `myip_v1_0` (`cnn_accel`), 20-lane 1D-CNN accelerator + AXI4-Lite |
| Hard macros | 4 × `fakeram45_1024x32` (`WeightRAM`) |
| Clock | `core_clock`, 20 ns (50 MHz), I/O delay 4 ns |
| Core utilization target | 40 %, `PLACE_DENSITY_LB_ADDON = 0.20` |
| Threads | 12 (total wall-clock runtime ~4 h 35 m) |
| Errors / warnings (finish) | 0 errors, 2 warnings (Qt wayland plugin, STA power activity) |

## Stage-by-stage progression

Every stage re-runs static timing on its own database, tracking how area,
utilization, timing and power evolve through the flow.

| Stage | Instances (excl. fill) | Design area (µm²) | Utilization | Setup WS (ns) | Hold WS (ns) | Total power (mW) |
|---|---|---|---|---|---|---|
| Synthesis | 492,286 | 1,044,418 | — | — | — | — |
| Floorplan | 492,289 | 1,044,419 | 40.0 % | +14.47 | +0.038 | 54.47 |
| Global placement | 483,013 | 1,046,867 | 40.1 % | +12.84 | +0.048 | 55.04 |
| Detailed placement | 483,934 | 1,048,318 | 40.2 % | +12.90 | +0.048 | 55.11 |
| CTS | 510,560 | 1,077,308 | 41.3 % | +13.79 | +0.021 | 76.90 |
| Global route | 515,347 | 1,085,231 | 41.6 % | +14.03 | +0.101 | 77.84 |
| Finish (routed, RCX) | 515,347 (+708,082 fill) | 1,085,231 | 41.6 % | +13.68 | +0.035 | 77.66 |

The jump from Detailed Placement to CTS adds ~26.6k clock buffers/inverters and
~21.8 mW because the 91.5k-FF clock tree is now buffered and active in the
power estimate. Global route adds ~4.8k repair/hold cells (raising hold slack to
+101 ps before detailed routing parasitics bring final hold slack to +35 ps).

## Final timing

| Check | Value |
|---|---|
| Setup WNS / TNS | 0.00 ns / 0.00 ns |
| Hold WNS / TNS | +0.035 ns / 0.00 ns |
| Worst setup slack (overall) | +13.68 ns (`s00_axi_wvalid` → `axi_rdata[30]`) |
| Worst setup slack (reg-to-reg) | +15.86 ns (`controller.context_rg[11]` → `feature_reader.window_reg[31][9]`) |
| Min clock period / fmax | 6.32 ns / 158.25 MHz |
| Setup / hold clock skew | 0.12 ns / 0.12 ns |
| Max slew / cap / fanout violations | 0 / 0 / 0 |
| Setup / hold violation count | 0 / 0 |

Note: `max_cap_violation_count` is `0` and the violators table is empty, though
the raw `max_capacitance_check_slack` metric reports `-0.715 fF` (-1.2 % of the
`59.36 fF` limit) after detailed RC extraction. Full paths are in
`reports/stages/6_finish.rpt`.

## Power

### By dissipation mechanism

| Component | Power (mW) | Share |
|---|---|---|
| Internal | 42.99 | 55.4 % |
| Switching | 11.86 | 15.3 % |
| Leakage | 22.82 | 29.4 % |
| **Total** | **77.66** | **100.0 %** |

### By circuit group

| Group | Internal (mW) | Switching (mW) | Leakage (mW) | Total (mW) | Share |
|---|---|---|---|---|---|
| Sequential | 31.50 | 0.00 | 6.97 | 38.47 | 49.5 % |
| Clock | 10.00 | 11.80 | 0.67 | 22.47 | 28.9 % |
| Combinational | 0.02 | 0.08 | 11.90 | 12.00 | 15.5 % |
| Macro (`WeightRAM`) | 1.43 | 0.01 | 3.19 | 4.62 | 6.0 % |
| **Total** | **42.99** | **11.86** | **22.82** | **77.66** | **100.0 %** |

Sequential and clock power together account for **78.4 %** of total power,
reflecting the 91,540 flip-flops used to implement the 4-group × 20-bank LDM.
Power estimates are vectorless at OpenSTA's default switching activity.

## Routing

| Metric | Value |
|---|---|
| Signal nets / special nets | 590,976 / 2 (VDD, VSS) |
| Detailed-route wirelength | 18,626,583 µm (18.63 m) |
| Vias | 4,759,844 (all single-cut on nangate45) |
| DRC violations, iter 0 → 6 | 288,847 → 143,063 → 128,596 → 6,480 → 160 → 1 → **0** |
| Antenna violations (global / detailed) | 0 / 0 |
| Antenna diodes inserted | 0 (no antenna diode cell in nangate45) |

## Clock tree

| Metric | Value |
|---|---|
| Clock buffers / clock inverters | 21,340 / 5,284 |
| Sinks | 91,540 flip-flops + 4 SRAM macros |
| Source / target latency (worst skew pair) | 0.91 ns / 0.79 ns |
| Setup / hold skew | 0.12 ns / 0.12 ns |

| Clock distribution | Clock tree on layout |
|---|---|
| ![Clock distribution](../images/cts_clock.webp) | ![Clock tree layout](../images/cts_clock_layout.webp) |

## Synthesis cell mix (top cells)

| Cell | Count | Area (µm²) |
|---|---|---|
| `MUX2_X1` | 131,228 | 244,347 |
| `DFF_X1` | 88,194 | 398,813 |
| `BUF_X1` | 31,947 | 25,494 |
| `AOI21_X1` | 24,164 | 25,710 |
| `OAI21_X1` | 21,575 | 22,956 |
| `INV_X1` | 18,687 | 9,941 |
| `AOI22_X1` | 18,163 | 24,157 |
| `OAI221_X1` | 17,136 | 27,349 |
| `NAND3_X1` | 14,620 | 15,556 |
| `NAND2_X1` | 13,474 | 10,752 |
| `fakeram45_1024x32` (macro) | 4 | 65,624 |

Full breakdown: `reports/synth_stat.txt`; structural check: `reports/synth_check.txt`.

## Reliability

| Check | Result |
|---|---|
| IR drop VDD, worst / average | 0.40 mV / 0.18 mV (0.04 % of 1.1 V) |
| IR drop VSS, worst / average | 0.54 mV / 0.18 mV (0.05 %) |
| Worst VDD at instance | 1.0996 V |
| Logic equivalence, post-CTS (`4_rsz_lec`) | Passed (`Circuits are IDENTICAL`) |
| Logic equivalence, final (`6_final_lec`) | Skipped (`LEC_CHECK=0`, host RAM limit ~14 GB) |

## Where each number comes from

| Question | File |
|---|---|
| Final timing, power, area | `reports/stages/6_finish.rpt` |
| Machine-readable QoR | `reports/metrics/6_report.json` |
| Per-stage metrics | `reports/metrics/*.json` |
| Stage STA reports | `reports/stages/*.rpt` |
| Routing DRC | `reports/stages/5_route_drc.rpt` (empty = clean) |
| Cell statistics | `reports/synth_stat.txt` |
| Layout screenshots | `images/` |
