# Verification Specification & Plan: Cuboid Engine

| | |
|---|---|
| **Author** | Ali Abdullah |
| **DUT** | `rtl/cuboid_engine.v` |
| **Testbench** | `tb/` (UVM 1.2, SystemVerilog) |

## Contents

1. [Introduction](#1-introduction)
2. [Design under test](#2-design-under-test-dut-specification)
3. [Verification environment architecture](#3-verification-environment-architecture)
4. [Verification strategy](#4-verification-strategy)
5. [Functional coverage model](#5-functional-coverage-model)
6. [Test scenarios](#6-test-scenarios)
7. [Sign-off criteria](#7-sign-off-criteria)
8. [Running the tests](#8-running-the-tests)
9. [Verification status](#9-verification-status)

## 1. Introduction

### 1.1 Purpose

This document defines the verification strategy, architecture and coverage goals for the Cuboid Engine (`cuboid_engine.v`). The goal is to show functional correctness of the DUT with a UVM testbench using constrained-random and directed stimulus, protocol assertions, and functional coverage.

### 1.2 Acronyms

| Term | Meaning |
|---|---|
| DUT | Design Under Test |
| UVM | Universal Verification Methodology |
| CRV | Constrained Random Verification |
| TB | Testbench |
| SVA | SystemVerilog Assertions |
| FSM | Finite State Machine |

### 1.3 Changes from Rev 1

- Area is specified as **modulo 2^32** (the 32-bit `area_out` wraps). The limit is documented instead of implied (section 2.2).
- Constraint ranges, coverage bins and the test list were aligned with what the testbench actually does (sections 4 to 6).
- Added: an `out_ready` sink component, input idle gaps, protocol assertions, passive-agent mode and a reset test.
- Sign-off criteria list explicit, justified code-coverage waivers, and the status section states what was and was not measured (sections 7 and 9).

## 2. Design Under Test (DUT) Specification

### 2.1 Interface signals

| Signal | Direction | Width | Description |
|---|---|---|---|
| `clk` | Input | 1 | System clock |
| `rst_n` | Input | 1 | Active-low asynchronous reset (release assumed synchronous to `clk` by the integrator) |
| `in_data` | Input | 16 | Input word stream (length, then width, then height) |
| `in_valid` | Input | 1 | Input data valid |
| `in_ready` | Output | 1 | DUT can accept an input word |
| `area_out` | Output | 32 | Surface area, **modulo 2^32** |
| `vol_out` | Output | 64 | Volume (the true maximum needs only 48 bits) |
| `perim_out` | Output | 32 | Perimeter |
| `out_valid` | Output | 1 | Output data valid |
| `out_ready` | Input | 1 | Downstream can accept the result |

### 2.2 Functional requirements

The DUT consumes three 16-bit words (L, W, H) and returns three results.

| Result | Definition | Maximum (L = W = H = 65535) | Notes |
|---|---|---|---|
| Area | `(2 * (L*W + W*H + H*L)) mod 2^32` | True value 25,769,017,350, so `area_out` = 4,294,180,870 (0xFFF40006) | **The 32-bit port wraps.** It is guaranteed to wrap when all of L, W, H are 26,755 or larger. Wrapping is intended behavior, not an error. |
| Volume | `L * W * H` | 281,462,092,005,375 | Fits in 48 bits; the 64-bit port never overflows. |
| Perimeter | `4 * (L + W + H)` | 786,420 | Fits in 20 bits. |

**Handshake protocol**

- An input word is accepted only on a clock edge where `in_valid && in_ready`. A result is popped only on a clock edge where `out_valid && out_ready`.
- Words may arrive back-to-back or with idle cycles between them; the DUT waits.
- One transaction is in flight at a time. `in_ready` goes low when H is accepted and returns high only after the result has been popped. Therefore `out_valid` and `in_ready` are never high together.
- While `out_valid && !out_ready`, `out_valid` and all three result buses must stay stable.
- On reset the DUT returns to idle: `in_ready = 1`, `out_valid = 0`, and any partial or pending transaction is discarded.

### 2.3 DUT clean-ups (no functional change)

- Removed the unused `GET_L` state (the first state is now named `GET_L`; it was `IDLE`).
- `calc_area`, `calc_vol` and `calc_perim` are now reset (they were X until the first calculation).
- Arithmetic widths are explicit (32-bit area and perimeter, 64-bit volume).
- The unreachable `default` FSM branch recovers safely and is covered by waiver W1.

## 3. Verification Environment Architecture

```
                    +----------------------- cuboid_env -----------------------+
 test               |                                                          |
  |                 |   cuboid_agent (ACTIVE or PASSIVE)                       |
  |  sequences  --> |     sequencer --> driver ----------+                     |
  |                 |                                    v                     |
  |                 |     monitor <--------------- cuboid_interface <--> DUT   |
  |                 |        |                           ^     (assertions)    |
  |                 |        | analysis port             |                     |
  |                 |        v                      cuboid_sink (out_ready)    |
  |                 |   cuboid_scoreboard (reference model + coverage)         |
  |                 +----------------------------------------------------------+
```

| Component | File | Role |
|---|---|---|
| Test (`cuboid_test`) | `cuboid_test.sv` | Common base: configures the env, raises and drops objections, runs sequences, waits for the scoreboard to reach the expected count (with timeout). Derived tests are listed in section 6. |
| Environment (`cuboid_env`) | `cuboid_env.sv` | Contains the agent, scoreboard and sink; connects the agent's analysis port to the scoreboard. |
| Agent (`cuboid_agent`) | `cuboid_agent.sv` | **Active by default; passive when `is_active = UVM_PASSIVE`.** Active: driver + sequencer + monitor. Passive: monitor only. Exposes one analysis port `ap`. |
| Sequencer (`cuboid_sequencer`) | `cuboid_sequencer.sv` | Routes items to the driver (active mode). |
| Driver (`cuboid_driver`) | `cuboid_driver.sv` | Drives the valid/ready input stream, with optional idle gaps before each beat. Waits for reset release and aborts the current item if reset asserts mid-item. |
| Monitor (`cuboid_monitor`) | `cuboid_monitor.sv` | Observes pins only. An input thread collects accepted beats into an in-order queue; an output thread pairs each result handshake with the oldest queued input and sends the completed transaction to the scoreboard. Flushes on reset. Holds the back-pressure and input-gap coverage. |
| Sink (`cuboid_sink`) | `cuboid_sink.sv` | Drives `out_ready`. Modes: always ready, random (percentage), burst stalls. Independent of the agent, so it also works with a passive agent. |
| Scoreboard (`cuboid_scoreboard`) | `cuboid_scoreboard.sv` | Reference model, comparison, input-range functional coverage, pass/fail summary. |
| Interface (`cuboid_interface`) | `cuboid_interface.sv` | Signals plus protocol assertions (section 4.4). |
| Sequences | `cuboid_seq.sv` | Random, corner, zero and overflow sequences. |

## 4. Verification Strategy

### 4.1 Constrained random stimulus

Each dimension (L, W, H) is drawn from the following weighted distribution (total weight 28):

| Value or range | Weight | Share |
|---|---|---|
| 0 | 2 | 7% |
| 65535 | 2 | 7% |
| 1 to 255 | 8 | 29% |
| 256 to 1000 | 8 | 29% |
| 1001 to 4095 | 3 | 11% |
| 4096 to 65534 | 5 | 18% |

The dominant "normal operating range" is 1 to 1000 (57% of draws). The wider ranges stay in the distribution so that the 4096 to 65534 coverage bin and area wrap-around are reachable. Rev 1 used `:=` on the range, which gave every value in the range the full weight and made 0 and 65535 almost impossible to hit; Rev 2 uses `:/`.

**Input idle gaps.** Each input beat is preceded by a random gap of 0 cycles (60%), 1 to 3 cycles (30%) or 4 to 8 cycles (10%), to test that the DUT waits correctly mid-transaction.

**Directed sequences**

| Sequence | Transactions | Content |
|---|---|---|
| `cuboid_seq` | configurable | Constrained random |
| `cuboid_corner_seq` | 125 | Every (L, W, H) combination of one representative per coverage bin {0, 100, 1000, 20000, 65535} |
| `cuboid_zero_seq` | 35 | Each non-empty subset of {L, W, H} forced to 0 (7 subsets x 5), others random |
| `cuboid_overflow_seq` | 51 | 50 items with all dimensions at least 30000 (guaranteed area wrap) plus one L = W = H = 65535 |

### 4.2 Back-pressure

Back-pressure is generated by the sink, not by the test or the sequences. Modes:

- **Random:** `out_ready` high with a configurable probability per cycle (default 50%).
- **Burst:** `out_ready` low for 8 to 150 cycles, then high for 1 to 4 cycles. This produces extended stalls while a result is pending.
- **Always ready.**

The assertion `a_out_hold` and the scoreboard together check that the DUT holds and does not
drop or alter data during stalls.

### 4.3 Monitor and scoreboard (reference model)

- The monitor keeps an in-order queue of accepted inputs. On each output handshake it pops the oldest entry, attaches the observed `area_out`, `vol_out` and `perim_out`, and sends the transaction to the scoreboard. An output with no queued input, or an input that never produces an output, is a `uvm_error`.
- The scoreboard computes the expected results with 64-bit intermediate arithmetic, truncates the area to 32 bits (modulo 2^32), and compares all three results with `!==`. Any difference is a `uvm_error`. The count of wrapped-area transactions is reported.
- If zero transactions were checked, the run fails.

### 4.4 Protocol assertions (in the interface)

| Assertion | Property |
|---|---|
| `a_in_hold` | If `in_valid && !in_ready`, then next cycle `in_valid` stays high and `in_data` is stable |
| `a_out_hold` | If `out_valid && !out_ready`, then next cycle `out_valid` stays high and all result buses are stable |
| `a_busy_blocks_in` | `out_valid` implies `!in_ready` |
| `a_no_x_ctrl` | `in_ready` and `out_valid` are never X/Z after reset |
| `a_no_x_data` | Result buses are never X/Z while `out_valid` is high |
| `a_reset_state` | While in reset, the next cycle shows `in_ready = 1` and `out_valid = 0` |
| `c_in_hs`, `c_out_hs`, `c_out_stall3` | Cover: input handshake, output handshake, 3-cycle output stall |

Assertion failures are reported through `uvm_error`, so they count toward the pass criteria.

### 4.5 Passive mode

In passive mode the agent builds only the monitor. `cuboid_passive_test` sets `is_active = UVM_PASSIVE` and drives the input pins from the test, standing in for an upstream block. The scoreboard, coverage, assertions and sink work unchanged.

### 4.6 Reset testing

`cuboid_reset_test` injects an asynchronous reset (2 to 5 cycles) mid-input, while a result is pending, and during calculation. The driver drops the item in flight, the monitor discards the DUT's partial state, and a final block of 20 transactions must all pass to prove recovery.

## 5. Functional Coverage Model

| Covergroup / point | Location | Bins |
|---|---|---|
| `cp_L`, `cp_W`, `cp_H` | scoreboard (`cg_cuboid`) | 0, 1 to 255, 256 to 4095, 4096 to 65534, 65535 |
| `cx_LWH` | scoreboard | Cross of the three: 5 x 5 x 5 = 125 bins |
| `cp_area_ovf` | scoreboard | Area wrapped / not wrapped |
| `cp_out_ready` | monitor (`cg_out_ready`) | `out_ready` high / low while `out_valid` |
| `cp_stall` | monitor (`cg_stall`) | Stall length before the result is popped: 0, 1 to 3, 4 to 15, 16 or more |
| `cp_in_gap` | monitor (`cg_in_gap`) | Idle cycles between input beats: 0, 1 to 3, 4 or more |

Coverage was judged per test from the run logs; no merged coverage database was built (see section 9). Random stimulus alone does not close `cx_LWH` (the rarest bin has a probability of about 0.04% per transaction); the corner and passive tests close it deterministically.

## 6. Test Scenarios

| Test | Transactions | Sink mode | Purpose |
|---|---|---|---|
| `cuboid_base_test` | 600 random | Random 50% | Standard constrained-random regression (default test) |
| `cuboid_corner_test` | 211 (125 + 35 + 51) | Random 50% | All 125 cross bins, zeros and area wrap-around |
| `cuboid_backpressure_test` | 200 random | Burst stalls (8 to 150 cycles) | Long `out_ready` stalls; no data loss or change |
| `cuboid_passive_test` | 225 (125 corner + 100 random) | Random 50% | Passive agent observing pin-level stimulus |
| `cuboid_reset_test` | 20, then 3 x 6 (reset-affected), then 20 | Random 50% | Mid-transaction asynchronous reset and recovery |

Select a test with `+UVM_TESTNAME=<name>`.

## 7. Sign-off Criteria

Verification is complete when all of the following hold:

1. **Tests:** every test in section 6 passes with 0 `uvm_error` and 0 `uvm_fatal` (including assertions), over at least 10 random seeds per test.
2. **Functional coverage:** 100% of every covergroup in section 5, judged per test group as listed in section 9.
3. **Code coverage on the RTL:** not measured in this phase (merging coverage databases was too slow in the available environment). If measured later, the target is 100% line, branch and toggle with only the waivers below.

| Waiver | Item | Justification |
|---|---|---|
| W1 | FSM `default` branch (line and branch) | States 5 to 7 are unreachable; the branch is for safe recovery only. |
| W2 | `vol_out[63:48]`, `calc_vol[63:48]` toggle | The maximum volume is 65535^3, which is below 2^48, so these bits are always 0. |
| W3 | `perim_out[31:20]`, `calc_perim[31:20]` toggle | The maximum perimeter is 786,420, which is below 2^20, so these bits are always 0. |

## 8. Running the tests

Compile `cuboid_engine.v` together with `testbench.sv` (which includes the other testbench files), then run with `+UVM_TESTNAME=<test>` and a different random seed per run. Example with Synopsys VCS (adjust to your flow):

```
vcs -sverilog -full64 -ntb_opts uvm-1.2 -timescale=1ns/1ps +incdir+tb \
    rtl/cuboid_engine.v tb/testbench.sv -o simv

./simv +UVM_TESTNAME=cuboid_corner_test +ntb_random_seed=201
```

Do not put quotes around the test name. Rerun a seed only to reproduce a failure.

Suggested seed ranges:

| Test | Seeds | Runs |
|---|---|---|
| `cuboid_base_test` | 1 to 30 | 30 |
| `cuboid_backpressure_test` | 101 to 120 | 20 |
| `cuboid_corner_test` | 201 to 210 | 10 |
| `cuboid_passive_test` | 301 to 310 | 10 |
| `cuboid_reset_test` | 401 to 420 | 20 |

## 9. Verification Status

| Item | Status |
|---|---|
| TB and UVM compile (slang frontend with UVM source) | Clean: 0 errors |
| DUT behavior (Icarus Verilog replica of driver, sink, monitor, scoreboard and assertion checks; 600 items with idle gaps, burst stalls, 6 resets) | 0 mismatches, 0 assertion violations |
| Full UVM simulation (VCS, UVM 1.2) | All five tests run; 0 `UVM_ERROR` and 0 `UVM_FATAL` |
| Code coverage on the RTL | Not measured |

Per-test results (seeds are those of the logs reviewed):

| Test | Seed | Checked / failed | Scoreboard functional coverage | Notes |
|---|---|---|---|---|
| `cuboid_base_test` | 1 | 600 / 0 | 96.48% | 35 area wraps; out_ready 100%, stall 75%, in_gap 100% |
| `cuboid_backpressure_test` | 107 | 200 / 0 | 91.68% | 17 area wraps; out_ready 100%, stall 100%, in_gap 100% |
| `cuboid_reset_test` | 400 | 54 / 0 | 85.92% | 3 resets, 3 items dropped by the driver, 2 transactions flushed by the monitor (In = 55, Out = 54) |
| `cuboid_corner_test` | 201 | 211 / 0 | 100% | 68 area wraps; out_ready 100%, stall 75%, in_gap 100% |
| `cuboid_passive_test` | 301 | 225 / 0	| 100% | 22 area wraps; out_ready 100%, stall 75%, in_gap 100% |

Log screenshots are in `results/`.

**Scope.** Sign-off here rests on passing tests plus functional coverage read per test from the logs. No merged coverage database was built and code coverage was not measured, so waivers W1 to W3 are not yet exercised. The corner and passive tests close the L/W/H cross. The base, backpressure and reset runs are below 100% by design: each covers what it targets (for example, the backpressure test hits the mid and long stall bins and almost never the no-stall bin). `cp_stall` is expected to close from the base test (no-stall to mid bins) plus the backpressure test (mid and long bins); this is inferred from the stimulus, not confirmed by a merged run. The
criterion of at least 10 seeds per test is a target; the number of seeds actually run per test is not recorded in this document.
