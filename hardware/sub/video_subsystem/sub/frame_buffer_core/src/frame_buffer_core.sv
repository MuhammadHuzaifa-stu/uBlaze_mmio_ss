module frame_buffer_core
    import display_pkg::CD;
    import display_pkg::HD;
    import display_pkg::VD;
    import display_pkg::FRAME_BUFF_INW;
#(
    parameter  VIDEO_DATA_WIDTH = 32,
    parameter  ADDR_WIDTH       = 20
)(
    input  logic                        clk,
    input  logic                        arst_n,
    // frame counter
    input  logic [$clog2(HD):0]         x, // 640x480
    input  logic [$clog2(VD):0]         y, // 640x480
    // video slot interface
    input  logic                        cs,
    input  logic                        write,
    input  logic [ADDR_WIDTH-1  :0]     addr,
    input  logic [VIDEO_DATA_WIDTH-1:0] wr_data,
    // stream interface
    input  logic [CD-1:0]               si_rgb,
    output logic [CD-1:0]               so_rgb
);

    logic          wr_en;
    logic          wr_pix;
    logic          wr_bypass;

    logic [CD-1:0] osd_rgb;
    logic [CD-1:0] frame_rgb;
    logic          bypass_reg;

    frame_src # (
        .IN_W ( FRAME_BUFF_INW / 3 ) // per pixel input write width
    ) u_frame_src (
        .clk         ( clk                         ),
        .x           ( x[$clog2(HD):1]             ), // we are using 320x240 instead of 640x480
        .y           ( y[$clog2(VD):1]             ), // we are using 320x240 instead of 640x480
        .wr_pix      ( wr_pix                      ),
        .wr_addr_pix ( addr[16:0]                  ),
        .wr_data_pix ( wr_data[FRAME_BUFF_INW-1:0] ),
        .frame_rgb   ( frame_rgb                   ) 
    );

    always_ff @( posedge clk or negedge arst_n ) 
    begin
        if (~arst_n)
        begin
            bypass_reg <= 'd0;
        end
        else
        begin
            if (wr_bypass)
            begin
                bypass_reg <= wr_data[0];
            end
        end
    end

    assign wr_en     = write & cs;
    assign wr_bypass = wr_en && addr == 20'hfffff;
    assign wr_pix    = wr_en && addr != 20'hfffff;

    assign so_rgb = bypass_reg ? si_rgb : frame_rgb;

endmodule