module osd_src 
    import display_pkg::CD;
    import display_pkg::HT;
    import display_pkg::VT;
#(
    parameter KEY_COLOR = 0
) (
    input  logic clk,

    input  logic [$clog2(HT):0] x,
    input  logic [$clog2(VT):0] y,
    // tile ram write port
    input  logic [6:0]          xt,      // as in tile format the size is 80x30
    input  logic [4:0]          yt,      // as in tile format the size is 80x30
    input  logic [7:0]          char_in, // character in
    input  logic                w_en_ch, // character write enable
    // foreground/background color of tile
    input  logic [CD-1:0]       front_rgb,
    input  logic [CD-1:0]       back_rgb,
    // pixel output
    output logic [CD-1:0]       osd_rgb
);

    localparam NULL_CHAR = 7'b0000000;

    // font rom
    logic [6 :0]   char_addr;
    logic [10:0]   rom_addr;
    logic [3 :0]   row_addr;
    logic [2 :0]   bit_addr;
    logic [7 :0]   font_word;
    // tile ram
    logic [11:0]   addr_w;
    logic [11:0]   addr_r;
    logic [7 :0]   ch_ram_out;
    logic [7 :0]   ch_d1_reg;

    logic [2:0]    x_delay1_reg;
    logic [2:0]    x_delay2_reg;
    logic [3:0]    y_delay1_reg;

    logic          font_bit;
    logic          rev_bit;

    logic [CD-1:0] f_rgb;
    logic [CD-1:0] b_rgb;
    logic [CD-1:0] p_rgb;

    // rom
    assign row_addr = y_delay1_reg;
    assign rom_addr = {char_addr, row_addr};

    font_rom #(
        .DATA_WIDTH ( 8  ),
        .ADDR_WIDTH ( 11 )
    ) u_font_rom (
        .clk  ( clk       ),
        .addr ( rom_addr  ),
        .data ( font_word ) 
    );

    // tile ram write address
    assign addr_w    = {yt, xt};
    // tile ram read address
    assign addr_r    = {y[8:4], x[9:3]};
    assign char_addr = ch_ram_out[6:0]; // ascii code

    sync_rw_port_ram #(
        .DATA_WIDTH ( 8  ),
        .ADDR_WIDTH ( 12 )
    ) u_sync_rw_port_ram (
        .clk    ( clk        ),
        .w_en   ( w_en_ch    ),
        .addr_w ( addr_w     ),
        .din    ( char_in    ),
        .addr_r ( addr_r     ),
        .dout   ( ch_ram_out ) 
    );

    // select a bit
    assign bit_addr = x_delay2_reg;
    assign font_bit = font_word[~bit_addr]; // negation is required as the ascii stored was in the format 7:0 
                                            // while the screen displays from 0:639 so the output negation would 
                                            // ensure this.

    assign rev_bit  = ch_d1_reg[7];         // so as to revert the text color so to separate it from rest of the
                                            // characters being displayed on the screen.
    assign f_rgb    = rev_bit ? back_rgb : front_rgb;
    assign b_rgb    = rev_bit ? front_rgb : back_rgb;

    // palete circuit
    assign p_rgb    = font_bit ? f_rgb : b_rgb;
    // transparency control
    assign osd_rgb  = (ch_d1_reg[6:0] == NULL_CHAR) ? KEY_COLOR : p_rgb;

    always_ff @( posedge clk ) 
    begin
        y_delay1_reg <= y[3:0];
        x_delay1_reg <= x[2:0];
        x_delay2_reg <= x_delay1_reg;
        ch_d1_reg    <= ch_ram_out;
    end

/*
The four steps (Figure 24.3)
1. Split the coordinates.
    x is 10 bits. x[9:3] (7 bits) is the tile column and x[2:0] (3 bits) is the pixel column inside the tile.
    y is 9 bits. y[8:4] (5 bits) is the tile row and y[3:0] (4 bits) is the pixel row inside the tile.
2. Tile RAM (port b) gives the character.
    addr_b = {y[8:4], x[9:3]}, which is 12 bits.
    char_out is the 8-bit output with 7-bit ASCII code for the tile this pixel is in and last msb for rev_bit.
3. Font ROM gives one row of that character.
    rom_addr = {char_out[6:0], row_addr}, which is 7 + 4 = 11 bits (2048 locations).
    row_addr is y[3:0], which says which of the 16 rows of the glyph we want.
    font_word is 8 bits, the 8 pixels of that row.
4. 8-to-1 mux picks the pixel. bit_addr (from x[2:0]) selects one bit of font_word, and font_bit is the pixel 
    (1 = foreground, 0 = background).
*/

endmodule