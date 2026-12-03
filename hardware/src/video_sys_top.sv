module video_sys_top 
    import display_pkg::CD;
# (
    parameter VRAM_DW    = 9, // frame buffer data width
    parameter ADDR_WIDTH = 21,
    parameter DATA_WIDTH = 32
) (
    input  logic                   clk_100mhz,
    input  logic                   clk_125mhz,
    input  logic                   clk_25mhz,
    input  logic                   arst_n,
    // fpro bus
    input  logic                   video_cs,
    input  logic                   video_wr,
    input  logic  [ADDR_WIDTH-1:0] video_addr,
    input  logic  [DATA_WIDTH-1:0] video_wr_data,

    output logic                   hdmi_clk_p,   // differential clock 
    output logic                   hdmi_clk_n,
    output logic                   hdmi_data0_p, // Blue  + syncs 
    output logic                   hdmi_data0_n,
    output logic                   hdmi_data1_p, // Green 
    output logic                   hdmi_data1_n,
    output logic                   hdmi_data2_p, // Red 
    output logic                   hdmi_data2_n
);

    // Clock channel: fixed 10-bit pattern for pixel clock recovery
    localparam [9:0] TMDS_CLK_WORD = 10'b0000011111;

    logic          vsync;
    logic          hsync;
    logic [CD-1:0] rgb;

    logic          video_en;
    logic [9:0]    TMDs_blue;
    logic [9:0]    TMDs_green;
    logic [9:0]    TMDs_red;

    logic          rst_oserdes;

    assign rst_oserdes = ~arst_n; // OSERDES reset is active HIGH

    // fpro video subsystem
    video_sys_daisy # (
        .VRAM_DW    ( VRAM_DW    ), // frame buffer data width
        .ADDR_WIDTH ( ADDR_WIDTH ),
        .DATA_WIDTH ( DATA_WIDTH )
    ) u_video_sys_daisy (
        .clk_sys       ( clk_100mhz    ),
        .clk_25m       ( clk_25mhz     ),
        .arst_n        ( arst_n        ),
        // fpro bus
        .video_cs      ( video_cs      ),
        .video_wr      ( video_wr      ),
        .video_addr    ( video_addr    ),
        .video_wr_data ( video_wr_data ),
        // to vga monitor
        .video_is_on   ( video_en      ),
        .vsync         ( vsync         ),
        .hsync         ( hsync         ),
        .rgb           ( rgb           ) 
    );

    ///////////////////////////////////////
    // TMDs
    ///////////////////////////////////////

    tmds_encoder_dvi u_tmds_encoder_dvi_b (
        .clk_pix ( clk_25mhz                        ),
        .rst_pix ( arst_n                           ),
        .data_in ( {rgb[0 +: CD/3], rgb[0 +: CD/3]} ), // Blue
        .ctrl_in ( {vsync, hsync}                   ), // control data: vsync and hsync
        .de      ( video_en                         ), // data enable: always on for demo
        .tmds    ( TMDs_blue                        )  // TMDS data for Blue channel
    );

    tmds_encoder_dvi u_tmds_encoder_dvi_g (
        .clk_pix ( clk_25mhz                              ),
        .rst_pix ( arst_n                                 ),
        .data_in ( {rgb[CD/3 +: CD/3], rgb[CD/3 +: CD/3]} ), // Green
        .ctrl_in ( 2'b00                                  ),
        .de      ( video_en                               ),
        .tmds    ( TMDs_green                             )  // TMDS data for Green channel
    );

    tmds_encoder_dvi u_tmds_encoder_dvi_r (
        .clk_pix ( clk_25mhz                                  ),
        .rst_pix ( arst_n                                     ),
        .data_in ( {rgb[2*CD/3 +: CD/3], rgb[2*CD/3 +: CD/3]} ), // Red
        .ctrl_in ( 2'b00                                      ),
        .de      ( video_en                                   ),
        .tmds    ( TMDs_red                                   )  // TMDS data for Red channel
    );

    ///////////////////////////////////////
    // OSERDES
    ///////////////////////////////////////

    tmds_serializer u_ser_clk (
        .clk_pixel ( clk_25mhz     ),
        .clk_5x    ( clk_125mhz    ),
        .rst       ( rst_oserdes   ),
        .tmds_word ( TMDS_CLK_WORD ),
        .tmds_p    ( hdmi_clk_p    ),
        .tmds_n    ( hdmi_clk_n    )
    );

    tmds_serializer u_ser_blue (
        .clk_pixel ( clk_25mhz   ),
        .clk_5x    ( clk_125mhz  ),
        .rst       ( rst_oserdes ),
        .tmds_word ( TMDs_blue   ),
        .tmds_p    ( hdmi_data0_p),
        .tmds_n    ( hdmi_data0_n)
    );

    tmds_serializer u_ser_green (
        .clk_pixel ( clk_25mhz   ),
        .clk_5x    ( clk_125mhz  ),
        .rst       ( rst_oserdes ),
        .tmds_word ( TMDs_green  ),
        .tmds_p    ( hdmi_data1_p),
        .tmds_n    ( hdmi_data1_n)
    );

    tmds_serializer u_ser_red (
        .clk_pixel ( clk_25mhz   ),
        .clk_5x    ( clk_125mhz  ),
        .rst       ( rst_oserdes ),
        .tmds_word ( TMDs_red    ),
        .tmds_p    ( hdmi_data2_p),
        .tmds_n    ( hdmi_data2_n)
    );

endmodule