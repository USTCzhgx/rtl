module ads42lb49_top #(
    parameter CHAN_NUM = 2,
    parameter AXI_DATA_WIDTH = 32,
    parameter AXI_ADDR_WIDTH = 5
)(
    // Clock & Reset Inputs
    input                       sys_clk,
    input                       sys_rst_n,
    
    // AXI LITE Slave Interface
    input  [AXI_ADDR_WIDTH-1:0] axil_awaddr,
    input  [2:0]                axil_awprot, 
    input                       axil_awvalid,
    output                      axil_awready,
    
    input  [AXI_DATA_WIDTH-1:0] axil_wdata,
    input  [3:0]                axil_wstrb,
    input                       axil_wvalid,
    output                      axil_wready,
    
    output [1:0]                axil_bresp,
    output                      axil_bvalid,
    input                       axil_bready,
    
    input  [AXI_ADDR_WIDTH-1:0] axil_araddr,
    input  [2:0]                axil_arprot, 
    input                       axil_arvalid,
    output                      axil_arready,
    
    output [AXI_DATA_WIDTH-1:0] axil_rdata,
    output [1:0]                axil_rresp,
    output                      axil_rvalid,
    input                       axil_rready,

    // ADC SPI Interface
    input                       adc_spi_miso,
    output                      adc_spi_mosi,
    output                      adc_spi_sclk,
    output                      adc_spi_cs_n,
    output                      adc_reset_pin, // ADC Ó²¼þ¸´Î»Òý½Å

    //ADC LVDS DDR Interface
    output                      adc_ddr_clkinp,
    output                      adc_ddr_clkinm,

    input                       adc_ddr_clkoutp,
    input                       adc_ddr_clkoutm,

    input  [14:0]               adc_ddr_dataAp,
    input  [14:0]               adc_ddr_dataAm,
    
    input  [14:0]               adc_ddr_dataBp,
    input  [14:0]               adc_ddr_dataBm
);

    // =====================================================
    // Instantiation: ADC SPI Configuration Module
    // =====================================================
    adc_spi_cfg #(
        .AXI_DATA_WIDTH (AXI_DATA_WIDTH),
        .AXI_ADDR_WIDTH (AXI_ADDR_WIDTH)
    ) u_adc_spi_cfg (
        // System Clock & Reset
        .S_AXI_ACLK    (sys_clk),
        .S_AXI_ARESETN (sys_rst_n),

        // AXI4-Lite Write Address Channel
        .S_AXI_AWADDR  (axil_awaddr),
        .S_AXI_AWVALID (axil_awvalid),
        .S_AXI_AWREADY (axil_awready),

        // AXI4-Lite Write Data Channel
        .S_AXI_WDATA   (axil_wdata),
        .S_AXI_WSTRB   (axil_wstrb),
        .S_AXI_WVALID  (axil_wvalid),
        .S_AXI_WREADY  (axil_wready),

        // AXI4-Lite Write Response Channel
        .S_AXI_BRESP   (axil_bresp),
        .S_AXI_BVALID  (axil_bvalid),
        .S_AXI_BREADY  (axil_bready),

        // AXI4-Lite Read Address Channel
        .S_AXI_ARADDR  (axil_araddr),
        .S_AXI_ARVALID (axil_arvalid),
        .S_AXI_ARREADY (axil_arready),

        // AXI4-Lite Read Data Channel
        .S_AXI_RDATA   (axil_rdata),
        .S_AXI_RRESP   (axil_rresp),
        .S_AXI_RVALID  (axil_rvalid),
        .S_AXI_RREADY  (axil_rready),

        // Physical Interface (SPI & Control)
        .i_spi_miso    (adc_spi_miso),
        .o_adc_reset   (adc_reset_pin),
        .o_spi_mosi    (adc_spi_mosi),
        .o_spi_sclk    (adc_spi_sclk),
        .o_spi_cs_n    (adc_spi_cs_n)
    );






endmodule