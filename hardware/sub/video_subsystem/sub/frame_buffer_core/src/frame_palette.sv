module frame_palette #(
    parameter IN_W  = 3,   // bits per channel in  (3 -> 9-bit total)
    parameter OUT_W = 4    // bits per channel out (4 -> 12-bit total)
) (
    input  logic [3*IN_W-1 :0] color_in,
    output logic [3*OUT_W-1:0] color_out
);

    localparam PAD_W = (OUT_W > IN_W) ? (OUT_W - IN_W) : 0;

    logic [IN_W-1 :0] r_in; 
    logic [IN_W-1 :0] g_in; 
    logic [IN_W-1 :0] b_in;

    logic [OUT_W-1:0] r_out; 
    logic [OUT_W-1:0] g_out; 
    logic [OUT_W-1:0] b_out;

    // Extract R, G, B input channels (MSB = R, middle = G, LSB = B)
    assign {r_in, g_in, b_in} = color_in;

    always_comb 
    begin
        if (OUT_W <= IN_W)
        begin
            // Truncate lower bits if narrowing
            r_out = r_in[IN_W-1 -: OUT_W];
            g_out = g_in[IN_W-1 -: OUT_W];
            b_out = b_in[IN_W-1 -: OUT_W];
        end 
        else 
        begin
            // Replicate MSB into lower padding bits so min->0 and max->all-1s
            r_out = {r_in, {PAD_W{r_in[IN_W-1]}}};
            g_out = {g_in, {PAD_W{g_in[IN_W-1]}}};
            b_out = {b_in, {PAD_W{b_in[IN_W-1]}}};
        end
    end

    assign color_out = {r_out, g_out, b_out};

endmodule