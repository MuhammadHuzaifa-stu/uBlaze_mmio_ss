module vga_sprite_mouse_core 
    import display_pkg::CD; 
    import display_pkg::HT; 
    import display_pkg::VT;

    import mcs_io_pkg::VIDEO_SLOT_REG;
#(
    parameter ADDR_WIDTH       = 10,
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
    logic                wr_ram;
    logic                wr_reg;
    logic                wr_bypass;
    logic                wr_x0;
    logic                wr_y0;

    logic [CD-1:0]       mouse_rgb;
    logic [CD-1:0]       chrom_rgb;

    logic [$clog2(HT):0] x0_reg;
    logic [$clog2(VT):0] y0_reg;

    logic                bypass_reg;

    assign wr_en     = write & cs;
    assign wr_ram    = ~addr[13] & wr_en;
    assign wr_reg    =  addr[13] & wr_en;

    assign wr_bypass = wr_reg & (addr[1:0] == 'b00);
    assign wr_x0     = wr_reg & (addr[1:0] == 'b01);
    assign wr_y0     = wr_reg & (addr[1:0] == 'b10);

    mouse_src # (
        .ADDR      ( ADDR_WIDTH ),
        .KEY_COLOR ( KEY_COLOR  ) 
    ) u_mouse_src (
        .clk       ( clk                  ),
        .x         ( x                    ), // x and y coordinate
        .y         ( y                    ), // x and y coordinate
        .x0        ( x0_reg               ),// sprite origin coordinates
        .y0        ( y0_reg               ),// sprite origin coordinates
        // sprite ram write
        .w_en      ( wr_ram               ),
        .addr_w    ( addr[ADDR_WIDTH-1:0] ),
        .pixel_in  ( wr_data[CD-1:0]      ),
        .mouse_rgb ( mouse_rgb            ) 
    );

    always_ff @( posedge clk or negedge arst_n ) 
    begin
        if (~arst_n)
        begin
            x0_reg     <= 'd0;
            y0_reg     <= 'd0;
            bypass_reg <= 'd0;
        end
        else
        begin
            if (wr_x0)
            begin
                x0_reg <= wr_data[$clog2(HT):0];
            end
            if (wr_y0)
            begin
                y0_reg <= wr_data[$clog2(VT):0];
            end
            if (wr_bypass)
            begin
                bypass_reg <= wr_data[0]; 
            end
        end
    end

    // chroma key blending and multiplexing
    assign chrom_rgb = (mouse_rgb != KEY_COLOR) ? mouse_rgb : si_rgb;
    assign so_rgb    = (bypass_reg) ? si_rgb : chrom_rgb;

endmodule