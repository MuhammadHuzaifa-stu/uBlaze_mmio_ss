# I2C Core & Master Controller — Design Specification

**IP Modules:** `i2c_core` (MMIO wrapper) and `i2c_master` (I2C protocol engine)  
**RTL Sources:**
* `hardware/sub/mmio_subsystem/sub/i2c/src/i2c_core.sv`
* `hardware/sub/mmio_subsystem/sub/i2c/src/i2c_master.sv`

**SoC Integration Context:**
* Connected to **MMIO Slot 10 (`S10_I2C`)** in `mmio_sys_vanilla` (base address `0xC000_0500` on the MicroBlaze FPro bus, 100 MHz system clock).
* Mapped on the **Artix-7 PA35T-EDU** board to Bank 14 (3.3 V) pins `N13` (`SCL`) and `N14` (`SDA`), driving the onboard **AT24C64D** 64 Kbit I2C EEPROM (7-bit address `0x50`).
* Reference design: *FPGA Prototyping by SystemVerilog Examples* (Pong P. Chu), Chapter 17.

---

## 1. Overview & Capabilities

`i2c_core` is a single-master, byte-oriented, software-driven I2C controller with a lightweight memory-mapped register interface. Software composes arbitrary I2C frames (7-bit or 10-bit addressing, single-byte or burst transfers, repeated-START reads) by issuing atomic bus primitives (`START`, `WRITE`, `READ`, `RESTART`, `STOP`) and polling a ready flag (`rdy`).

### Supported Features
* Programmable I2C clock frequency via a 16-bit clock divider (`DVSR`) supporting Standard (100 kHz), Fast (400 kHz), Fast-Mode Plus (1 MHz), and arbitrary custom rates.
* Open-drain `scl` and `sda` output drivers (`1'b0` / `1'bz`) with 1-cycle registered output buffers to prevent combinational glitches.
* Atomic I2C primitives: `START`, `RESTART` (repeated START), `STOP`, 8-bit `WRITE` (with slave ACK/NACK capture), and 8-bit `READ` (with configurable master ACK/NACK generation).
* Asynchronous active-low reset (`arst_n`) that immediately releases both `scl` and `sda` to high-impedance (`1'bz`).

### Explicitly Unsupported Features (Design Non-Goals)
* **No slave clock stretching:** `scl` is `output tri` only and is never sampled back by `i2c_master`.
* **No multi-master arbitration or bus-busy sensing.**
* **No TX/RX FIFOs, DMA, or interrupts:** Software polls `rdy` between commands.
* **No hardware protocol/timeout checking:** Illegal command sequences or slave hangs are not flagged in hardware.

---

## 2. Architecture & Block Diagram

```mermaid
flowchart LR
    subgraph MMIO["FPro MMIO Bus (100 MHz)"]
        BUS["cs, wr_en, rd_en\naddr[4:0], wdata[31:0]\nrdata[31:0]"]
    end

    subgraph CORE["i2c_core"]
        DEC["Addr Decode\naddr[0]==0: wr_dvsr\naddr[0]==1: wr_i2c"]
        DVSR["dvsr_reg[15:0]"]
        RD["rdata[31:0]\n{21'b0, done, ack, rdy, dout}"]

        subgraph MASTER["i2c_master"]
            FSM["12-State FSM\n+ Quarter-Bit Timer (c_reg)\n+ Bit Counter (bit_reg)"]
            SHFT["tx_reg[8:0]\nrx_reg[8:0]"]
            IOBUF["Registered Open-Drain\nscl_reg, sda_reg, into"]
        end
    end

    BUS --> DEC
    DEC -->|"wr_dvsr"| DVSR
    DEC -->|"wr_i2c"| FSM
    BUS -->|"wdata[10:8] (cmd)\nwdata[7:0] (din)"| MASTER
    DVSR -->|"dvsr[15:0]"| FSM
    FSM <--> SHFT
    FSM --> IOBUF
    SHFT -->|"dout[7:0], ack"| RD
    FSM -->|"rdy, done"| RD
    RD --> BUS
    IOBUF -->|"scl (output tri)\nsda (inout tri)"| EXT["External I2C Bus\n(External Pull-ups)"]
```

---

## 3. Parameters & Port Interfaces

### 3.1 `i2c_core` Parameters & Ports

| Parameter | Default | Description |
| :--- | :---: | :--- |
| `ADDR_WIDTH` | `5` | Slot register address width (32 word-addressed registers per MMIO slot) |
| `DATA_WIDTH` | `32` | MMIO data bus width |
| `I2C_DATA_W` *(localparam)* | `8` | I2C byte width |
| `I2C_DVSR_W` *(localparam)* | `16` | Clock divider register width |
| `I2C_CMD_W` *(localparam)* | `3` | Command encoding width |

| Port | Dir | Width | Description |
| :--- | :---: | :---: | :--- |
| `clk` | In | 1 | System clock (100 MHz in SoC) |
| `arst_n` | In | 1 | Asynchronous active-low reset |
| `cs` | In | 1 | Slot chip select (active-high) |
| `wr_en` | In | 1 | Write strobe (active-high) |
| `rd_en` | In | 1 | Read strobe *(present on port list, unused internally)* |
| `addr` | In | `ADDR_WIDTH` | Word register offset; **only `addr[0]` is decoded** |
| `wdata` | In | `DATA_WIDTH` | Write data bus |
| `rdata` | Out | `DATA_WIDTH` | Read data bus (combinational) |
| `scl` | Out (`tri`) | 1 | Open-drain I2C clock (`0` or `Z`) |
| `sda` | Inout (`tri`) | 1 | Open-drain bidirectional I2C data (`0` or `Z`) |

### 3.2 `i2c_master` Internal Ports

| Port | Dir | Width | Connected in `i2c_core` |
| :--- | :---: | :---: | :--- |
| `din` | In | `8` | `wdata[7:0]` |
| `dvsr` | In | `16` | `dvsr_reg[15:0]` |
| `cmd` | In | `3` | `wdata[10:8]` |
| `wr_i2c` | In | `1` | `cs && wr_en && addr[0]` |
| `dout` | Out | `8` | `rdata[7:0]` (`rx_reg[8:1]`) |
| `rdy` | Out | `1` | `rdata[8]` (`1` in `IDLE` and `HOLD`) |
| `ack` | Out | `1` | `rdata[9]` (`rx_reg[0]`: `0` = ACK, `1` = NACK) |
| `i2c_done_tick` | Out | `1` | `rdata[10]` (1-cycle pulse at end of `DATA4` on bit 8) |

---

## 4. Register Map & Bus Access Rules

### 4.1 Address Decoding (Important Aliasing Behavior)

`i2c_core` decodes writes using **only `addr[0]`** (`addr[4:1]` are don't-cares):

```systemverilog
wr_dvsr = cs && wr_en && ~addr[0]; // Any even offset (0x0, 0x2, ..., 0x1E)
wr_i2c  = cs && wr_en &&  addr[0]; // Any odd  offset (0x1, 0x3, ..., 0x1F)
```

Reads are purely combinational and ignore `cs`, `rd_en`, and `addr` (the parent `mmio_controller` handles slot selection):

```systemverilog
rdata = {21'b0, i2c_master_done, ack, rdy, dout};
```

> Note: The C++ driver (`i2c_core.h`) defines `DVSR_REG = 0`, `WR_REG = 1`, `RD_REG = 2`. Reading offset `0`, `1`, `2`, or any other offset returns the exact same `{21'b0, i2c_master_done, ack, rdy, dout}` word.

### 4.2 Register Summary

| Canonical Offset | Access | Name | Reset Value | Description |
| :---: | :---: | :--- | :---: | :--- |
| `0x0` *(even)* | W | `DVSR_REG` | `0x0000` | 16-bit quarter-period clock divider |
| `0x1` *(odd)* | W | `CMD_DATA_REG` | — *(pulsed)* | Issues an I2C command + data/NACK payload |
| `0x2` *(any)* | R | `STATUS_RX_REG` | `0x0000_0100` | Live `{done, ack, rdy, dout}` status and received byte |

### 4.3 Bitfield Definitions

#### `DVSR_REG` (Write, `addr[0] == 0`)
| Bits | Field | Access | Reset | Description |
| :---: | :--- | :---: | :---: | :--- |
| `[31:16]` | Reserved | W *(ignored)* | `0` | Ignored on write |
| `[15:0]` | `dvsr` | W | `16'h0000` | Quarter-bit period counter terminal value (`qutr = dvsr`, `half = 2 * dvsr`) |

#### `CMD_DATA_REG` (Write, `addr[0] == 1`)
| Bits | Field | Access | Description |
| :---: | :--- | :---: | :--- |
| `[31:11]` | Reserved | W *(ignored)* | Ignored on write |
| `[10:8]` | `cmd` | W | 3-bit I2C command encoding (see Section 5) |
| `[7:0]` | `din` | W | **For `WR_CMD`:** 8-bit byte transmitted MSB-first (`din[7]` first).<br>**For `RD_CMD`:** `din[0]` = `nack` bit sent by master after receiving 8 bits (`0` = send ACK to continue burst, `1` = send NACK on final byte); `din[7:1]` are unused.<br>**For `START`/`RESTART`/`STOP`:** Ignored. |

#### `STATUS_RX_REG` (Read, any `addr`)
| Bits | Field | Access | Reset | Description |
| :---: | :--- | :---: | :---: | :--- |
| `[31:11]` | Reserved | R | `21'b0` | Always reads `0` |
| `[10]` | `done` | R | `1'b0` | 1-clock-cycle `i2c_done_tick` pulse at the end of `DATA4` on bit 8 (`dout` and `ack` are valid). |
| `[9]` | `ack` | R | `1'b0` | Raw 9th bit sampled from `sda` (`rx_reg[0]`). **Active-low I2C convention:** `0` = ACK received, `1` = NACK received. |
| `[8]` | `rdy` | R | `1'b1` | `1` when `i2c_master` is in `IDLE` or `HOLD` and ready to accept a command; `0` while busy. |
| `[7:0]` | `dout` | R | `8'h00` | Last 8-bit byte shifted in from `sda` (`rx_reg[8:1]`). Valid once `rdy` returns to `1` after a `RD_CMD`. |

---

## 5. Command Set & State-Dependent Behavior

| `cmd[2:0]` | Name | Behavior in `IDLE` (`rdy=1`) | Behavior in `HOLD` (`rdy=1`) | Behavior in Busy States (`rdy=0`) |
| :---: | :--- | :--- | :--- | :--- |
| `3'b000` | `START_CMD` | Transitions to `START1 → START2 → HOLD` (issues START). | **Treated identically to `RESTART_CMD`**: transitions `RESTART → START1 → START2 → HOLD`. | Ignored |
| `3'b001` | `WR_CMD` | Ignored (stays in `IDLE`) | Loads `tx_reg = {din, din[0]}`, runs 9 bit-times (`DATA1..4` × 9 → `DATA_END → HOLD`). Drives `sda` on bits `0..7`; releases `sda` (`into=1`) on bit `8` to sample slave ACK/NACK into `rx_reg[0]`. | Ignored |
| `3'b010` | `RD_CMD` | Ignored (stays in `IDLE`) | Loads `tx_reg = {din, din[0]}`, runs 9 bit-times (`DATA1..4` × 9 → `DATA_END → HOLD`). Releases `sda` (`into=1`) on bits `0..7` to sample slave byte into `rx_reg[8:1]`; drives `sda` with `din[0]` (`nack`) on bit `8`. | Ignored |
| `3'b011` | `STOP_CMD` | Ignored (stays in `IDLE`) | Transitions `STOP1 → STOP2 → IDLE` (issues STOP, releases bus). | Ignored |
| `3'b100` | `RESTART_CMD` | Ignored (stays in `IDLE`) | Transitions `RESTART → START1 → START2 → HOLD` (releases SCL/SDA high for `half`, then generates START). | Ignored |
| `3'b101`–`3'b111` | *Reserved / Undefined* | Ignored (stays in `IDLE`) | **Falls into `default:` branch in RTL** — enters `DATA1` and runs a 9-bit transfer with `into = 0` for all 9 bits (master never releases `sda`, even on bit 8). Software must never issue these encodings. | Ignored |

---

## 6. Micro-Architecture (`i2c_master`)

### 6.1 FSM State Diagram

```mermaid
stateDiagram-v2
    [*] --> IDLE : !arst_n
    IDLE --> START1 : wr_i2c && cmd==START_CMD
    START1 --> START2 : c_reg == half
    START2 --> HOLD : c_reg == qutr

    HOLD --> RESTART : wr_i2c && (cmd==RESTART_CMD || cmd==START_CMD)
    HOLD --> STOP1 : wr_i2c && cmd==STOP_CMD
    HOLD --> DATA1 : wr_i2c && (cmd==WR_CMD || cmd==RD_CMD || reserved)

    RESTART --> START1 : c_reg == half

    DATA1 --> DATA2 : c_reg == qutr
    DATA2 --> DATA3 : c_reg == qutr [sample sda into rx_reg]
    DATA3 --> DATA4 : c_reg == qutr
    DATA4 --> DATA1 : c_reg == qutr && bit_reg < 8 [shift tx_reg, bit++]
    DATA4 --> DATA_END : c_reg == qutr && bit_reg == 8 [i2c_done_tick=1]
    DATA_END --> HOLD : c_reg == qutr

    STOP1 --> STOP2 : c_reg == half
    STOP2 --> IDLE : c_reg == half
```

### 6.2 State Outputs & Duration Table

Each state holds `c_reg` from `0` through its terminal count, so a `qutr` phase lasts **`dvsr + 1`** clocks and a `half` phase lasts **`2*dvsr + 1`** clocks.

| State | `rdy` | `scl_out` | `sda_out` | `data_phs` | Duration (clocks) | Key Action |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| `IDLE` | `1` | `1` (Z) | `1` (Z) | `0` | Wait for `START_CMD` | Bus free (`SCL=H`, `SDA=H`) |
| `START1` | `0` | `1` (Z) | `0` | `0` | `half + 1` | Pull `SDA` low while `SCL` is high (**START** condition) |
| `START2` | `0` | `0` | `0` | `0` | `qutr + 1` | Pull `SCL` low after START hold time |
| `HOLD` | `1` | `0` | `0` | `0` | Wait for `wr_i2c` | Holds `SCL=0, SDA=0` between commands |
| `DATA1` | `0` | `0` | `tx_reg[8]` | `1` | `qutr + 1` | Setup `SDA` while `SCL` is low (1st quarter) |
| `DATA2` | `0` | `1` (Z) | `tx_reg[8]` | `1` | `qutr + 1` | Release `SCL` high; **samples `sda` into `rx_reg` on exit** |
| `DATA3` | `0` | `1` (Z) | `tx_reg[8]` | `1` | `qutr + 1` | Keep `SCL` high (2nd half of SCL high pulse) |
| `DATA4` | `0` | `0` | `tx_reg[8]` | `1` | `qutr + 1` | Pull `SCL` low; shift `tx_reg` & `bit_reg++`, or assert `i2c_done_tick` when `bit_reg==8` |
| `DATA_END` | `0` | `0` | `0` | `0` | `qutr + 1` | Extra low-SCL buffer quarter before returning to `HOLD` |
| `RESTART` | `0` | `1` (Z) | `1` (Z) | `0` | `half + 1` | Release `SDA` & `SCL` high before re-entering `START1` |
| `STOP1` | `0` | `1` (Z) | `0` | `0` | `half + 1` | Release `SCL` high while keeping `SDA` low |
| `STOP2` | `0` | `1` (Z) | `1` (Z) | `0` | `half + 1` | Release `SDA` high while `SCL` is high (**STOP** condition) + bus-free time |

### 6.3 Open-Drain Line Control (`scl`, `sda`, `into`)

```systemverilog
// Master-only open-drain SCL
assign scl  = scl_reg ? 1'bz : 1'b0;

// "into" = 1 whenever the slave owns SDA (master must tri-state SDA to listen)
assign into = (data_phs && cmd_reg == RD_CMD && bit_reg < 8) ||   // 8 data bits during READ
              (data_phs && cmd_reg == WR_CMD && bit_reg == 8);    // 9th ACK bit during WRITE

assign sda  = (into || sda_reg) ? 1'bz : 1'b0;
```

### 6.4 Shift Register Mechanics (`tx_reg` and `rx_reg`)

* **Transmit (`tx_reg[8:0]`):** Loaded in `HOLD` as `{din[7:0], din[0]}`.
  * During `WR_CMD`: `tx_reg[8]` shifts out `din[7], din[6], ..., din[0]` across `bit_reg = 0..7`. On `bit_reg = 8`, `into = 1` releases `sda` so the slave drives ACK/NACK.
  * During `RD_CMD`: On `bit_reg = 0..7`, `into = 1` releases `sda` while `tx_reg` still shifts left 8 times. By `bit_reg = 8`, the original LSB `nack = din[0]` has shifted into `tx_reg[8]`, `into` drops to `0`, and the master drives `nack` onto `sda`.
* **Receive (`rx_reg[8:0]`):** Shifts `{rx_reg[7:0], sda}` at the end of `DATA2` on **every** bit (`0..8`) for both `WR_CMD` and `RD_CMD`:
  * After all 9 bits complete: `rx_reg[8:1]` (`dout`) holds the 8 data bits (received slave data on `RD_CMD`, or echoed bus bits on `WR_CMD`), and `rx_reg[0]` (`ack`) holds the 9th bit (slave ACK/NACK on `WR_CMD`, or echoed master `nack` on `RD_CMD`).

---

## 7. Timing & Clock Divider Calculations

### 7.1 Exact Frequency Formula

Because each `DATA1..DATA4` phase runs for `dvsr + 1` system clock cycles:

$$T_{\text{SCL}} = 4 \cdot (\text{dvsr} + 1) \cdot T_{\text{clk}}, \qquad f_{\text{SCL}} = \frac{f_{\text{clk}}}{4 \cdot (\text{dvsr} + 1)}$$

The software driver uses the standard Chu approximation $\text{dvsr} = \lfloor f_{\text{clk}} / (4 \cdot f_{\text{I2C}}) \rfloor$:

| Target I2C Mode | $f_{\text{clk}}$ | Formula `dvsr` (`fsys/(4*f)`) | Exact `dvsr` (`fsys/(4*f)-1`) | Actual $f_{\text{SCL}}$ (using formula `dvsr`) |
| :--- | :---: | :---: | :---: | :---: |
| Standard (100 kHz) | 100 MHz | `250` (`0x00FA`) | `249` (`0x00F9`) | 99.60 kHz |
| Fast (400 kHz) | 100 MHz | `62` (`0x003E`) | `61` (`0x003D`) | 396.83 kHz |
| Fast-Mode Plus (1 MHz) | 100 MHz | `25` (`0x0019`) | `24` (`0x0018`) | 961.54 kHz |

### 7.2 Total Cycles per Command (at divider `d = dvsr`)

* **`START_CMD` (from `IDLE`):** `START1 (2d+1) + START2 (d+1) = 3d + 2` cycles.
* **`RESTART_CMD` (from `HOLD`):** `RESTART (2d+1) + START1 (2d+1) + START2 (d+1) = 5d + 3` cycles.
* **`WR_CMD` / `RD_CMD` (from `HOLD`):** `9 × 4(d+1) + DATA_END (d+1) = 37d + 37` cycles.
  * `i2c_done_tick` pulses 1 cycle early (at end of `DATA4` bit 8, cycle `36d + 36`), and `rdy` asserts after `DATA_END` (cycle `37d + 37`).
* **`STOP_CMD` (from `HOLD`):** `STOP1 (2d+1) + STOP2 (2d+1) = 4d + 2` cycles.

---

## 8. Standard Software Transaction Sequences

Every command write to `CMD_DATA_REG` (`addr[0] == 1`) must wait until `rdata[8] == 1` (`rdy == 1`).

1. **Configure Frequency:** Write `dvsr` to `DVSR_REG` (`addr[0] == 0`) while `CS == IDLE`.
2. **Write Transaction (e.g., AT24C64D EEPROM byte write):**
   1. Poll `rdy == 1` → write `START_CMD` (`0x000`).
   2. Poll `rdy == 1` → write `WR_CMD | {dev_addr[6:0], 1'b0}` (`0x1A0` for `0x50`) → poll `rdy == 1`, check `ack == 0`.
   3. Repeat `WR_CMD` for memory address byte(s) and payload byte(s), checking `ack == 0` after each.
   4. Poll `rdy == 1` → write `STOP_CMD` (`0x300`) (or `RESTART_CMD` `0x400` to chain a read).
3. **Read Transaction (e.g., EEPROM random read):**
   1. Perform steps 1–3 of Write Transaction to set slave register/memory pointer, ending with `RESTART_CMD` (`0x400`).
   2. Poll `rdy == 1` → write `WR_CMD | {dev_addr[6:0], 1'b1}` (`0x1A1`) → poll `rdy == 1`, check `ack == 0`.
   3. For bytes `0 .. N-2`: poll `rdy == 1` → write `RD_CMD | 0x00` (`0x200`, master ACK) → poll `rdy == 1`, read `rdata[7:0]`.
   4. For final byte `N-1`: poll `rdy == 1` → write `RD_CMD | 0x01` (`0x201`, master NACK) → poll `rdy == 1`, read `rdata[7:0]`.
   5. Poll `rdy == 1` → write `STOP_CMD` (`0x300`).

---

## 9. Design Caveats & Verification Corner Cases

These RTL behaviors are directly observed in `i2c_core.sv` and `i2c_master.sv` and must be accounted for in the Verification Plan (`vplan.md`):

1. **Reset `dvsr_reg == 0` Hazard:** After `arst_n`, `dvsr_reg` resets to `16'h0000`. Issuing `START_CMD` before programming `DVSR_REG` runs `i2c_master` at $f_{\text{clk}}/4$ (25 MHz) instead of a valid I2C rate.
2. **15-Bit Effective `dvsr` Range (`half` Overflow):** `half = {qutr[14:0], 1'b0}` shifts out `dvsr[15]`. Any `dvsr >= 16'h8000` silently truncates `half` (for example, `dvsr = 16'h8000` yields `half = 0`!).
3. **Changing `DVSR_REG` Mid-Transaction:** `dvsr_reg` feeds `qutr`/`half` combinationally with no busy-lock. Lowering `dvsr_reg` below the current `c_reg` value causes the equality comparator (`c_reg == qutr` / `c_reg == half`) to miss and wrap around all 65,536 counts before transitioning!
4. **Combinational `into` vs. Registered `sda_reg` (1-Cycle Skew):** `sda_reg` is registered on `posedge clk`, whereas `into` is combinational from `CS`/`cmd_reg`/`bit_reg`. On state boundaries entering/exiting `DATA1` or stepping from `bit_reg == 7` to `8`, `into` switches one clock cycle before `sda_reg` updates (`scl` is low at all of these boundaries, so I2C data-validity during `SCL=1` is preserved, though short 1-cycle bus release/drive transitions can appear while `SCL=0`).
5. **Active-Low `ack` Polarity:** `rdata[9]` is the raw sampled `sda` level on bit 9 (`0` = ACK, `1` = NACK). Software (`i2c_core.cpp`) checks `ack == 0` for ACK; testbench checkers and covergroups must use the same polarity.
6. **Reserved Commands (`3'b101`–`3'b111`) in `HOLD`:** Fall through to the `default:` data-transfer path with `into = 0` for all 9 bits.
7. **`START_CMD` Issued in `HOLD`:** Behaves identically to `RESTART_CMD` (`NS = RESTART`).
8. **Counter `c_reg` Not Cleared on `STOP2 → IDLE`:** `STOP2` transitions to `IDLE` without setting `c_next = 0` (harmless because `IDLE → START1` clears `c_next = 0`, and `c_reg` free-runs while waiting in `IDLE` and `HOLD`).
9. **`i2c_done_tick` Single-Cycle Pulse (`rdata[10]`):** `rdata[10]` pulses high for only **1 system clock cycle** at the end of `DATA4` (bit 8) before `DATA_END`; software polling should continue using `rdy` (`rdata[8]`), which remains asserted throughout `HOLD`/`IDLE`.
10. **Command Writes While Busy (`rdy == 0`):** Silently ignored; `wr_i2c` must only be asserted when `rdy == 1` (and for a single cycle, or held only until `rdy` drops, otherwise a sustained `wr_i2c` would re-trigger the next command immediately upon re-entering `HOLD`/`IDLE`).
