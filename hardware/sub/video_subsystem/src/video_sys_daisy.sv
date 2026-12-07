module video_sys_daisy 
    import display_pkg::CD;
    import display_pkg::HD;
    import display_pkg::VD;

    import mcs_io_pkg::NUM_VIDEO_SLOTS;
    import mcs_io_pkg::VIDEO_SLOT_REG;
    import mcs_io_pkg::V0_SYNC;
    import mcs_io_pkg::V1_MOUSE;
    import mcs_io_pkg::V2_OSD;
    import mcs_io_pkg::V3_GHOST;
    import mcs_io_pkg::V4_USER4;
    import mcs_io_pkg::V5_USER5;
    import mcs_io_pkg::V6_GRAY;
    import mcs_io_pkg::V7_BAR;

# (
    parameter VRAM_DW    = 9, // frame buffer data width
    parameter ADDR_WIDTH = 21,
    parameter DATA_WIDTH = 32
) (
    input  logic                   clk_sys,
    input  logic                   clk_25m,
    input  logic                   arst_n,
    // fpro bus
    input  logic                   video_cs,
    input  logic                   video_wr,
    input  logic  [ADDR_WIDTH-1:0] video_addr,
    input  logic  [DATA_WIDTH-1:0] video_wr_data,
    // to vga monitor
    output logic                   video_is_on,
    output logic                   vsync,
    output logic                   hsync,
    output logic  [CD-1:0]         rgb
);

    localparam KEY_COLOR = 0;

    // video data stream
    logic [CD-1:0]              frame_rgb8;
    logic [CD-1:0]              bar_rgb7;
    logic [CD-1:0]              gray_rgb6;
    logic [CD-1:0]              user5_rgb5;
    logic [CD-1:0]              user4_rgb4;
    logic [CD-1:0]              ghost_rgb3;
    logic [CD-1:0]              osd_rgb2;
    logic [CD-1:0]              mouse_rgb1;

    logic [CD  :0]              line_data_in;
    // frame counter
    logic                       inc;
    logic                       frame_start;
    logic [$clog2(HD):0]        x;
    logic [$clog2(VD):0]        y;
    // delay line 
    logic                       frame_start_d1_reg;
    logic                       frame_start_d2_reg;
    logic                       inc_d1_reg;
    logic                       inc_d2_reg;
    // frame interface
    logic                       frame_wr;
    logic                       frame_cs;
    logic [ADDR_WIDTH-2:0]      frame_addr;
    logic [DATA_WIDTH-1:0]      frame_wr_data;
    // video ore slot interface
    logic [NUM_VIDEO_SLOTS-1:0] slot_cs_array;
    logic [NUM_VIDEO_SLOTS-1:0] slot_mem_wr_array;
    logic [VIDEO_SLOT_REG-1 :0] slot_reg_addr_array [NUM_VIDEO_SLOTS-1:0];
    logic [DATA_WIDTH-1     :0] slot_wr_data_array  [NUM_VIDEO_SLOTS-1:0];

    video_controller # (
        .VIDEO_ADDR_WIDTH (ADDR_WIDTH),
        .VIDEO_DATA_WIDTH (DATA_WIDTH)
    ) u_video_controller (
        .video_cs            ( video_cs            ),
        .video_wr            ( video_wr            ),
        .video_addr          ( video_addr          ), // [20]    -> which frame buffer, 
                                                      // [16:14] -> which video core slot, 
                                                      // [13:0]  -> which register in the video core slot
        .video_wr_data       ( video_wr_data       ),
        // Frame buffer interface
        .frame_cs            ( frame_cs            ),
        .frame_wr            ( frame_wr            ),
        .frame_addr          ( frame_addr          ),
        .frame_wr_data       ( frame_wr_data       ),
        // Video Core slot interface
        .slot_cs_array       ( slot_cs_array       ),
        .slot_mem_wr_array   ( slot_mem_wr_array   ),
        .slot_reg_addr_array ( slot_reg_addr_array ),
        .slot_wr_data_array  ( slot_wr_data_array  ) 
    );

    // Global Frame Counter
    frame_counter # (
        .HMAX (HD),
        .VMAX (VD)
    ) u_frame_counter (
        .clk         ( clk_sys     ),
        .arst_n      ( arst_n      ),
        .sync_clr    ( 'd0         ),
        .inc         ( inc         ),
        .hcount      ( x           ),
        .vcount      ( y           ),
        .frame_start ( frame_start ),
        .frame_end   (             ) 
    );

    frame_buffer_core #(
        .VIDEO_DATA_WIDTH ( DATA_WIDTH   ),
        .ADDR_WIDTH       ( ADDR_WIDTH-1 )
    ) u_frame_buffer_unit (
        .clk     ( clk_sys       ),
        .arst_n  ( arst_n        ),
        .x       ( x             ),
        .y       ( y             ),
        .cs      ( frame_cs      ),
        .write   ( frame_wr      ),
        .addr    ( frame_addr    ),
        .wr_data ( video_wr_data ),
        .si_rgb  ( 12'h008       ), // BLUE screen
        .so_rgb  ( frame_rgb8    ) 
    );

    vga_bar_core # (
        .VIDEO_DATA_WIDTH (DATA_WIDTH)
    ) v7_vga_bar_core (
        .clk     ( clk_sys                      ),
        .arst_n  ( arst_n                       ),
        .x       ( x                            ),
        .y       ( y                            ),
        .cs      ( slot_cs_array       [V7_BAR] ),
        .write   ( slot_mem_wr_array   [V7_BAR] ),
        .addr    ( slot_reg_addr_array [V7_BAR] ),
        .wr_data ( slot_wr_data_array  [V7_BAR] ),
        .si_rgb  ( frame_rgb8                   ),
        .so_rgb  ( bar_rgb7                     ) 
    );

    rgb2gray_core # (
        .VIDEO_DATA_WIDTH (DATA_WIDTH)
    ) v6_rgb2gray_core (
        .clk     ( clk_sys                       ),
        .arst_n  ( arst_n                        ),
        .cs      ( slot_cs_array       [V6_GRAY] ),
        .write   ( slot_mem_wr_array   [V6_GRAY] ),
        .addr    ( slot_reg_addr_array [V6_GRAY] ),
        .wr_data ( slot_wr_data_array  [V6_GRAY] ),
        .si_rgb  ( bar_rgb7                      ),
        .so_rgb  ( gray_rgb6                     ) 
    );

    vga_dummy_core # (
        .VIDEO_DATA_WIDTH (DATA_WIDTH)
    ) v5_vga_dummy_core (
        .clk     ( clk_sys                        ),
        .arst_n  ( arst_n                         ),
        .cs      ( slot_cs_array       [V5_USER5] ),
        .write   ( slot_mem_wr_array   [V5_USER5] ),
        .addr    ( slot_reg_addr_array [V5_USER5] ),
        .wr_data ( slot_wr_data_array  [V5_USER5] ),
        .si_rgb  ( gray_rgb6                      ),
        .so_rgb  ( user5_rgb5                     ) 
    );

    vga_dummy_core # (
        .VIDEO_DATA_WIDTH (DATA_WIDTH)
    ) v4_vga_dummy_core (
        .clk     ( clk_sys                        ),
        .arst_n  ( arst_n                         ),
        .cs      ( slot_cs_array       [V4_USER4] ),
        .write   ( slot_mem_wr_array   [V4_USER4] ),
        .addr    ( slot_reg_addr_array [V4_USER4] ),
        .wr_data ( slot_wr_data_array  [V4_USER4] ),
        .si_rgb  ( user5_rgb5                     ),
        .so_rgb  ( user4_rgb4                     ) 
    );

    vga_sprite_ghost_core # (
        .ADDR_WIDTH       ( 10         ),
        .VIDEO_REG_DWIDTH ( DATA_WIDTH ),
        .KEY_COLOR        ( KEY_COLOR  )
    ) v3_vga_sprite_ghost_core (
        .clk     ( clk_sys                        ),
        .arst_n  ( arst_n                         ),
        .x       ( x                              ),
        .y       ( y                              ),
        .cs      ( slot_cs_array       [V3_GHOST] ),
        .write   ( slot_mem_wr_array   [V3_GHOST] ),
        .addr    ( slot_reg_addr_array [V3_GHOST] ),
        .wr_data ( slot_wr_data_array  [V3_GHOST] ),
        .si_rgb  ( user4_rgb4                     ),
        .so_rgb  ( ghost_rgb3                     ) 
    );

    vga_osd_core # (
        .VIDEO_REG_DWIDTH ( DATA_WIDTH ),
        .KEY_COLOR        ( KEY_COLOR  )
    ) v2_vga_osd_core (
        .clk     ( clk_sys                      ),
        .arst_n  ( arst_n                       ),
        .x       ( x                            ),
        .y       ( y                            ),
        .cs      ( slot_cs_array       [V2_OSD] ),
        .write   ( slot_mem_wr_array   [V2_OSD] ),
        .addr    ( slot_reg_addr_array [V2_OSD] ),
        .wr_data ( slot_wr_data_array  [V2_OSD] ),
        .si_rgb  ( ghost_rgb3                   ),
        .so_rgb  ( osd_rgb2                     ) 
    );

    vga_sprite_mouse_core # (
        .ADDR_WIDTH       ( 10         ), // mouse sprite is of size 32x32 -> 2^5 x 2^5
        .VIDEO_REG_DWIDTH ( DATA_WIDTH ),
        .KEY_COLOR        ( KEY_COLOR  )
    ) v1_vga_mouse_sprite_core (
        .clk     ( clk_sys                        ),
        .arst_n  ( arst_n                         ),
        .x       ( x                              ),
        .y       ( y                              ),
        .cs      ( slot_cs_array       [V1_MOUSE] ),
        .write   ( slot_mem_wr_array   [V1_MOUSE] ),
        .addr    ( slot_reg_addr_array [V1_MOUSE] ),
        .wr_data ( slot_wr_data_array  [V1_MOUSE] ),
        .si_rgb  ( osd_rgb2                       ),
        .so_rgb  ( mouse_rgb1                     ) 
    );

    assign line_data_in = {mouse_rgb1, frame_start_d2_reg};

    vga_sync_core # (
        .VIDEO_DATA_WIDTH (DATA_WIDTH)
    ) v0_vga_sync_core (
        .clk_sys     ( clk_sys                       ),
        .clk_25m     ( clk_25m                       ),
        .arst_n      ( arst_n                        ),
        .cs          ( slot_cs_array       [V0_SYNC] ),
        .write       ( slot_mem_wr_array   [V0_SYNC] ), 
        .addr        ( slot_reg_addr_array [V0_SYNC] ),
        .wr_data     ( slot_wr_data_array  [V0_SYNC] ),
        .si_data     ( line_data_in                  ),
        .si_valid    ( inc_d2_reg                    ),
        .si_ready    ( inc                           ),
        .video_is_on ( video_is_on                   ),
        .hsync       ( hsync                         ),
        .vsync       ( vsync                         ),
        .rgb         ( rgb                           ) 
    );

    // 2 stage delay line for start signal
    always_ff @( posedge clk_sys or negedge arst_n ) 
    begin
        if (~arst_n)
        begin
            frame_start_d1_reg <= 'd0;
            frame_start_d2_reg <= 'd0;
            inc_d1_reg         <= 'd0;
            inc_d2_reg         <= 'd0;
        end
        else
        begin
            frame_start_d1_reg <= frame_start;
            frame_start_d2_reg <= frame_start_d1_reg;
            inc_d1_reg         <= inc;
            inc_d2_reg         <= inc_d1_reg;
        end
    end

endmodule