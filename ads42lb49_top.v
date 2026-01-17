module ads42lb49_top #(
    parameter CHAN_NUM = 2
)(
    // Clock & Reset Inputs
    input                         sys_clk,
    input                         sys_rst_n,
    
    // AXI LITE Slave Interface
    input  [4:0]                  axil_awaddr,
    input  [2:0]                  axil_awprot,
    input                         axil_awvalid,
    output                        axil_awready,
    
    input  [31:0]                 axil_wdata,
    input  [3:0]                  axil_wstrb,
    input                         axil_wvalid,
    output                        axil_wready,
    
    output [1:0]                  axil_bresp,
    output                        axil_bvalid,
    input                         axil_bready,
    
    input  [4:0]                  axil_araddr,
    input  [2:0]                  axil_arprot,
    input                         axil_arvalid,
    output                        axil_arready,
    
    output [31:0]                 axil_rdata,
    output [1:0]                  axil_rresp,
    output                        axil_rvalid,
    input                         axil_rready

);


endmodule