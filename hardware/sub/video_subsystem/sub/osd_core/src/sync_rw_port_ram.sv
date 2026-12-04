module sync_rw_port_ram #(
    parameter DATA_WIDTH = 2,
    parameter ADDR_WIDTH = 10
) (
    input  logic                  clk,

    input  logic                  w_en,
    input  logic [ADDR_WIDTH-1:0] addr_w,
    input  logic [DATA_WIDTH-1:0] din,

    input  logic [ADDR_WIDTH-1:0] addr_r,
    output logic [DATA_WIDTH-1:0] dout
);

    logic [DATA_WIDTH-1:0] ram [0:2**ADDR_WIDTH-1];
    logic [DATA_WIDTH-1:0] data_reg;

    // for initial values of ram
    initial begin
        $readmemh("../text_bitmap.txt", ram);
    end

    always_ff @( posedge clk ) 
    begin
        if (w_en)
        begin
            ram[addr_w] <= din;
        end

        data_reg <= ram[addr_r];
    end

    assign dout = data_reg;

endmodule