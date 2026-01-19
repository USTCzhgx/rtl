module lvds_phy_iddr #(
    parameter integer Fs = 100
)(
    input           clk,            // 系统驱动时钟
    input           rst_n,

    // ADC 接口 (物理引脚)
    output          adc_ddr_clkinp,
    output          adc_ddr_clkinm,
    
    input           adc_ddr_clkoutp,
    input           adc_ddr_clkoutm,

    input   [6:0]   adc_ddr_dataAp,
    input   [6:0]   adc_ddr_dataAm,

    input   [6:0]   adc_ddr_dataBp,
    input   [6:0]   adc_ddr_dataBm,

    // 用户逻辑接口
    output  [13:0]  user_data_a,    
    output  [13:0]  user_data_b,
    output          user_clk
);


    // 1. 输入时钟缓冲 (Clock Input)
    wire adc_clk_in_diff;
    
    IBUFDS #(
        .DIFF_TERM("TRUE") 
    ) u_clk_ibufds (
        .I  (adc_ddr_clkoutp),
        .IB (adc_ddr_clkoutm),
        .O  (adc_clk_in_diff)
    );

    BUFG u_clk_bufg (
        .I  (adc_clk_in_diff),
        .O  (user_clk)        
    );

    // 2. 数据通道 A 
    wire [6:0] data_a_bit;
    genvar i;
    
    generate
        for (i = 0; i < 7; i = i + 1) begin : chA_phy
            IBUFDS #(
                .DIFF_TERM("TRUE")
            ) IBUFDS_inst (
                .O  (data_a_bit[i]), 
                .I  (adc_ddr_dataAp[i]), 
                .IB (adc_ddr_dataAm[i]) 
            );

            IDDRE1 #(
                .DDR_CLK_EDGE   ("SAME_EDGE_PIPELINED"), 
                .IS_CB_INVERTED (1'b0),          
                .IS_C_INVERTED  (1'b0)           
            ) IDDRE1_inst (
                .Q1 (user_data_a[2*i]),      // Bit 0, 2...
                .Q2 (user_data_a[2*i+1]),    // Bit 1, 3...
                .C  (user_clk), 
                .CB (1'b0),                  
                .D  (data_a_bit[i]), 
                .R  (!rst_n)              
            );
        end
    endgenerate

    // 3. 数据通道 B 
    wire [6:0] data_b_bit;
    
    generate
        for (i = 0; i < 7; i = i + 1) begin : chB_phy
            IBUFDS #(
                .DIFF_TERM("TRUE")
            ) IBUFDS_inst (
                .O  (data_b_bit[i]),        
                .I  (adc_ddr_dataBp[i]), 
                .IB (adc_ddr_dataBm[i]) 
            );

            // 3.2 DDR 转 SDR
            IDDRE1 #(
                .DDR_CLK_EDGE   ("SAME_EDGE_PIPELINED"),
                .IS_CB_INVERTED (1'b0),          
                .IS_C_INVERTED  (1'b0)           
            ) IDDRE1_inst (
                .Q1 (user_data_b[2*i]),   
                .Q2 (user_data_b[2*i+1]), 
                .C  (user_clk), 
                .CB (1'b0), 
                .D  (data_b_bit[i]), 
                .R  (!rst_n)
            );
        end
    endgenerate

    // 4. 时钟转发输出
    wire clk_out_ddr;

    ODDRE1 #(
        .IS_C_INVERTED  (1'b0),       
        .IS_D1_INVERTED (1'b0),     
        .IS_D2_INVERTED (1'b0),     
        .SIM_DEVICE     ("ULTRASCALE_PLUS"), 
        .SRVAL          (1'b0)               
    ) ODDRE1_inst (
        .Q  (clk_out_ddr), 
        .C  (clk), 
        .D1 (1'b1),       
        .D2 (1'b0),        
        .SR (1'b0)         
    );

    OBUFDS #(
        .IOSTANDARD ("DEFAULT"), 
        .SLEW       ("SLOW")           
    ) OBUFDS_inst (
        .O  (adc_ddr_clkinp),     
        .OB (adc_ddr_clkinm),    
        .I  (clk_out_ddr)       
    );

endmodule