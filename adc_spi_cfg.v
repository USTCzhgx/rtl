module adc_spi_cfg #(
    parameter integer AXI_DATA_WIDTH = 32,
    parameter integer AXI_ADDR_WIDTH = 5
)(
    input                               S_AXI_ACLK,
    input                               S_AXI_ARESETN,

    // AXI4-Lite Write Address
    input  [AXI_ADDR_WIDTH-1:0]         S_AXI_AWADDR,
    input                               S_AXI_AWVALID,
    output                              S_AXI_AWREADY,

    // AXI4-Lite Write Data
    input  [AXI_DATA_WIDTH-1:0]         S_AXI_WDATA,
    input  [(AXI_DATA_WIDTH/8)-1:0]     S_AXI_WSTRB,
    input                               S_AXI_WVALID,
    output                              S_AXI_WREADY,

    // AXI4-Lite Write Response
    output [1:0]                        S_AXI_BRESP,
    output                              S_AXI_BVALID,
    input                               S_AXI_BREADY,

    // AXI4-Lite Read Address
    input  [AXI_ADDR_WIDTH-1:0]         S_AXI_ARADDR,
    input                               S_AXI_ARVALID,
    output                              S_AXI_ARREADY,

    // AXI4-Lite Read Data
    output reg [AXI_DATA_WIDTH-1:0]     S_AXI_RDATA, // 【修正1】加上 reg
    output [1:0]                        S_AXI_RRESP,
    output                              S_AXI_RVALID,
    input                               S_AXI_RREADY,

    // Physical Interface
    input                               i_spi_miso,
    output                              o_adc_reset,
    output                              o_spi_mosi, // 需在 SPI Core 中驱动
    output                              o_spi_sclk, // 需在 SPI Core 中驱动
    output                              o_spi_cs_n  // 需在 SPI Core 中驱动
);


// AXI internal signals
reg axi_awready, axi_wready;
reg axi_bvalid;
reg axi_arready, axi_rvalid;
reg [1:0] axi_bresp, axi_rresp;
reg [AXI_ADDR_WIDTH-1:0] axi_araddr;

// 移除 assign S_AXI_RDATA，改为在 always 块中直接驱动 reg 类型的端口
assign S_AXI_AWREADY = axi_awready;
assign S_AXI_WREADY  = axi_wready;
assign S_AXI_BRESP   = axi_bresp;
assign S_AXI_BVALID  = axi_bvalid;
assign S_AXI_ARREADY = axi_arready;
assign S_AXI_RRESP   = axi_rresp;
assign S_AXI_RVALID  = axi_rvalid;


// Write channel state
reg aw_done, w_done;
reg [AXI_ADDR_WIDTH-1:0] wr_addr_latched;
reg [AXI_DATA_WIDTH-1:0] wr_data_latched;
reg [(AXI_DATA_WIDTH/8)-1:0] wr_strb_latched;

wire slv_reg_wren;


// Slave registers
reg [31:0] CTRL_REG;      // 0x00 bit[0]:
reg [31:0] CMD_DATA_REG;  // 0x04
reg [31:0] RD_DATA_REG;   // 0x08 (RO)
reg [31:0] slv_reg3;      // 0x0C
reg [31:0] slv_reg4;      // 0x10
reg [31:0] slv_reg5;      // 0x14



// SPI if
wire [15:0] adc_spi_write_data;
wire adc_spi_busy;
wire adc_spi_done;
wire [7:0] rx_data;
wire rx_valid;

wire reset_pulse;
wire start_pulse;
wire adc_reset_int;
integer i;


// Write Address Channel
always @(posedge S_AXI_ACLK) begin
    if (!S_AXI_ARESETN) begin
        axi_awready     <= 1'b0;
        aw_done         <= 1'b0;
        wr_addr_latched <= {AXI_ADDR_WIDTH{1'b0}};
    end else begin
        axi_awready <= !aw_done; // 只有没完成时才 Ready

        if (axi_awready && S_AXI_AWVALID) begin
            aw_done         <= 1'b1;
            wr_addr_latched <= S_AXI_AWADDR;
        end else if (slv_reg_wren) begin
            aw_done <= 1'b0; // 写完后复位状态
        end
    end
end

// Write Data Channel
always @(posedge S_AXI_ACLK) begin
    if (!S_AXI_ARESETN) begin
        axi_wready      <= 1'b0;
        w_done          <= 1'b0;
        wr_data_latched <= {AXI_DATA_WIDTH{1'b0}};
        wr_strb_latched <= {(AXI_DATA_WIDTH/8){1'b0}};
    end else begin
        axi_wready <= !w_done;

        if (axi_wready && S_AXI_WVALID) begin
            w_done          <= 1'b1;
            wr_data_latched <= S_AXI_WDATA;
            wr_strb_latched <= S_AXI_WSTRB;
        end else if (slv_reg_wren) begin
            w_done <= 1'b0;
        end
    end
end

assign slv_reg_wren = aw_done && w_done && !axi_bvalid;


// Write Response Channel
always @(posedge S_AXI_ACLK) begin
    if (!S_AXI_ARESETN) begin
        axi_bvalid <= 1'b0;
        axi_bresp  <= 2'b00;
    end else begin
        if (slv_reg_wren)
            axi_bvalid <= 1'b1;
        else if (axi_bvalid && S_AXI_BREADY)
            axi_bvalid <= 1'b0;
    end
end


// Register Write Logic
always @(posedge S_AXI_ACLK) begin
    if (!S_AXI_ARESETN) begin
        CTRL_REG     <= 32'd0;
        CMD_DATA_REG <= 32'd0;
        slv_reg3     <= 32'd0;
        slv_reg4     <= 32'd0;
        slv_reg5     <= 32'd0;
    end else begin
        if (slv_reg_wren) begin
            case (wr_addr_latched[4:2])
                3'h0: for (i=0;i<4;i=i+1) if (wr_strb_latched[i]) CTRL_REG[8*i +: 8] <= wr_data_latched[8*i +: 8];
                3'h1: for (i=0;i<4;i=i+1) if (wr_strb_latched[i]) CMD_DATA_REG[8*i +: 8] <= wr_data_latched[8*i +: 8];
                // 3'h2: RD_DATA_REG is Read Only
                3'h3: for (i=0;i<4;i=i+1) if (wr_strb_latched[i]) slv_reg3[8*i +: 8] <= wr_data_latched[8*i +: 8];
                3'h4: for (i=0;i<4;i=i+1) if (wr_strb_latched[i]) slv_reg4[8*i +: 8] <= wr_data_latched[8*i +: 8];
                3'h5: for (i=0;i<4;i=i+1) if (wr_strb_latched[i]) slv_reg5[8*i +: 8] <= wr_data_latched[8*i +: 8];
            endcase
        end
        if (CTRL_REG[0]) CTRL_REG[0] <= 1'b0;
        if (CTRL_REG[1]) CTRL_REG[1] <= 1'b0;
        
        // if (rx_data_valid) RD_DATA_REG <= {24'd0, rx_data_wire};
    end
end

always @(posedge S_AXI_ACLK) begin
    if (!S_AXI_ARESETN) begin
        // 复位时清零
        RD_DATA_REG <= 32'd0;
    end else begin
        if (rx_valid) begin
            RD_DATA_REG[7:0] <= rx_data;
        end
        // Bit 31: 实时反映 Busy 状态
        // CPU 读取时，检查最高位是否为 0 即可知道是否空闲
        RD_DATA_REG[31] <= adc_spi_busy;
        RD_DATA_REG[30] <= adc_spi_done; 
        RD_DATA_REG[29:8] <= 22'd0;
    end
end



// Read Address Channel 
always @(posedge S_AXI_ACLK) begin
    if (!S_AXI_ARESETN) begin
        axi_arready <= 1'b0;
        axi_araddr  <= {AXI_ADDR_WIDTH{1'b0}};
    end else begin
        // 只有在空闲时（!rvalid）才允许接收新地址
        if (!axi_arready && S_AXI_ARVALID) begin
            axi_arready <= 1'b1;
            axi_araddr  <= S_AXI_ARADDR;
        end else begin
            axi_arready <= 1'b0;
        end
    end
end


// Read Data Channel
always @(posedge S_AXI_ACLK) begin
    if (!S_AXI_ARESETN) begin
        axi_rvalid <= 1'b0;
        axi_rresp  <= 2'b00;
    end else begin
        // 当地址握手成功，且当前 rvalid 为低（空闲）时，拉高 valid
        if (axi_arready && S_AXI_ARVALID && !axi_rvalid) begin
            axi_rvalid <= 1'b1;
            axi_rresp  <= 2'b00; // OKAY
        end else if (axi_rvalid && S_AXI_RREADY) begin
            axi_rvalid <= 1'b0;
        end
    end
end


// Read Mux
always @(*) begin
    case (axi_araddr[4:2])
        3'h0: S_AXI_RDATA = CTRL_REG;
        3'h1: S_AXI_RDATA = CMD_DATA_REG;
        3'h2: S_AXI_RDATA = RD_DATA_REG;
        3'h3: S_AXI_RDATA = slv_reg3;
        3'h4: S_AXI_RDATA = slv_reg4;
        3'h5: S_AXI_RDATA = slv_reg5;
        default: S_AXI_RDATA = 32'd0;
    endcase
end




assign adc_spi_write_data = CMD_DATA_REG[15:0];
assign reset_pulse = CTRL_REG[0];
assign start_pulse = CTRL_REG[1];
assign o_adc_reset = adc_reset_int;

adc_spi_core #(
    .CLK_FREQ_MHZ(100),
    .SPI_CLK_MHZ(10)
) adc_spi_core(
    .clk(S_AXI_ACLK),
    .rst_n(S_AXI_ARESETN),

    .reset_pulse(reset_pulse), 
    .start_pulse(start_pulse),
    .cmd_data(adc_spi_write_data),   

    .busy(adc_spi_busy),       
    .done(adc_spi_done),       
    .rx_data(rx_data),    
    .rx_valid(rx_valid),   

    .spi_sclk(o_spi_sclk),
    .spi_reset(adc_reset_int),
    .spi_mosi(o_spi_mosi),
    .spi_miso(i_spi_miso),
    .spi_cs_n(o_spi_cs_n)
    
);
endmodule