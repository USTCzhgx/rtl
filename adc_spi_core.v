`timescale 1ns / 1ps

// Company: SCMI
// Engineer: zgx

//！！！！！！！！！！！为仿真方便将上电后复位时间间隔缩短，上板需要改CNT_1MS恢复！！！！

module adc_spi_core #(
    parameter CLK_FREQ_MHZ = 100, 
    parameter SPI_CLK_MHZ  = 10   
)(
    input               clk,            
    input               rst_n,       

    // Control from adc_spi_cfg
    input               reset_pulse,     // 初始化脉冲（1 clk 宽）
    input               start_pulse,    // 启动一次 SPI 传输
    input  [15:0]       cmd_data,       // SPI 要发送的命令 / 配置数据

    // Status back to adc_spi_cfg
    output              busy,            // SPI 正在工作
    output              done,            // 一次传输完成脉冲
    output reg [7:0]    rx_data,         // SPI 接收到的数据
    output reg          rx_valid,        // rx_data 有效脉冲

    // Physical SPI interface
    output reg          spi_sclk,//10Mhz
    output reg          spi_reset,//min:10ns max:1us
    output reg          spi_mosi,
    input               spi_miso,
    output reg          spi_cs_n
);

reg busy_r;
reg done_r;


//-------------------clk div---------------------------
reg [3:0] cnt;
parameter N = 10;
always @(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        cnt <= 4'b0000;
        spi_sclk <= 1'b0;
    end
    else if (cnt == (N/2-1)) begin
        spi_sclk <= ~spi_sclk;
        cnt <= 4'b0000;
    end
    else
        cnt <= cnt + 1'b1;
end
//-------------------clk div---------------------------


//-------------------reset-----------------------------
localparam CNT_1MS   = CLK_FREQ_MHZ * 0.5; //*1000
localparam CNT_500NS = CLK_FREQ_MHZ * 0.5;  
localparam CNT_200NS = CLK_FREQ_MHZ * 0.2;

localparam RST_IDLE        = 0;
localparam RST_WAIT_PWR    = 1; // t1: 等待电压稳定
localparam RST_ASSERT      = 2; // t2: 拉高 RESET
localparam RST_RECOVERY    = 3; // t3: 拉低 RESET，等待恢复

reg [2:0]  rst_state;
reg [19:0] rst_cnt; // 足够计数到 100,000
reg        reset_busy; // 复位逻辑的忙标志

always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rst_state   <= RST_WAIT_PWR; // 上电默认进入等待状态
            rst_cnt     <= 0;
            spi_reset <= 1'b0;         // 初始为低，等待 t1 后拉高
            reset_busy  <= 1'b1;
        end else begin
            case (rst_state)
                RST_IDLE: begin
                    spi_reset <= 1'b0;
                    reset_busy  <= 1'b0;
                    if (reset_pulse) begin
                        rst_state  <= RST_ASSERT;
                        rst_cnt    <= 0;
                        reset_busy <= 1'b1;
                    end
                end
                RST_WAIT_PWR: begin//1ms
                    spi_reset <= 1'b0; 
                    reset_busy  <= 1'b1;
                    if (rst_cnt < CNT_1MS) begin
                        rst_cnt <= rst_cnt + 1'b1;
                    end else begin
                        // 延时满足，开始发脉冲
                        rst_state <= RST_ASSERT;
                        rst_cnt   <= 0;
                    end
                end
                RST_ASSERT: begin//500ns
                    spi_reset <= 1'b1; // 拉高 RESET
                    reset_busy  <= 1'b1;

                    if (rst_cnt < CNT_500NS) begin
                        rst_cnt <= rst_cnt + 1'b1;
                    end else begin
                        rst_state <= RST_RECOVERY;
                        rst_cnt   <= 0;
                    end
                end
                RST_RECOVERY: begin//200ns
                    spi_reset <= 1'b0; // 拉低 RESET
                    reset_busy  <= 1'b1; // 依然忙，禁止 SPI 操作
                    if (rst_cnt < CNT_200NS) begin
                        rst_cnt <= rst_cnt + 1'b1;
                    end else begin
                        rst_state <= RST_IDLE; // 完成
                        rst_cnt   <= 0;
                    end
                end
                default: rst_state <= RST_IDLE;
            endcase
        end
    end
//-------------------reset-----------------------------


//-------------------spi_r/w_fsm-----------------------------
wire sclk_rise = (cnt == N/2 - 1) && (spi_sclk == 1'b0);
wire sclk_fall = (cnt == N/2 - 1) && (spi_sclk == 1'b1);

localparam S_IDLE      = 3'd0;
localparam S_WAIT_EDGE = 3'd1; // Wait for falling edge to align CS_N
localparam S_TRANS     = 3'd2; // Transmit/Receive bits
localparam S_CS_HOLD   = 3'd3; // Hold CS_N low after last clock for t_SLOADH
localparam S_DONE      = 3'd4; // Pulse done_r signal
reg spi_fsm_busy; 
reg [2:0]  state;
reg [4:0]  bit_cnt;      // Counts 0 to 16
reg [15:0] shift_reg;    // Shift register for MOSI
reg [7:0]  read_byte;    // Temporary storage for MISO
reg [3:0]  hold_cnt;     // Counter for t_SLOADH delay

// 3. FSM Logic
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state        <= S_IDLE;
        spi_cs_n     <= 1'b1;
        spi_mosi     <= 1'b0;
        spi_fsm_busy <= 1'b0;
        done_r         <= 1'b0;
        rx_valid     <= 1'b0;
        rx_data      <= 8'd0;
        bit_cnt      <= 5'd0;
        shift_reg    <= 16'd0;
        hold_cnt     <= 4'd0;
        read_byte    <= 8'd0;
    end else begin
        // Default pulse reset
        done_r     <= 1'b0;
        rx_valid <= 1'b0;

        case (state)
            S_IDLE: begin
                spi_cs_n     <= 1'b1;
                spi_mosi     <= 1'b0;
                spi_fsm_busy <= 1'b0; // Not busy
                
                // Start condition: Start pulse and Reset logic is not busy
                if (start_pulse && !reset_busy) begin
                    state        <= S_WAIT_EDGE;
                    shift_reg    <= cmd_data; // Load command (R/W + Addr + Data)
                    spi_fsm_busy <= 1'b1;     // Mark busy
                end
            end

            S_WAIT_EDGE: begin
                if (sclk_fall) begin
                    spi_cs_n <= 1'b0;           // Drive SEN low
                    spi_mosi <= shift_reg[15];  // Output MSB (R/W bit)
                    bit_cnt  <= 5'd0;
                    state    <= S_TRANS;
                end
            end

            S_TRANS: begin
                // Update on Falling Edge (Shift Out / Latch In)
                if (sclk_fall) begin
                    // 1. 读取数据 (Read Logic)
                    if (cmd_data[15] && bit_cnt >= 8) begin
                        read_byte <= {read_byte[6:0], spi_miso};
                    end

                    if (bit_cnt == 5'd15) begin
                        state    <= S_CS_HOLD;
                        hold_cnt <= 4'd0;
                    end else begin
                        // 没发完则继续移位，发送下一位
                        spi_mosi <= shift_reg[15 - (bit_cnt + 1'b1)];
                        bit_cnt  <= bit_cnt + 1'b1;
                    end
                end
            end

            S_CS_HOLD: begin

                if (hold_cnt == 4'd3) begin 
                    spi_cs_n <= 1'b1; // 拉高 SEN，结束传输
                    state    <= S_DONE;
                end else begin
                    hold_cnt <= hold_cnt + 1'b1;
                end
            end

            S_DONE: begin
                spi_fsm_busy <= 1'b0;
                done_r         <= 1'b1;
                // If it was a read operation, output the data
                if (cmd_data[15]) begin
                    rx_data  <= read_byte;
                    rx_valid <= 1'b1;
                end
                
                state <= S_IDLE;
            end

            default: state <= S_IDLE;
        endcase
    end
end
//-------------------spi_r/w_fsm-----------------------------


always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        busy_r <= 1'b1;
    else
        busy_r <= reset_busy || spi_fsm_busy;
end

assign busy = busy_r;
assign done = done_r;












endmodule
