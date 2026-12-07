module vga_ram #(
    parameter DW = 9
) (
    input  logic          clk,

    input  logic          we,
    input  logic [16:0]   addr_w, // 320x240 -> 76800 -> log2(76800) = 16.22
    input  logic [DW-1:0] data_w,

    input  logic [16:0]   addr_r, // 320x240 -> 76800 -> log2(76800) = 16.22
    output logic [DW-1:0] data_r
);

    logic [DW-1:0] data_r_64k;
    logic [DW-1:0] data_r_16k;

    logic          we_64k;
    logic          we_16k;

    logic          sel_16k_d;

    assign data_r = sel_16k_d ? data_r_16k : data_r_64k;

    assign we_64k = we & ~addr_w[16];
    assign we_16k = we &  addr_w[16] & ~addr_w[15] & ~addr_w[14]; // to be safe from stray read

    sync_rw_port_ram #(
        .DATA_WIDTH ( DW ),
        .ADDR_WIDTH ( 16 )
    ) u_ram_64k_unit (
        .clk    ( clk          ),
        .w_en   ( we_64k       ),
        .addr_w ( addr_w[15:0] ),
        .din    ( data_w       ),
        .addr_r ( addr_r[15:0] ),
        .dout   ( data_r_64k   ) 
    );

    sync_rw_port_ram #(
        .DATA_WIDTH ( DW ),
        .ADDR_WIDTH ( 14 )
    ) u_ram_16k_unit (
        .clk    ( clk          ),
        .w_en   ( we_16k       ),
        .addr_w ( addr_w[13:0] ),
        .din    ( data_w       ),
        .addr_r ( addr_r[13:0] ),
        .dout   ( data_r_16k   ) 
    );

    always_ff @( posedge clk ) 
    begin
        sel_16k_d <= addr_r[16];
    end

/*
Make sure the address (addr_r or addr_w) < 76,800. 
As there is garbage above this range.

BRAM count on Artix-7 35T: 
    This 64K×9 + 16K×9 pair uses 20.5 BRAM tiles 
    (20 RAMB36E1 + 1 RAMB18E1), fitting comfortably 
    alongside your current 14.50 BRAM usage 
    (~35 / 50 tiles total).
*/

endmodule