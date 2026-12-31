module i2c_coverage 
    import i2c_pkg::ADDR_WIDTH;
    import i2c_pkg::DATA_WIDTH;
    import i2c_pkg::I2C_DATA_W;
    import i2c_pkg::I2C_DVSR_W;
    import i2c_pkg::I2C_CMD_W;
    
    import i2c_pkg::START_CMD;
    import i2c_pkg::WR_CMD;
    import i2c_pkg::RD_CMD;
    import i2c_pkg::STOP_CMD;
    import i2c_pkg::RESTART_CMD;

    import i2c_pkg::IDLE;
    import i2c_pkg::HOLD;
    import i2c_pkg::START1;
    import i2c_pkg::START2;
    import i2c_pkg::DATA1;
    import i2c_pkg::DATA2;
    import i2c_pkg::DATA3;
    import i2c_pkg::DATA4;
    import i2c_pkg::DATA_END;
    import i2c_pkg::RESTART;
    import i2c_pkg::STOP1;
    import i2c_pkg::STOP2;

(
    input  logic                  clk,
    input  logic                  arst_n,
    // ctrl
    input  logic                  cs,
    input  logic                  wr_en,
    input  logic                  rd_en,
    // data
    input  logic [ADDR_WIDTH-1:0] addr,
    input  logic [DATA_WIDTH-1:0] wdata,
    input  logic [DATA_WIDTH-1:0] rdata,
    // external signals
    inout  tri                    scl,
    inout  tri                    sda
);
    
    logic [I2C_DVSR_W-1:0] dvsr_val;
    logic [I2C_CMD_W-1:0]  cmd_val;
    logic                  rd_nack_val;
    logic                  rdy_val;
    logic                  ack_val;

    assign dvsr_val    = wdata[I2C_DVSR_W-1:0];
    assign cmd_val     = wdata[I2C_DATA_W +: I2C_CMD_W];
    assign rd_nack_val = wdata[0];
    assign rdy_val     = rdata[I2C_DATA_W];
    assign ack_val     = rdata[I2C_DATA_W + 1];

    covergroup i2c_cg @(posedge clk);
        
        // only cover the freq when the master is writing to the status register at val/rdy handshake
        cp_freq: coverpoint dvsr_val iff (cs && wr_en && (addr[0] == 0)) {
            // fsys = 100MHz, dvsr = fsys / (4 * fi2c) => dvsr = 250 for 100kHz
            bins freq_100kHz = {      'hFA};
            bins freq_400kHz = {'h3E, 'h3F}; // dvsr = 62.5 for 400kHz
            bins freq_1MHz   = {      'h19}; // dvsr = 25 for 1MHz
        }

        // only cover the command when the master is writing to the command register at val/rdy handshake
        cp_cmd: coverpoint cmd_val iff (cs && wr_en && (addr[0] == 1) && rdy_val) {
            bins cmd_start   = {START_CMD  }; 
            bins cmd_wr      = {WR_CMD     };
            bins cmd_rd      = {RD_CMD     };
            bins cmd_stop    = {STOP_CMD   };
            bins cmd_restart = {RESTART_CMD};
        }

        // Was NACK requested on read? (last byte of read)
        cp_read_nack: coverpoint rd_nack_val iff (cs && wr_en && (addr[0] == 1) && (cmd_val == RD_CMD) && rdy_val) {
            bins read_with_ack  = {1'b0};  // mid-burst read
            bins read_with_nack = {1'b1};  // last byte read
        }

        // ACK/NACK received from slave (active-low I2C: 0 = ACK, 1 = NACK), sampled when rdy is high
        cp_ack: coverpoint ack_val iff (rdy_val) {
            bins got_ack  = {1'b0};
            bins got_nack = {1'b1};
        }

        // All FSM states visited
        cp_state: coverpoint u_i2c_master.CS {
            bins st_idle     = {    IDLE};
            bins st_hold     = {    HOLD};
            bins st_start1   = {  START1};
            bins st_start2   = {  START2};
            bins st_data1    = {   DATA1};
            bins st_data2    = {   DATA2};
            bins st_data3    = {   DATA3};
            bins st_data4    = {   DATA4};
            bins st_data_end = {DATA_END};
            bins st_restart  = { RESTART};
            bins st_stop1    = {   STOP1};
            bins st_stop2    = {   STOP2};
        }

        // Key state transitions
        cp_trans: coverpoint u_i2c_master.CS {
            bins idle_to_start    = (IDLE     => START1  );
            bins start1_to_start2 = (START1   => START2  );
            bins start2_to_hold   = (START2   => HOLD    );
            bins hold_to_data     = (HOLD     => DATA1   );
            bins data1_to_data2   = (DATA1    => DATA2   );
            bins data2_to_data3   = (DATA2    => DATA3   );
            bins data3_to_data4   = (DATA3    => DATA4   );
            bins data4_to_end     = (DATA4    => DATA_END);
            bins end_to_hold      = (DATA_END => HOLD    );
            bins hold_to_stop     = (HOLD     => STOP1   );
            bins stop1_to_stop2   = (STOP1    => STOP2   );
            bins stop2_to_idle    = (STOP2    => IDLE    );
            bins hold_to_restart  = (HOLD     => RESTART );
            bins restart_to_start = (RESTART  => START1  );
        }

        // cover the combinations of command and frequency
        // cx_cmd_freq: cross cp_cmd, cp_freq;
        // cx_cmd_freq: cross cp_cmd, cp_freq {
        //     ignore_bins unused_400k = binsof(cp_freq.freq_400kHz);
        //     ignore_bins unused_1M   = binsof(cp_freq.freq_1MHz);
        // } --> As setting freq and setting commands are mutually exclusive, this cross will never hit.

        // cover the combinations of command and ACK/NACK
        cx_cmd_ack: cross cp_cmd, cp_ack {
            // START, STOP, and RESTART are bus conditions — slave never ACKs/NACKs them.
            // Use 'intersect' (rather than binsof(cp.bin_name)) for Vivado XSIM portability.
            ignore_bins non_data_cmds = binsof(cp_cmd) intersect {START_CMD, STOP_CMD, RESTART_CMD};
        }
    
    endgroup

    i2c_cg i2c_cov = new();


    ///////////////////////////////////////////////
    // COVERAGE REPORT
    ///////////////////////////////////////////////

    final 
    begin
        $display("\n=======================");
        $display("=== COVERAGE REPORT ===");
        $display("=======================\n");
        $display("Overall______: %0.2f%%", i2c_cov.get_coverage()             );
        $display("freq_________: %0.2f%%", i2c_cov.cp_freq.get_coverage()     );
        $display("cp_cmd_______: %0.2f%%", i2c_cov.cp_cmd.get_coverage()      );
        $display("cp_read_nack_: %0.2f%%", i2c_cov.cp_read_nack.get_coverage());
        $display("cp_ack_______: %0.2f%%", i2c_cov.cp_ack.get_coverage()      );
        $display("cp_state_____: %0.2f%%", i2c_cov.cp_state.get_coverage()    );
        $display("cp_trans_____: %0.2f%%", i2c_cov.cp_trans.get_coverage()    );
        // $display("cx_cmd_freq__: %0.2f%%", i2c_cov.cx_cmd_freq.get_coverage() );
        $display("cx_cmd_ack___: %0.2f%%", i2c_cov.cx_cmd_ack.get_coverage()  );
        $display("\n=======================\n");
    end

endmodule