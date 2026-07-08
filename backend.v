/*
* backend.v
    Implements the backend functionality of the chip as described in the problem statement. It receives serial data from the FPGA, configures the gains of the amplifiers based on the received data, and generates the required reset signals for the amplifiers and VCO. The FSM implemented in this module is a Mealy machine since the outputs depend on both the current state and the inputs (specifically, the serial data received from the FPGA).
*/

module backend (
    input i_resetbAll,
    input i_clk,
    input i_sclk,
    input i_sdin,
    input i_vco_clk,

    output reg o_ready,
    output reg o_resetb1,
    output reg [1:0] o_gainA1,
    output reg o_resetb2,
    output reg [2:0] o_gainA2,
    output reg o_resetbvco
);

// FSM for start-up sequence
// S0: reset; resetbAll=0
// S1: start up sequence is initiated, wait for serial data from external controller (FPGA); resetbAll=1; receive the data at sdin sent from the FPGA
// S2: based on the serial data received, set the values of o_gainA1 and o_gainA2
// S3: wait for 2 clock cycles
// S4: set o_resetbvco=1
// S5: wait for 10 clock cycles
// S6: set o_resetb1=1 and o_resetb2=1
// S7: wait for 10 clock cycles
// S8: set o_ready=1

// state assignments
localparam [3:0] S0 = 4'd0;
localparam [3:0] S1 = 4'd1;
localparam [3:0] S2 = 4'd2;
localparam [3:0] S3 = 4'd3;
localparam [3:0] S4 = 4'd4;
localparam [3:0] S5 = 4'd5;
localparam [3:0] S6 = 4'd6;
localparam [3:0] S7 = 4'd7;
localparam [3:0] S8 = 4'd8;

// Internal wire, reg declarations
reg [3:0] current_state;    // holds the current state of the FSM implemented in the backend chip
reg [3:0] next_state;   // holds the next state of the FSM implemented in the backend chip
reg [2:0] received;     // counter to indicate that all the 5 serial data bits have been received from the FPGA
reg [4:0] d;    // stores the serial data received -> d[0] corresponds to d0 in the problem statement, d[1] corresponds to d1 and so on. 
reg [1:0] wait2;    // count variable to wait for 2 clock cycles after setting the gains of the amplifiers (as directed in the problem statement)
reg [3:0] wait10;   // count variable to wait for 10 clock cycles
/* 
‘Wait period of n clock cycles’, as mentioned in the problem statement, was interpreted as having a time interval of n clock periods between the 2 trigger events (eg, between setting resetb1=1 and ready=1). This means there would be (n-1) active clock edges between these 2 events. For example, for a wait period of 10 clock cycles, there would be 9 active clock edges between the 2 trigger events. Hence, in the code, we check for wait10 to be equal to 8 (instead of 9) to determine when to transition to the next state.

In a situation where we wanted to have n active clock edges between the 2 events, the conditions would change to wait2 == 1 and wait10 == 9, respectively.
*/


// Sequential logic for state transitions. State flip-flops with asynchronous reset
always @(posedge i_clk or negedge i_resetbAll) begin
    if (!i_resetbAll) begin
        // reset logic
        current_state <= S0;
    end else begin
        current_state <= next_state;
    end
end


// State transition logic: next_state = f(current_state, in)
// Combinational always block for state transition logic. Given the current state and inputs, what should the next state be?
always @(*) begin
    case (current_state)
        S0: next_state = S1;
        S1: next_state = (received == 3'd5) ? S2: S1;   // if all the 5 bits have been received, we are ready to configure the gains of the amplifiers
        S2: next_state = S3;
        S3: next_state = (wait2 == 2'd0) ? S4: S3;
        S4: next_state = S5;
        S5: next_state = (wait10 == 4'd8) ? S6: S5;
        S6: next_state = S7;
        S7: next_state = (wait10 == 4'd8) ? S8: S7;
        S8: next_state = S8;
        default: next_state = S8;
    endcase
end


// d[4:0] is used to store the 5 bits of serial data received from the FPGA. received is a counter to keep track of how many bits have been received so far. Whenever a bit is received (at the positive edge of sclk), we shift the previously received bits to the right and store the newly received bit at d[4]. In this way, the first bit sent (d0) will end up at d[0], the second bit sent (d1) will end up at d[1] and so on. Once all 5 bits have been received, we can use the values stored in d[4:0] to set the gains of the amplifiers.
always @(posedge i_sclk or negedge i_resetbAll) begin
    if (!i_resetbAll) begin
        received <= 0;
        d <= 5'd0;
    end else begin
        if (current_state == S1) begin
            d[3:0] <= d[4:1];
            d[4] <= i_sdin;
            received <= received + 1;
        end else begin
            received <= received;
        end 
    end
end
// Data in d[4:0] as serial data sdin bits are read in:
// d[4] d[3] d[2] d[1] d[0]; received = 0
// d0   d[4] d[3] d[2] d[1]; received = 1
// d1   d0   d[4] d[3] d[2]; received = 2
// d2   d1   d0   d[4] d[3]; received = 3
// d3   d2   d1   d0   d[4]; received = 4
// d4   d3   d2   d1   d0  ; received = 5


// Clocked always blocks are used to set the output signals as well, to ensure that the outputs change only at the clock edges. This is important to avoid any potential glitches in the outputs, and to ensure that the signals are synchronized with the clock
// If we use combinational always blocks to set the outputs, then in order to retain their previous values (as required by the problem statement), latches will be inferred by the synthesis tool, which are undesirable and can lead to timing issues
// Another drawback of using combinational logic is that there is a possibility that the outputs may change in the middle of a clock cycle (instead of at the clock edge) due to changes in the inputs or due to glitches. This can lead to unpredictable behavior in the circuit

// o_gainA1[1:0] : {d[1], d[0]}
// o_gainA2[2:0] : {d[4], d[3], d[2]} 
always @(posedge i_clk or negedge i_resetbAll) begin
    if(!i_resetbAll) begin
        o_gainA1 <= 2'd0;
        o_gainA2 <= 3'd0;
    end else begin
        if (current_state == S2) begin
            o_gainA1 <= d[1:0];
            o_gainA2 <= d[4:2];
        end else begin
            o_gainA1 <= o_gainA1;
            o_gainA2 <= o_gainA2;
        end
    end
end


// This always block is used to implement the required waiting time of 2 clock cycles after setting the gains of the amplifiers
always @(posedge i_clk or negedge i_resetbAll) begin
    if (!i_resetbAll) begin
        wait2 <= 2'd0;
    end else begin
        if (current_state == S3) begin
            wait2 <= wait2 + 1'b1;
        end else begin
            wait2 <= 2'd0;
        end 
    end
end


// sets o_resetbvco to 1 only after 2 clock cycles (of main_clk or i_clk) have elapsed since the gains of the amplifiers were set. This is done to ensure that the VCO is released from reset only after the gains of the amplifiers have been configured
always @(posedge i_clk or negedge i_resetbAll) begin
    if (!i_resetbAll) begin
        o_resetbvco <= 1'b0;
    end else begin
        if (current_state == S4) begin
            o_resetbvco <= 1'b1;
        end else begin
            o_resetbvco <= o_resetbvco;
        end 
    end
end


// This block implements the wait period of 10 clock cycles after setting o_resetbvco and o_resetb1/o_resetb2 to 1
always @(posedge i_clk or negedge i_resetbAll) begin
    if (!i_resetbAll) begin
        wait10 <= 4'd0;
    end else begin
        if ((current_state == S5) || (current_state == S7)) begin
            wait10 <= wait10 + 1'b1;
        end else begin
            wait10 <= 4'd0;
        end 
    end
end


// sets o_resetb1 and o_resetb2 to 1 only after 10 clock cycles have elapsed since setting o_resetbvco to 1
always @(posedge i_clk or negedge i_resetbAll) begin
    if (!i_resetbAll) begin
        o_resetb1 <= 1'b0;
        o_resetb2 <= 1'b0;
    end else begin
        if (current_state == S6) begin
            o_resetb1 <= 1'b1;
            o_resetb2 <= 1'b1;
        end else begin
            o_resetb1 <= o_resetb1;
            o_resetb2 <= o_resetb2;
        end
    end
end


// sets o_ready to 1 only after 10 clock cycles have elapsed since setting o_resetb1 and o_resetb2 to 1
always @(posedge i_clk or negedge i_resetbAll) begin
    if(!i_resetbAll) begin
        o_ready <= 1'b0;
    end else begin
        if (current_state == S8) begin
            o_ready <= 1'b1;
        end else begin
            o_ready <= o_ready;
        end
    end
end

endmodule