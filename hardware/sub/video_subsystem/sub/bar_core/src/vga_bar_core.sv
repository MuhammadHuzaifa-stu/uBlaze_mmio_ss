module vga_bar_core
    import display_pkg::CD;
    import display_pkg::HT;
    import display_pkg::VT;
    import mcs_io_pkg::VIDEO_SLOT_REG;
#(
    parameter  VIDEO_DATA_WIDTH = 32
)(
    input  logic                        clk,
    input  logic                        arst_n,
    // video slot interface
    input  logic [$clog2(HT):0]         x,
    input  logic [$clog2(VT):0]         y,
    input  logic                        cs,
    input  logic                        write,
    input  logic [VIDEO_SLOT_REG-1  :0] addr,
    input  logic [VIDEO_DATA_WIDTH-1:0] wr_data,
    // stream interface
    input  logic [CD-1:0]               si_rgb,
    output logic [CD-1:0]               so_rgb
);

    logic          wr_en;
    logic          bypass_reg;
    logic [CD-1:0] bar_rgb;
    
    assign wr_en  = write & cs;
    // blending: bypass mux
    assign so_rgb = bypass_reg ? si_rgb : bar_rgb;

    bar_src u_bar_src (
        .clk    ( clk     ),
        .arst_n ( arst_n  ),
        .x      ( x       ),
        .y      ( y       ),
        .rgb    ( bar_rgb ) 
    );

    always_ff @( posedge clk or negedge arst_n ) 
    begin
        if (~arst_n)
        begin
            bypass_reg <= 'd1;
        end
        else if (wr_en)
        begin
            bypass_reg <= wr_data[0];
        end
    end

endmodule