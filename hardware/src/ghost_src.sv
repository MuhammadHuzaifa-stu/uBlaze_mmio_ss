module ghost_src 
    import display_pkg::CD;
    import display_pkg::HT;
    import display_pkg::VT;
#(
    parameter ADDR      = 10,
    parameter KEY_COLOR = 0
) (
    input  logic                clk,

    input  logic [$clog2(HT):0] x,    // x and y coordinate
    input  logic [$clog2(VT):0] y,    // x and y coordinate
    input  logic [$clog2(HT):0] x0,   // sprite origin coordinates
    input  logic [$clog2(VT):0] y0,   // sprite origin coordinates
    input  logic [4:0]          ctrl, // sprite control
    // sprite ram write
    input  logic                w_en,
    input  logic [ADDR-1:0]     addr_w,
    input  logic [1:0]          pixel_in,

    output logic [CD-1:0]       sprite_rgb
);
    
    localparam H_SIZE     = 16;
    localparam V_SIZE     = 16;
    localparam RAM_DWIDTH = 2;

    logic [$clog2(HT)+1:0] xr;
    logic [$clog2(VT)+1:0] yr;

    logic                  in_region;

    logic [ADDR-1:0]       addr_r;

    logic [1:0]            sid;        // one of the four images id
    logic [1:0]            plt_code;   // color code against the selected ghost image 
                                       // present/written in the ram

    logic                  frame_tick; // 60Hz tick
    logic                  ani_tick;   // 6Hz tick
    logic                  auto;

    logic [3:0]            c_reg;      // counter for generating ani tick -> final animation frame/sec
    logic [3:0]            c_next;

    logic [1:0]            ani_next;
    logic [1:0]            ani_reg;
    logic [1:0]            gc_color_sel;
    logic [1:0]            gc_id_sel;

    logic [$clog2(HT):0]   x_d1_reg;

    logic [CD-1:0]         out_rgb;
    logic [CD-1:0]         full_rgb;
    logic [CD-1:0]         ghost_rgb;
    logic [CD-1:0]         out_rgb_d1_reg;

    assign gc_color_sel = ctrl[4:3];   // color of the ghost
    assign gc_id_sel    = ctrl[1:0];   // desired ghost image
    assign auto         = ctrl[2];     // still image or animation

    assign xr           = $signed({1'b0, x}) - $signed({1'b0, x0});
    assign yr           = $signed({1'b0, y}) - $signed({1'b0, y0});

                        //     animation : still
    assign sid          = auto ? ani_reg : gc_id_sel;
    assign addr_r       = {sid, yr[3:0], xr[3:0]};

    assign in_region    = (0 <= xr) && (xr < H_SIZE) && (0 <= yr) && (yr < V_SIZE);
    assign out_rgb      = in_region ? full_rgb : KEY_COLOR;

    assign frame_tick   = (x_d1_reg == 0) && (x == 1) && (y == 0);
    assign ani_tick     = frame_tick && (c_reg == 0);

    ghost_ram_lut # (
        .DATA_WIDTH ( RAM_DWIDTH ),     // there are only 4 colors in the ghost image
        .ADDR_WIDTH ( ADDR       )      // ghost is of 16x16 square -> 2^4 x 2^4 = 2^8
                                        // but there are 4 such images so 4 x 2^8 = 2^10
    ) u_ghost_ram_lut (
        .clk    ( clk      ),
        .w_en   ( w_en     ),
        .addr_w ( addr_w   ),
        .din    ( pixel_in ),
        .addr_r ( addr_r   ),
        .dout   ( plt_code ) 
    );

    always_comb 
    begin : ghost_clr_sel
        case (gc_color_sel)
            2'b00  : ghost_rgb = 12'hf00;  // red
            2'b01  : ghost_rgb = 12'hf8b;  // pink
            2'b10  : ghost_rgb = 12'hfa0;  // orange
            default: ghost_rgb = 12'h0ff;  // cyan
        endcase    
    end

    always_comb 
    begin : plt_table
        case (plt_code)
            2'b00  : full_rgb = 12'h000;   // chroma key
            2'b01  : full_rgb = 12'h111;   // dark grey
            2'b10  : full_rgb = ghost_rgb; // ghost body color
            default: full_rgb = 12'hfff;   // white
        endcase    
    end

    always_ff @( posedge clk ) 
    begin
        x_d1_reg <= x;
        c_reg    <= c_next;
        ani_reg  <= ani_next;
    end

    assign c_next   = (frame_tick && c_reg == 9) ? 0 : frame_tick ? c_reg + 1 : c_reg;
    assign ani_next = ani_tick ? ani_reg + 1 : ani_reg;

    always_ff @( posedge clk ) 
    begin
        out_rgb_d1_reg <= out_rgb;
    end

    assign sprite_rgb = out_rgb_d1_reg;

endmodule