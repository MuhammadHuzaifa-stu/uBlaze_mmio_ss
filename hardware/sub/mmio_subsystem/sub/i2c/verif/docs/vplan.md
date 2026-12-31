# I2C Core (`i2c_core`) — Verification Plan

**DUT:** `i2c_core` (instantiating `i2c_master`) — RTL baseline **v1.0**  
**Reference Specification:** `verif/docs/i2c_design_spec.md`  
**Simulator:** Xilinx Vivado XSIM 2019.2 (SystemVerilog + UVM 1.2 + `xcrg`)  
**Verification Stages:**
* **Stage 0 (`sv_legacy/`):** Procedural baseline (4 happy-path tests at 100 kHz).
* **Stage 1 (`sv_layered/`):** Class-based layered SV TB (OOP, interfaces, mailboxes/semaphores, constrained random, scoreboard, `covergroup`).
* **Stage 2 (`uvm/`):** Full UVM 1.2 environment (MMIO + I2C agents, virtual sequences, TLM scoreboard, coverage subscriber, factory override).

---

## 1. Verification Objectives & Scope

### In Scope
1. **MMIO Register Interface:** `DVSR_REG` write, `CMD_DATA_REG` write, `STATUS_RX_REG` readback (`dout`, `rdy`, `ack`, `done`), address aliasing (`addr[0]`-only write decode), ignored writes when `cs=0` or `wr_en=0` or `rdy=0`.
2. **I2C Master Protocol Compliance:** Valid START, Repeated-START, STOP, 8-bit MSB-first Write + Slave ACK/NACK sampling, 8-bit MSB-first Read + Master ACK/NACK generation, open-drain (`0`/`Z`) signaling, SDA stability while SCL is high, bus-free state after STOP.
3. **Clock & Timing Accuracy:** Exact quarter/half-bit periods and SCL frequency across Standard (100 kHz), Fast (400 kHz), Fast-Mode Plus (1 MHz), and boundary `dvsr` values.
4. **Transaction Scenarios:** Single-byte write/read, multi-byte burst write/read (up to and across BFM wrap boundary), back-to-back transactions (with and without idle gaps), chained repeated-START transfers (EEPROM random-read pattern), slave NACK handling (wrong slave address, out-of-range memory address).
5. **Reset & Error/Corner Cases:** Power-on reset defaults, mid-transaction asynchronous `arst_n` recovery (in `START`, `DATA`, `HOLD`, `RESTART`, `STOP`), illegal commands in `IDLE`, reserved commands (`3'b101`–`3'b111`) in `HOLD`, and known v1.0 RTL defect reproduction.

### Out of Scope (Non-Goals per Design Spec)
* Slave clock stretching (`scl` is output-only).
* Multi-master arbitration and bus-busy detection.
* Hardware 10-bit addressing (software-composed only) and interrupts/DMA.

---

## 2. Verification Architecture

Because `i2c_core` sits between two distinct interfaces, both `sv_layered/` and `uvm/` follow a **2-interface architecture**:

```mermaid
flowchart LR
    subgraph ENV["Verification Environment (sv_layered / UVM)"]
        GEN["Generator / Virtual Sequencer\n(Directed + Constrained-Random Seqs)"]
        MMIO_DRV["MMIO Driver"]
        MMIO_MON["MMIO Monitor"]
        I2C_MON["I2C Bus Passive Monitor\n+ Protocol/Timing Checker"]
        SCB["Scoreboard + Ref Model"]
        COV["Functional Coverage Collector"]
    end

    MMIO_IF["mmio_if\n(clk, arst_n, cs, wr_en,\nrd_en, addr, wdata, rdata)"]
    DUT["DUT: i2c_core\n(i2c_master)"]
    I2C_IF["i2c_if\n(scl, sda + pullups)"]
    SLV["I2C Slave BFM\n(OpenCores / Reactive Slave)"]

    GEN --> MMIO_DRV
    MMIO_DRV --> MMIO_IF
    MMIO_IF --> DUT
    MMIO_IF --> MMIO_MON
    DUT <--> I2C_IF
    I2C_IF <--> SLV
    I2C_IF --> I2C_MON

    MMIO_MON --> SCB
    I2C_MON --> SCB
    MMIO_MON --> COV
    I2C_MON --> COV
```

### Checking Strategy (Self-Checking, Zero Manual Waveform Inspection)
1. **End-to-End Scoreboard (`i2c_scoreboard`):**
   * Receives **MMIO-side transactions** (expected intent: `DVSR` writes, `START`/`RESTART`/`STOP`/`WR`/`RD` commands, `wdata`, and sampled `rdata` `{ack, rdy, dout}` when `rdy` returns high).
   * Receives **I2C-bus-side decoded transactions** from the passive I2C monitor (actual observed `START`, `RESTART`, `STOP`, 8-bit wire data, wire ACK/NACK bit, measured SCL/START/STOP pulse widths in clock cycles).
   * **Checks:**
     * Every `WR_CMD` byte driven on MMIO matches the exact 8 bits observed on `sda`/`scl` MSB-first.
     * The `ack` bit (`rdata[9]`) reported on MMIO matches the 9th bit observed on `sda` (`0`=ACK, `1`=NACK).
     * Every `RD_CMD` byte observed from the slave on `sda`/`scl` matches `dout` (`rdata[7:0]`), and the 9th bit observed on `sda` matches the requested `nack` (`wdata[0]`).
     * Every `START`, `RESTART`, and `STOP` issued on MMIO produces the corresponding bus condition (and no spurious conditions).
     * Reset cleanly flushes scoreboard in-flight state and verifies bus returns to `SCL=H, SDA=H` with `rdata == 32'h0000_0100`.
2. **SVA Assertions & Protocol/Timing Checker (`i2c_assertions.sv` + `i2c_if` / I2C Monitor):**
   * *Vivado 2019.2 XSIM support:* Basic concurrent SVA (`assert property`, `|->`, `|=>`, `##N`, `disable iff`, `$rose`/`$fell`/`$stable`/`$past`) and `bind` are natively evaluated in Vivado 2019.2 XSIM, so `common/i2c_assertions.sv` runs live in simulation. Complement it with cycle-count timing checks and watchdog timeouts inside the I2C monitor/interface (avoiding XSIM-unsupported deferred assertions `assert #0`/`final`, `expect`, and procedural concurrent assertions):
     * **Open-drain check:** Master never drives `1'b1` strongly (only `1'b0` or `1'bz`, observed via pull-up `1'b1`, never `X` after reset).
     * **SDA stability during SCL high:** No `sda` transition while `scl === 1'b1` except legitimate `START` (`sda` falling) and `STOP` (`sda` rising).
     * **Timing check:** Measured SCL high width = `2*(dvsr+1)` cycles, SCL low width = `2*(dvsr+1)` cycles, total bit period = `4*(dvsr+1)` cycles (within ±1 cycle tolerance for pipeline edge).
     * **Bus-free check:** After `STOP`, both `scl` and `sda` remain high for at least `half + 1` cycles before any subsequent `START`.
     * **Ready/Done handshake check:** `rdy` drops within 1 cycle of accepted command and returns high within expected cycle bound (watchdog timeout catches hangs like `BUG-01`).

---

## 3. Feature List & Traceability Matrix

| Feature ID | Category | Description | Verification Method | Mapped Tests |
| :--- | :--- | :--- | :--- | :--- |
| `F01` | Reset | Async `arst_n` resets `dvsr_reg=0`, `CS=IDLE`, `rdy=1`, `dout=0`, `ack=0`, releases `scl=Z`, `sda=Z` | Scoreboard + Immediate asserts | `TC01`, `TC10` |
| `F02` | MMIO Regs | `DVSR_REG` write (`addr[0]==0`), `CMD_DATA_REG` write (`addr[0]==1`), address aliasing (`addr[4:1]` ignored), combinational `rdata` across any `addr`, ignored writes when `cs=0`/`wr_en=0` | Directed + Random MMIO tests | `TC02`, `TC09` |
| `F03` | Bus Primitives | Atomic `START`, `STOP`, `RESTART`, and `START_CMD` issued in `HOLD` acting as `RESTART` | I2C Monitor + Timing Checker | `TC03`, `TC06`, `TC09` |
| `F04` | Write Path | Single-byte and multi-byte burst write; MSB-first serialization; slave ACK (`0`) and NACK (`1`) capture on `rdata[9]` | Scoreboard + BFM | `TC03`, `TC05`, `TC07`, `TC11` |
| `F05` | Read Path | Single-byte and multi-byte burst read (via Repeated-START); `dout` capture on `rdata[7:0]`; master ACK (`din[0]=0`) mid-burst and NACK (`din[0]=1`) on final byte | Scoreboard + BFM | `TC04`, `TC05`, `TC06`, `TC11` |
| `F06` | Clock Rates | Accurate SCL frequency for 100 kHz (`dvsr=250`), 400 kHz (`dvsr=62/63`), 1 MHz (`dvsr=25`), plus min/max valid `dvsr` (`1` .. `16'h7FFF`) | Timing Checker + Covergroup | `TC08`, `TC11`, `TC13` |
| `F07` | Error / Negative | Slave NACK on wrong 7-bit address; Slave NACK on out-of-range memory addr (`> 0x0F`); non-`START` commands ignored in `IDLE`; commands ignored while busy (`rdy=0`) | Scoreboard + Negative Tests | `TC07`, `TC09` |
| `F08` | Mid-Op Reset | Async `arst_n` asserted mid-`START`, mid-`WR`/`RD` (data & ACK phases), mid-`HOLD`, mid-`STOP`, followed by clean recovery transaction | Scoreboard + Reset Test | `TC10` |
| `F09` | Stress / Random | Constrained-random mix of WR/RD, burst lengths (1–16+), random data (`0x00`, `0xFF`, `0x55`, `0xAA`, random), random `dvsr`, back-to-back & idle-gap traffic | Constrained-Random + Coverage | `TC11` |
| `F10` | v1.0 RTL Bugs | Targeted reproduction of known v1.0 RTL caveats (logged as expected defects on v1.0, must pass on v1.1) | Bug-Hunting Tests | `TC12`–`TC15` |

---

## 4. Test Plan

### 4.1 Core Verification Tests (Must Pass on RTL v1.0)

| Test ID | Test Name | Type | Description & Pass Criteria | Target Stage |
| :--- | :--- | :---: | :--- | :---: |
| `TC01` | `reset_defaults_test` | Directed | Assert/deassert `arst_n`; verify `rdata == 32'h0000_0100`, `scl === 1`, `sda === 1`, no spurious bus edges. | `sv_layered`, `uvm` |
| `TC02` | `mmio_reg_access_test` | Directed | Test `DVSR` writes at aliased even addresses (`0x0`, `0x2`, `0x1E`), `CMD` writes at aliased odd addresses (`0x1`, `0x3`, `0x1F`), writes with `cs=0` or `wr_en=0` (must not affect DUT), and reads at multiple offsets. | `sv_layered`, `uvm` |
| `TC03` | `single_write_test` | Directed | Configure 100 kHz; single-byte write to valid BFM address with boundary patterns (`0x00`, `0xFF`, `0x55`, `0xAA`, random); verify wire bytes, `ack == 0`, and BFM memory. | `sv_layered`, `uvm` |
| `TC04` | `single_read_test` | Directed | Write memory pointer + `RESTART` + 1-byte `RD_CMD` (`nack=1`) + `STOP`; verify `dout` matches BFM and master drove NACK on bit 9. | `sv_layered`, `uvm` |
| `TC05` | `burst_wr_rd_test` | Directed | Burst write & burst read of lengths 2, 4, 8, and 16 bytes (including BFM address wrap); verify master ACK (`0`) on bytes `0..N-2` and NACK (`1`) on byte `N-1`, plus full data integrity. | `sv_layered`, `uvm` |
| `TC06` | `restart_chain_test` | Directed | Back-to-back repeated-START sequences without `STOP` in between (Write → RESTART → Read → RESTART → Write → STOP), plus issuing `START_CMD` while in `HOLD` (verifying alias to `RESTART`). | `sv_layered`, `uvm` |
| `TC07` | `slave_nack_test` | Negative | (a) Write to non-existent 7-bit slave address → expect `ack == 1` (NACK) and clean `STOP` recovery; (b) Write valid slave addr + invalid memory addr (`>= 0x10`) → expect `ack == 1` and clean recovery on next valid transaction. | `sv_layered`, `uvm` |
| `TC08` | `freq_sweep_test` | Directed | Run WR + RD transactions at 100 kHz (`dvsr=250`), 400 kHz (`dvsr=62` and `63`), 1 MHz (`dvsr=25`), fast sim corner (`dvsr=2`), and slow corner (`dvsr=1000`); verify measured SCL period matches `4*(dvsr+1)`. | `sv_layered`, `uvm` |
| `TC09` | `illegal_cmd_busy_test` | Negative | (a) Issue `WR_CMD`, `RD_CMD`, `STOP_CMD`, `RESTART_CMD` while in `IDLE` → verify all ignored and bus stays idle; (b) Issue commands while `rdy == 0` (mid-transaction) → verify ignored without corrupting active transfer. | `sv_layered`, `uvm` |
| `TC10` | `mid_txn_reset_test` | Corner | Assert `arst_n=0` mid-`START1`, mid-`DATA2` (bit 3), mid-`DATA4` (bit 8), mid-`HOLD`, and mid-`STOP1`; verify immediate bus release (`scl=H, sda=H`, `rdy=1`), then re-program `DVSR` and run a clean WR/RD transaction. | `sv_layered`, `uvm` |
| `TC11` | `constrained_rand_stress_test` | Random | 200+ randomized transactions mixing WR/RD, burst lengths (1–16), valid & invalid slave/mem addresses, frequencies (`100k`/`400k`/`1M`), `STOP` vs `RESTART` endings, random inter-command delays (0–20 cycles), and `0x00`/`0xFF`/random data. | `sv_layered`, `uvm` |

### 4.2 Bug-Hunting / RTL Hardening Tests (Known v1.0 Caveats → Fix in RTL v1.1)

These tests deliberately target the RTL caveats documented in `i2c_design_spec.md` Section 9. On **RTL v1.0**, they are run with a `+RUN_V1_BUG_TESTS` switch (or separate test target) to confirm the testbench catches them; after **RTL v1.1** hardening, they move into the mandatory passing regression:

| Test ID | Bug ID | Scenario | Expected on RTL v1.0 | Expected on RTL v1.1 |
| :--- | :--- | :--- | :--- | :--- |
| `TC12` | `BUG-01` | Write a smaller `DVSR` mid-transaction while `c_reg > new_dvsr` | Watchdog timeout / ~65k-cycle stall | `DVSR` write gated/shadowed safely; no stall |
| `TC13` | `BUG-02` | Write `dvsr = 16'h8000` (MSB set) and issue `START` / `STOP` | Timing checker fails (`half` wraps to `0`) | 17-bit `half`/`c_reg` (or clamped max `dvsr`) |
| `TC14` | `BUG-03` | Issue reserved commands `3'b101`, `3'b110`, `3'b111` while in `HOLD` | Enters `DATA1` and clocks 9 spurious bits with `into=0` | Ignored safely; stays in `HOLD` with `rdy=1` |
| `TC15` | `BUG-04` / `BUG-05` | (a) Issue `START` right after reset without writing `DVSR`; (b) Check `sda` for 1-cycle `into`/`sda_reg` skew at `DATA1`/`bit 7→8` | (a) Runs at 25 MHz (`dvsr=0`); (b) 1-cycle glitch/skew while `scl=0` | (a) Safe default `dvsr=250`; (b) `into` registered with `sda_reg` |

---

## 5. Functional Coverage Plan

All covergroups are sampled cleanly via transaction objects in `sv_layered` / UVM (`uvm_subscriber`) and exported with Vivado `xcrg`.

> **Active-Low ACK Polarity:** In I2C and `i2c_master.sv`, `ack = rx_reg[0]` is **active-low** (`1'b0` = ACK, `1'b1` = NACK). All covergroups (`common/i2c_coverage.sv`, `cg_i2c_txn`, and `cg_i2c_fsm`) use `got_ack = {1'b0}` and `got_nack = {1'b1}`.

### 5.1 Transaction-Level Covergroup (`cg_i2c_txn`)

| Coverpoint / Cross | Sampled Item | Bins | Target |
| :--- | :--- | :--- | :---: |
| `cp_op` | Transaction type | `SINGLE_WR`, `SINGLE_RD`, `BURST_WR`, `BURST_RD`, `RESTART_CHAIN` | 100% |
| `cp_freq` | Active `dvsr` during transaction | `f_100k = {249, 250}`, `f_400k = {61, 62, 63}`, `f_1M = {24, 25}`, `f_fast_sim = {[1:10]}`, `f_other = default` | 100% (excl. default) |
| `cp_burst_len` | Number of data bytes | `len_1 = {1}`, `len_small = {[2:4]}`, `len_med = {[5:15]}`, `len_full = {16}` | 100% |
| `cp_wr_data` | Data byte written | `all_zeros = {8'h00}`, `all_ones = {8'hFF}`, `alt_55 = {8'h55}`, `alt_aa = {8'hAA}`, `mid_range = {[8'h01:8'hFE]}` (4 auto bins) | 100% |
| `cp_rd_data` | Data byte read | `all_zeros = {8'h00}`, `all_ones = {8'hFF}`, `other = {[8'h01:8'hFE]}` (4 auto bins) | 100% |
| `cp_slave_ack` | Slave ACK/NACK on `WR_CMD` | `got_ack = {1'b0}`, `got_nack = {1'b1}` | 100% |
| `cp_master_nack` | Master ACK/NACK driven on `RD_CMD` | `send_ack = {1'b0}`, `send_nack = {1'b1}` | 100% |
| `cp_end_type` | Frame terminator | `END_STOP`, `END_RESTART` | 100% |
| `cp_addr_hit` | Slave/memory address validity | `VALID_SLAVE_VALID_MEM`, `VALID_SLAVE_OOB_MEM`, `INVALID_SLAVE` | 100% |
| `cx_op_freq` | `cross cp_op, cp_freq` | All transaction types exercised across 100 kHz, 400 kHz, 1 MHz | 100% |
| `cx_op_end` | `cross cp_op, cp_end_type` | Write/Read frames ending with both `STOP` and `RESTART` | 100% |

### 5.2 Command & White-Box FSM Covergroup (`cg_i2c_fsm`, optional/white-box)

| Coverpoint / Cross | Bins | Target |
| :--- | :--- | :---: |
| `cp_cmd` | `START_CMD`, `WR_CMD`, `RD_CMD`, `STOP_CMD`, `RESTART_CMD` | 100% |
| `cp_cmd_in_idle` | Valid (`START_CMD`) vs. ignored (`WR`/`RD`/`STOP`/`RESTART`) in `IDLE` | 100% |
| `cp_state` | All 12 states: `IDLE`, `HOLD`, `START1`, `START2`, `DATA1`, `DATA2`, `DATA3`, `DATA4`, `DATA_END`, `RESTART`, `STOP1`, `STOP2` | 100% |
| `cp_trans` | All 14 legal FSM state transition arcs (`IDLE=>START1`, `START1=>START2`, `START2=>HOLD`, `HOLD=>DATA1`, `DATA1=>DATA2`, `DATA2=>DATA3`, `DATA3=>DATA4`, `DATA4=>DATA1`, `DATA4=>DATA_END`, `DATA_END=>HOLD`, `HOLD=>STOP1`, `STOP1=>STOP2`, `STOP2=>IDLE`, `HOLD=>RESTART`, `RESTART=>START1`) | 100% |
| `cp_reset_state` | `arst_n` asserted during `IDLE`, `START1/2`, `HOLD`, `DATA1..4`, `STOP1/2` | 100% |
| `cx_cmd_ack` | `cross cp_cmd, cp_slave_ack` with `ignore_bins` for non-write commands (`START`, `STOP`, `RESTART`, `RD`) | 100% |

---

## 6. UVM-Specific Verification Milestones (Stage 2)

To ensure Stage 2 (`verif/uvm/`) covers the full skill set expected in ASIC DV roles, the UVM environment must demonstrate:

1. **Two Reusable Agents:**
   * `mmio_agent` (Active): `mmio_seq_item`, `mmio_sequencer`, `mmio_driver`, `mmio_monitor`, `mmio_agent_cfg`.
   * `i2c_agent` (Passive initially with OpenCores BFM, or Active with reactive UVM slave responder): `i2c_seq_item`, `i2c_monitor`, `i2c_agent_cfg`.
2. **Configuration & Factory Mechanics:**
   * Virtual interfaces and agent configs passed cleanly via `uvm_config_db`.
   * At least one **factory override test** (e.g., overriding base `mmio_seq_item` with an error/glitch item via `set_type_override_by_type`).
3. **TLM & Scoreboarding:**
   * `uvm_analysis_port` → `uvm_tlm_analysis_fifo` (or `uvm_analysis_imp_decl`) connecting both monitors into `i2c_scoreboard` and `i2c_cov_collector` (`uvm_subscriber`).
4. **Virtual Sequencer & Layered Sequence Library:**
   * Low-level byte/primitive sequences (`i2c_start_seq`, `i2c_wr_byte_seq`, `i2c_rd_byte_seq`, `i2c_stop_seq`, `i2c_restart_seq`).
   * High-level transaction sequences (`i2c_wr_txn_seq`, `i2c_rd_txn_seq`, `i2c_burst_seq`, `i2c_nack_seq`, `i2c_rand_seq`).
   * Virtual sequences coordinating `DVSR` configuration, traffic, and reset injection.
5. **Clean Objection & Phase Management:**
   * Proper `raise_objection` / `drop_objection` in tests (with drain time), zero `UVM_ERROR` / `UVM_FATAL` on passing regressions.
6. *(Optional Stretch Goal)*: 2-register **UVM RAL** model (`DVSR_REG`, `CMD_DATA_REG`) + `mmio_reg_adapter`.

---

## 7. Sign-Off / Closure Criteria

| Criterion | Stage 1 (`sv_layered`) | Stage 2 (`uvm`) |
| :--- | :---: | :---: |
| Core Tests (`TC01`–`TC11`) passing with 0 errors | Required | Required |
| Multiple random seeds (`SEED=1..5`) passing on `TC11` | Required | Required |
| Protocol & Timing Checker 0 violations | Required | Required |
| `cg_i2c_txn` functional coverage (`xcrg`) | ≥ 95% | 100% |
| `cg_i2c_fsm` state & transition coverage (`xcrg`) | 100% | 100% |
| v1.0 Bug-Hunting Tests (`TC12`–`TC15`) reproduced & documented | Recommended | Required |
| RTL v1.1 hardening + full regression (`TC01`–`TC15`) 100% pass | — | Post-UVM Closure |

---

## 8. Progress Tracker

| Test / Milestone | `sv_legacy` | `sv_layered` | `uvm` | Notes |
| :--- | :---: | :---: | :---: | :--- |
| `TC01` Reset defaults | — | [ ] | [ ] | |
| `TC02` MMIO reg access & aliasing | — | [ ] | [ ] | |
| `TC03` Single-byte write | Partial | [ ] | [ ] | |
| `TC04` Single-byte read | Partial | [ ] | [ ] | |
| `TC05` Burst write & read | Pass (16B) | [ ] | [ ] | `sv_legacy` Tests 1–4 passing after wiring `rdata[10]` |
| `TC06` Repeated-START chain | — | [ ] | [ ] | |
| `TC07` Slave NACK handling | — | [ ] | [ ] | |
| `TC08` Frequency sweep (100k/400k/1M) | 100k only | [ ] | [ ] | |
| `TC09` Illegal cmds in `IDLE` & busy writes | — | [ ] | [ ] | |
| `TC10` Mid-transaction async reset | — | [ ] | [ ] | |
| `TC11` Constrained-random stress | — | [ ] | [ ] | |
| `TC12`–`TC15` v1.0 bug-hunting tests | — | [ ] | [ ] | Reproduce on v1.0, close on v1.1 |
