module frame_buffer_core
    import display_pkg::CD;
    import mcs_io_pkg::VIDEO_SLOT_REG;
#(
    parameter  VIDEO_DATA_WIDTH = 32
)(
    input  logic                        clk,
    input  logic                        arst_n,
    // video slot interface
    input  logic                        cs,
    input  logic                        write,
    input  logic [VIDEO_SLOT_REG-1  :0] addr,
    input  logic [VIDEO_DATA_WIDTH-1:0] wr_data,
    // stream interface
    input  logic [CD-1:0]               si_rgb,
    output logic [CD-1:0]               so_rgb
);

    logic si_rgb_reg_d1;
    logic si_rgb_reg_d2;

    always_ff @( posedge clk or negedge arst_n ) 
    begin
        if (~arst_n)
        begin
            si_rgb_reg_d1 <= 'd0;
            si_rgb_reg_d2 <= 'd0;
        end
        else
        begin
            si_rgb_reg_d1 <= si_rgb;
            si_rgb_reg_d2 <= si_rgb_reg_d1;
        end        
    end

    assign so_rgb = si_rgb_reg_d2;

endmodule