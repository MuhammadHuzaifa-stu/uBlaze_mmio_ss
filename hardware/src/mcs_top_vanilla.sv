module mcs_top_vanilla 
    import mcs_io_pkg::BRIDGE_BASE;
    import mcs_io_pkg::SPI_SLAVES;

    import display_pkg::VRAM_DW;
# (
    localparam NUM_SW     = 16,
    localparam NUM_LED    = 6
) (
    input  logic                  sys_clk_p,
    input  logic                  sys_clk_n,
    input  logic                  sys_rstn,

    // switches & LEDs
    input  logic [NUM_SW -1:0]    sw,
    output logic [NUM_LED-1:0]    led,

    // uart
    input  logic                  uart_rx,
    output logic                  uart_tx,
    // SPI
    output logic                  spi_clk,
    output logic                  mosi,
    input  logic                  miso,
    output logic [SPI_SLAVES-1:0] ss_n,
    // I2C
    output tri                    scl,
    inout  tri                    sda,
    // HDMI
    output logic                  hdmi_clk_p, 
    output logic                  hdmi_clk_n,
    output logic                  hdmi_data0_p, 
    output logic                  hdmi_data0_n,
    output logic                  hdmi_data1_p, 
    output logic                  hdmi_data1_n,
    output logic                  hdmi_data2_p, 
    output logic                  hdmi_data2_n
);

    localparam ADDR_WIDTH  = 32;
    localparam DATA_WIDTH  = 32;
    localparam BYTE_EN     = DATA_WIDTH / 8;
    localparam MMIO_ADDR_W = 21;

    logic                   clk;     // 100MHz -> system clock
    logic                   clk_125; // 125MHz -> for OSERDES - DDR
    logic                   clk_25;  //  25MHz -> for TMDs + line_buffer and vga_controller -> pixel rate
    logic                   arst_n_in;
    logic                   arst_n;
    logic                   locked;

    // MCS IO bus
    logic                   IO_0_addr_strobe;
    logic                   IO_0_read_strobe;
    logic                   IO_0_write_strobe;
    logic [BYTE_EN   -1:0]  IO_0_byte_enable;
    logic [ADDR_WIDTH-1:0]  IO_0_address;

    logic [DATA_WIDTH-1:0]  IO_0_write_data;
    logic [DATA_WIDTH-1:0]  IO_0_read_data;
    logic                   IO_0_ready;

    // Fpro bus
    logic                   fp_video_cs;
    logic                   fp_mmio_cs;
    logic                   fp_wr;
    logic                   fp_rd;
    logic [MMIO_ADDR_W-1:0] fp_addr;
    logic [DATA_WIDTH -1:0] fp_wr_data;
    logic [DATA_WIDTH -1:0] fp_rd_data;

    logic [NUM_SW -1:0]     sw_s;
    logic                   uart_rx_s;

    assign arst_n_in = locked & sys_rstn;

    //-------------------
    // miso and sda are intentionally unsynchronized for now
    //-------------------

    // reset: async assert, sync release
    (* ASYNC_REG = "TRUE" *) logic [1:0] rst_sync;
    always_ff @(posedge clk or negedge arst_n_in)
        if (!arst_n_in) rst_sync <= 2'b00;
        else            rst_sync <= {rst_sync[0], 1'b1};
    assign arst_n = rst_sync[1];

    // input synchronizers (reset by the synchronized reset)
    sync_2ff #(
        .WIDTH(NUM_SW)
    ) u_sw_sync (
        .clk   (clk   ), 
        .arst_n(arst_n), 
        .d     (sw    ), 
        .q     (sw_s  )
    );
    sync_2ff #(
        .RESET_VAL(1'b1)
    ) u_rx_sync (
        .clk   (clk      ), 
        .arst_n(arst_n   ), 
        .d     (uart_rx  ), 
        .q     (uart_rx_s)
    );

    // clocking wizard
    clock_wrapper u_clock_gen (
        .CLK_IN1_D_0_clk_n ( sys_clk_n ),
        .CLK_IN1_D_0_clk_p ( sys_clk_p ),
        .clk_100mhz        ( clk       ),
        .clk_125mhz        ( clk_125   ),
        .clk_25mhz         ( clk_25    ),
        .locked_0          ( locked    ),
        .resetn_0          ( sys_rstn  ) 
    );

    // uBlaze_MCS
    cpu_wrapper u_cpu_unit (
        .Clk_0             ( clk               ),
        .Reset_0           ( arst_n            ),
        .IO_0_addr_strobe  ( IO_0_addr_strobe  ),
        .IO_0_address      ( IO_0_address      ),
        .IO_0_byte_enable  ( IO_0_byte_enable  ),
        .IO_0_read_data    ( IO_0_read_data    ),
        .IO_0_read_strobe  ( IO_0_read_strobe  ),
        .IO_0_ready        ( IO_0_ready        ),
        .IO_0_write_data   ( IO_0_write_data   ),
        .IO_0_write_strobe ( IO_0_write_strobe )
    );

    // Bridge
    mcs_bridge #(
        .BRG_BASE    ( BRIDGE_BASE  ),
        .DATA_WIDTH  ( DATA_WIDTH   ),
        .BYTE_EN     ( BYTE_EN      ),
        .MMIO_ADDR_W ( MMIO_ADDR_W  )
    ) u_bridge_unit (
        // ublaze MCS IO bus
        .IO_0_addr_strobe  ( IO_0_addr_strobe  ),
        .IO_0_read_strobe  ( IO_0_read_strobe  ),
        .IO_0_write_strobe ( IO_0_write_strobe ),
        .IO_0_byte_enable  ( IO_0_byte_enable  ),
        .IO_0_address      ( IO_0_address      ),
        .IO_0_write_data   ( IO_0_write_data   ),
        .IO_0_read_data    ( IO_0_read_data    ),
        .IO_0_ready        ( IO_0_ready        ),
        // Fpro bus
        .fp_video_cs       ( fp_video_cs       ),
        .fp_mmio_cs        ( fp_mmio_cs        ),
        .fp_wr             ( fp_wr             ),
        .fp_rd             ( fp_rd             ),
        .fp_addr           ( fp_addr           ),
        .fp_wr_data        ( fp_wr_data        ),
        .fp_rd_data        ( fp_rd_data        )
    );

    // MMIO peripheral
    mmio_sys_vanilla # (
        .N_SW          ( NUM_SW         ),
        .N_LED         ( NUM_LED        ),
        .ADDR_WIDTH    ( MMIO_ADDR_W    ), // [10:5] -> which slot, [4:0] -> which register
        .DATA_WIDTH    ( DATA_WIDTH     ), // since microblaze supports 32-bit data width
        .NUM_SLOT_REGS ( 32             ), // per slot we have 32 registers, each register is of 32-bits wide. 
        .COUNTER_WIDTH ( 48             )
    ) u_mmio_unit (
        .clk        ( clk         ),
        .arst_n     ( arst_n      ),
        // Fpro Bus
        .mmio_cs    ( fp_mmio_cs  ),
        .mmio_wr    ( fp_wr       ),
        .mmio_rd    ( fp_rd       ),

        .mmio_addr  ( fp_addr     ),
        .mmio_wdata ( fp_wr_data  ),
        .mmio_rdata ( fp_rd_data  ),
        // Switches and LEDs
        .sw         ( sw_s        ),
        .led        ( led         ),
        // UART
        .uart_tx    ( uart_tx     ),
        .uart_rx    ( uart_rx_s   ),
        .spi_clk    ( spi_clk     ),
        .mosi       ( mosi        ),
        .miso       ( miso        ),
        .ss_n       ( ss_n        ),
        // I2C
        .scl        ( scl         ),
        .sda        ( sda         )
    );

    // fpro video subsystem
    video_sys_top # (
        .VRAM_DW    ( VRAM_DW     ), // frame buffer data width
        .ADDR_WIDTH ( MMIO_ADDR_W ),
        .DATA_WIDTH ( DATA_WIDTH  )
    ) u_video_unit (
        .clk_100mhz    ( clk          ),
        .clk_125mhz    ( clk_125      ),
        .clk_25mhz     ( clk_25       ),
        .arst_n        ( arst_n       ),
        // fpro bus
        .video_cs      ( fp_video_cs  ),
        .video_wr      ( fp_wr        ),
        .video_addr    ( fp_addr      ),
        .video_wr_data ( fp_wr_data   ),
        // output hdmi
        .hdmi_clk_p    ( hdmi_clk_p   ), // differential clock 
        .hdmi_clk_n    ( hdmi_clk_n   ),
        .hdmi_data0_p  ( hdmi_data0_p ), // Blue  + syncs 
        .hdmi_data0_n  ( hdmi_data0_n ),
        .hdmi_data1_p  ( hdmi_data1_p ), // Green 
        .hdmi_data1_n  ( hdmi_data1_n ),
        .hdmi_data2_p  ( hdmi_data2_p ), // Red 
        .hdmi_data2_n  ( hdmi_data2_n ) 
    );

endmodule