module frame_src 
    import display_pkg::CD;
    import display_pkg::HD;
    import display_pkg::VD;
#(
    parameter IN_W = 3 // per pixel input write width
) (
    input  logic                  clk,

    input  logic [$clog2(HD/2):0] x, // we are using 320x240 instead of 640x480
    input  logic [$clog2(VD/2):0] y, // we are using 320x240 instead of 640x480

    input  logic                  wr_pix,
    input  logic [16:0]           wr_addr_pix,
    input  logic [3*IN_W-1:0]     wr_data_pix,

    output logic [CD-1:0]         frame_rgb
);

    logic [16:0]       r_addr;
    logic [3*IN_W-1:0] ram_rd_out_data;

    logic [CD-1:0]     converted_color;
    logic [CD-1:0]     frame_reg;

/*
    read_addr = 320*y + x == 256*y + 64*y + x == y<<8 + y<<6 + x
*/
    assign r_addr = {y, 8'd0} + {2'd0, y, 6'd0} + {7'd0, x};

    vga_ram #(
        .DW (3*IN_W) // total data width
    ) u_frame_buffer_ram (
        .clk    ( clk             ),
        .we     ( wr_pix          ),
        .addr_w ( wr_addr_pix     ), // 320x240 -> 76800 -> log2(76800) = 16.22
        .data_w ( wr_data_pix     ),
        .addr_r ( r_addr          ), // 320x240 -> 76800 -> log2(76800) = 16.22
        .data_r ( ram_rd_out_data ) 
    );

    frame_palette #(
        .IN_W  ( IN_W ),   // bits per channel in  (3 -> 9-bit total)
        .OUT_W ( CD/3 )    // bits per channel out (4 -> 12-bit total)
    ) u_palette_unit (
        .color_in  ( ram_rd_out_data ),
        .color_out ( converted_color ) 
    );

    always_ff @( posedge clk ) 
    begin
        frame_reg <= converted_color;
    end

    assign frame_rgb = frame_reg;

endmodule