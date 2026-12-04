module mouse_ram_lut #(
    parameter DATA_WIDTH = 12,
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
        $readmemh("../mouse_pointer.txt", ram);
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

// The initial 2^10-element pointer bitmap is stored in the "mouse_pointer.txt" file.
// These values are loaded into the BRAM when the FPGA device is
// programmed. The module functions as a ROM if no software-initiated write operation is performed.

endmodule