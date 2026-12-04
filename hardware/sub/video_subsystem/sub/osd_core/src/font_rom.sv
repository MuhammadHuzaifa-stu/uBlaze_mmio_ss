module font_rom #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 11
) (
    input  logic                  clk,
    input  logic [ADDR_WIDTH-1:0] addr,
    output logic [DATA_WIDTH-1:0] data
);

    logic [DATA_WIDTH-1:0] rom [0:2**ADDR_WIDTH-1];
    logic [DATA_WIDTH-1:0] data_reg;

    initial begin
        $readmemb("../font.txt", rom);
    end

    always_ff @( posedge clk ) 
    begin
        data_reg <= rom[addr];
    end
    
    assign data = data_reg;

endmodule