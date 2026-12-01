module mouse_src 
    import  display_pkg::CD;
    import  display_pkg::HT;
    import  display_pkg::VT;
#(
    parameter ADDR      = 10,
    parameter KEY_COLOR = 0
) (
    input  logic                clk,

    input  logic [$clog2(HT):0] x, // x and y coordinate
    input  logic [$clog2(VT):0] y, // x and y coordinate
    input  logic [$clog2(HT):0] x0,// sprite origin coordinates
    input  logic [$clog2(VT):0] y0,// sprite origin coordinates
    // sprite ram write
    input  logic                w_en,
    input  logic [ADDR-1:0]     addr_w,
    input  logic [CD-1:0]       pixel_in,

    output logic [CD-1:0]       mouse_rgb
);
    
    localparam H_SIZE = 32; // horizontal size of sprite
    localparam V_SIZE = 32; // vertical size of sprite

    logic signed [$clog2(HT)+1:0] xr; // relative x/y coordinates
    logic signed [$clog2(VT)+1:0] yr; // relative x/y coordinates
    logic                         in_region;
    logic [ADDR-1:0]              addr_r;
    logic [CD-1:0]                full_rgb;
    logic [CD-1:0]                out_rgb;
    logic [CD-1:0]                out_rgb_d1_reg;

    // synchronous read + write
    mouse_ram_lut # (
        .DATA_WIDTH( CD   ),
        .ADDR_WIDTH( ADDR )
    ) u_mouse_ram_lut (
        .clk    ( clk      ),
        .w_en   ( w_en     ),
        .addr_w ( addr_w   ),
        .din    ( pixel_in ),
        .addr_r ( addr_r   ),
        .dout   ( full_rgb ) 
    );

    assign xr     = $signed({1'b0, x}) - $signal({1'b0, x0});
    assign yr     = $signed({1'b0, y}) - $signal({1'b0, y0});
    
    assign addr_r = {yr[4:0], xr[4:0]};

    // in-region comparison and calculation
    assign in_region = (0 <= xr) && (xr < H_SIZE) && (0 <= yr) && (yr < V_SIZE);
    assign out_rgb   = in_region ? full_rgb : KEY_COLOR;

    // 1 delay by ram and 2nd delay here
    always_ff @( posedge clk ) 
    begin
        out_rgb_d1_reg <= out_rgb;
    end

    assign mouse_rgb = out_rgb_d1_reg;

endmodule