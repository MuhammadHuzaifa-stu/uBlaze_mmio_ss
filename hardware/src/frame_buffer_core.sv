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

    assign so_rgb = si_rgb;

endmodule