module vga_osd_core 
    import display_pkg::CD; 
    import display_pkg::HT; 
    import display_pkg::VT;

    import mcs_io_pkg::VIDEO_SLOT_REG;
#(
    parameter VIDEO_REG_DWIDTH = 32,
    parameter KEY_COLOR        = 0
) (
    input  logic                        clk,
    input  logic                        arst_n,
    // frame counter
    input  logic [$clog2(HT):0]         x,
    input  logic [$clog2(VT):0]         y,
    // video slot interface
    input  logic                        cs,
    input  logic                        write,
    input  logic [VIDEO_SLOT_REG-1:0]   addr,
    input  logic [VIDEO_REG_DWIDTH-1:0] wr_data,
    // stream interface
    input  logic [CD-1:0]               si_rgb,
    output logic [CD-1:0]               so_rgb
);
    
    logic                wr_en;
    logic                wr_reg;
    logic                wr_bypass;
    logic                wr_fg_color;
    logic                wr_bg_color;
    logic                wr_char_ram;

    logic [CD-1:0]       osd_rgb;
    logic [CD-1:0]       fg_color_reg;
    logic [CD-1:0]       bg_color_reg;

    logic                bypass_reg;

    assign wr_en        = cs & write;
    assign wr_char_ram  = ~addr[13] & wr_en;
    assign wr_reg       =  addr[13] & wr_en;

    assign wr_bypass    = wr_reg & (addr[1:0] == 2'b00);
    assign wr_fg_color  = wr_reg & (addr[1:0] == 2'b01);
    assign wr_bg_color  = wr_reg & (addr[1:0] == 2'b10);

    osd_src # (
        .KEY_COLOR (KEY_COLOR)
    ) u_osd_src (
        .clk       ( clk          ),
        .x         ( x            ),
        .y         ( y            ),
        .xt        ( addr[6 :0]   ), // as in tile format the size is 80x30
        .yt        ( addr[11:7]   ), // as in tile format the size is 80x30
        .char_in   ( wr_data[7:0] ), // character in
        .w_en_ch   ( wr_char_ram  ), // character write enable
        .front_rgb ( fg_color_reg ),
        .back_rgb  ( bg_color_reg ),
        .osd_rgb   ( osd_rgb      ) 
    );

    always_ff @( posedge clk or negedge arst_n ) 
    begin
        if (~arst_n)
        begin
            fg_color_reg <= '1; // all ones
            bg_color_reg <= '0; // all zeros
            bypass_reg   <= '0;
        end
        else
        begin
            if (wr_fg_color)
            begin
                fg_color_reg <= wr_data[CD-1:0];
            end
            if (wr_bg_color)
            begin
                bg_color_reg <= wr_data[CD-1:0];
            end
            if (wr_bypass)
            begin
                bypass_reg <= wr_data[0];
            end
        end
    end

    assign so_rgb = (bypass_reg || (osd_rgb == KEY_COLOR)) ? si_rgb : osd_rgb;

endmodule