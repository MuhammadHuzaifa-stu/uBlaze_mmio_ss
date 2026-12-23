// Block verification file list for i2c_core (sv_legacy)
// Paths are relative to this file's directory (verif/sv_legacy/).

// Shared verification package
../common/i2c_pkg.sv

// RTL sources (DUT)
../../src/i2c_master.sv
../../src/i2c_core.sv

// Shared verification collateral
../common/i2c_slave_bfm.sv
../common/i2c_coverage.sv
../common/i2c_assertions.sv

// Testbench top
./tb_i2c_core.sv
