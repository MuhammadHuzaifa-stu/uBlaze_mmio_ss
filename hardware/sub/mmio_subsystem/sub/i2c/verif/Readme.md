# I2C Master Controller — Functional Verification

Functional verification workspace for the `i2c_core` / `i2c_master` IP using **Vivado XSIM (2019.2)** with SystemVerilog and **UVM 1.2**.

This workspace is structured to evolve cleanly across three verification stages while sharing common BFM, package, interface, and checker collateral:

1. **`sv_legacy/`** *(Active baseline)* — Procedural/task-based SystemVerilog testbench.
2. **`sv_layered/`** *(Planned)* — Class-based layered SystemVerilog testbench (OOP transactions, generator, driver, monitor, scoreboard, mailboxes/semaphores, covergroups).
3. **`uvm/`** *(Planned)* — Full UVM 1.2 verification environment (MMIO + I2C agents, virtual sequences, TLM scoreboard, functional coverage, factory overrides).

---

## Directory Structure

```text
i2c/
├── flist_i2c.f                  # Synthesis RTL file list (independent of verif/)
├── src/
│   ├── i2c_master.sv            # I2C master bit-level FSM
│   └── i2c_core.sv              # Top-level DUT (MMIO register wrapper + i2c_master)
└── verif/
    ├── Makefile                 # Vivado XSIM / UVM 1.2 / XCRG build & run flow
    ├── Readme.md                # This file
    ├── docs/                    # Design spec (i2c_design_spec.md) and verification plan (vplan.md)
    ├── common/                  # Shared across sv_legacy, sv_layered, and uvm
    │   ├── i2c_pkg.sv           # TB parameters, command encodings, FSM state enum
    │   ├── i2c_slave_bfm.sv     # OpenCores I2C slave Bus Functional Model (16B mem)
    │   ├── i2c_assertions.sv    # Concurrent SVA protocol assertions (bound via bind)
    │   ├── i2c_coverage.sv      # Functional covergroups (bound via bind, xcrg-ready)
    │   └── if/                  # Shared SystemVerilog interfaces (mmio_if, i2c_if)
    ├── sv_legacy/               # Stage 0: Procedural/task-based TB
    │   ├── flist_tb.f           # Block verification file list
    │   └── tb_i2c_core.sv
    ├── sv_layered/              # Stage 1: Class-based layered SV TB
    │   ├── env/                 # Package, transaction, gen, drv, mon, scb, env
    │   └── tests/               # Directed & randomized tests
    ├── uvm/                     # Stage 2: UVM 1.2 environment
    │   ├── agents/              # MMIO agent & I2C agent
    │   ├── env/                 # Env, scoreboard, coverage subscriber, virtual sequencer
    │   ├── seq/                 # Sequences & virtual sequences
    │   └── tests/               # UVM test classes
    └── build/                   # Generated simulation outputs (gitignored)
```

---

## Design Under Test (`i2c_core`)

**Source:** *FPGA Prototyping by SystemVerilog Examples* (Pong P. Chu), Chapter 17.

### Register Map

| Offset (`addr[0]`) | Access | Register | Description |
| :--- | :--- | :--- | :--- |
| `0` | Write | `DVSR` | Clock divider: `dvsr = f_sys / (4 * f_i2c)` (16-bit) |
| `1` | Write | `CMD / DATA` | `[7:0]` write data (or `[0]` master NACK on read), `[10:8]` command |
| Any | Read | `STATUS / RX` | `[7:0]` `dout`, `[8]` `rdy`, `[9]` `ack` (`0`=ACK, `1`=NACK), `[10]` `i2c_done_tick` |

### Supported Commands (`cmd[2:0]`)

| Command | Encoding | Description |
| :--- | :--- | :--- |
| `START_CMD` | `3'b000` | Generate I2C START condition |
| `WR_CMD` | `3'b001` | Write one byte and sample slave ACK/NACK |
| `RD_CMD` | `3'b010` | Read one byte and drive master ACK (`din[0]=0`) / NACK (`din[0]=1`) |
| `STOP_CMD` | `3'b011` | Generate I2C STOP condition |
| `RESTART_CMD` | `3'b100` | Generate repeated START condition |

---

## Baseline Testbench (`sv_legacy`)

The baseline testbench (`sv_legacy/tb_i2c_core.sv`) drives `i2c_core` against the OpenCores I2C slave BFM (`common/i2c_slave_bfm.sv`, 16-byte addressable memory `0x00`–`0x0F`) at 100 kHz I2C clock (`100 MHz` system clock):

| Test | Transaction Type | Address | Description |
| :--- | :--- | :--- | :--- |
| 1 | Single Byte Write | Random (`0x00`–`0x0F`) | Writes a random byte and checks BFM memory |
| 2 | Single Byte Read | Random (`0x00`–`0x0F`) | Writes address + repeated START + reads 1 byte and compares against BFM |
| 3 | Burst Write (16B) | `0x00`–`0x0F` | Sequential 16-byte page write and BFM memory check |
| 4 | Burst Read (16B) | `0x00`–`0x0F` | Sequential 16-byte read with ACK on bytes `0..14` and NACK on last byte |

**Transaction flows:**
* **Write:** `START → [SLAVE_ADDR+W] → ACK → [MEM_ADDR] → ACK → [DATA × N] → ACK → STOP`
* **Read:** `START → [SLAVE_ADDR+W] → ACK → [MEM_ADDR] → ACK → RESTART → [SLAVE_ADDR+R] → ACK → [DATA × N] → NACK → STOP`

---

## Running Simulations (Vivado XSIM)

### Prerequisites

* Xilinx Vivado 2019.2 (`xvlog`, `xelab`, `xsim`, `xcrg`)
* Environment script configured (defaults to `source ~/.xilinx_env`; override with `VIVADO_ENV=...`)

### Quick Start

Run commands from inside `verif/`:

```bash
cd hardware/sub/mmio_subsystem/sub/i2c/verif

# Default: compile -> elaborate -> simulate sv_legacy (with waveform dump)
make

# Run individual stages
make compile
make elab
make sim

# Fast batch run without waveform dumping
make sim WAVES=0 SEED=42

# Open saved waveforms in Vivado GUI
make wave

# Launch interactive XSIM GUI
make gui

# Generate functional coverage report (HTML + text via xcrg)
make report
```

### Selecting Testbench Stage (`TB=...`)

Each stage keeps its own block file list at `<TB>/flist_tb.f` with paths relative to `<TB>/`. The Makefile resolves paths and places all Vivado build artifacts inside `verif/build/<TB>/`.

```bash
# Stage 0: Legacy task-based TB (default)
make TB=sv_legacy TOP_MODULE=tb_i2c_core

# Stage 1: Layered class-based SV TB
make TB=sv_layered TOP_MODULE=tb_top

# Stage 2: UVM 1.2 TB (automatically enables -L uvm --uvm_version 1.2)
make TB=uvm TOP_MODULE=tb_top UVM_TESTNAME=i2c_smoke_test UVM_VERBOSITY=UVM_MEDIUM
```

### Cleanup

```bash
make clean       # Remove build/<TB> for the selected TB
make cleanall    # Remove all build/ outputs across all TBs
```

---

## Vivado 2019.2 XSIM Notes & Limitations

* **UVM 1.2 Support**: Enabled automatically when `TB=uvm` (or manually via `USE_UVM=1`), passing `-L uvm --uvm_version 1.2` to `xvlog` and `xelab`.
* **SVA & `bind` Support**: Basic concurrent SVA (`assert property`, `|->`, `|=>`, `##N`, `disable iff`, `$rose`/`$fell`/`$stable`/`$past`) and `bind` work natively in Vivado 2019.2 XSIM. Both `common/i2c_assertions.sv` and `common/i2c_coverage.sv` are bound directly to `u_dut` in `sv_legacy/tb_i2c_core.sv`. Unsupported XSIM SVA features (across Vivado releases) include deferred assertions (`assert #0`/`final`), `expect`, procedural concurrent assertions, SVA `cover property` reporting, and advanced LTL operators.
* **Functional Coverage (`xcrg`)**: XSIM collects SystemVerilog `covergroup` data into `build/<TB>/cov_db/xsim.covdb`. Run `make report` to generate HTML (`build/<TB>/coverage_report/dashboard.html`) and text reports. For cross `ignore_bins` portability in XSIM, use `binsof(cp) intersect {vals}` rather than `binsof(cp.bin_name)`.
* **Code Coverage**: XSIM code coverage (`xelab -cc_type sbct`) was introduced in Vivado 2021.1 and is not available in Vivado 2019.2; `make report` covers functional (`covergroup`) coverage only.
* **File List Convention (`flist_tb.f`)**: Write paths relative to the `<TB>/` directory (one per line; `//` or `#` comments and `-i <dir>` include flags are supported).

---

## References

* Pong P. Chu — *FPGA Prototyping by SystemVerilog Examples* (DUT source)
* OpenCores I2C Master/Slave — Richard Herveille (slave BFM source)
* NXP Semiconductors — *I2C-bus specification and user manual* (UM10204)
* IEEE Std 1800-2017 — SystemVerilog Language Reference Manual
* Xilinx UG900 — *Vivado Design Suite User Guide: Logic Simulation*
