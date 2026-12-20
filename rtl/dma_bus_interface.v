`timescale 1ns/1ps
module dma_bus_interface #(
    parameter TIMEOUT_CYCLES = 64
) (
    input  wire clk,
    input  wire rst_n,


    input  wire dreq,
    input  wire hlda,
    output wire hreq,
    output wire dack,


    input  wire task_start_pulse,
    input  wire cfg_mode,
    input  wire word_done_pulse,
    input  wire core_done_pulse,
    input  wire core_abort_pulse,

    output wire task_active,
    output wire bus_granted,
    output wire bus_timeout_pulse
);

    localparam IDLE=0, WAIT_DREQ=1, REQUEST=2, GRANTED=3, YIELD_BUS=4, FINISH=5;
    localparam CW = TIMEOUT_CYCLES > 1 ? $clog2(TIMEOUT_CYCLES) : 1;
    reg [2:0] state;
    reg [CW-1:0] waited;
    reg timeout, steal;

    assign task_active = state != IDLE && state != FINISH;
    assign hreq = state == REQUEST || state == GRANTED;
    assign bus_granted = state == GRANTED && hlda;
    assign dack = bus_granted;
    assign bus_timeout_pulse = timeout;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            waited <= 0;
            timeout <= 0;
            steal <= 0;
        end else begin
            timeout <= 0;
            case (state)
                IDLE: if (task_start_pulse) begin
                    steal <= cfg_mode;
                    state <= WAIT_DREQ;
                end
                WAIT_DREQ: if (dreq && !hlda) begin
                    waited <= 0;
                    state <= REQUEST;
                end
                REQUEST: begin
                    // A grant on the last allowed edge still succeeds.
                    if (hlda) begin
                        state <= GRANTED;
                        waited <= 0;
                    end else if (waited == TIMEOUT_CYCLES-1) begin
                        timeout <= 1;
                        waited <= 0;
                        state <= IDLE;
                    end else waited <= waited + 1'b1;
                end
                GRANTED: begin
                    if (core_abort_pulse || core_done_pulse)
                        state <= FINISH;
                    else if (steal && word_done_pulse)
                        state <= YIELD_BUS;
                end
                YIELD_BUS: if (!hlda) state <= WAIT_DREQ;
                FINISH: begin
                    // BUSY may already be clear while the previous grant drains.
                    // WAIT_DREQ still requires a low HLDA before requesting.
                    if (task_start_pulse) begin
                        steal <= cfg_mode;
                        state <= WAIT_DREQ;
                    end else if (!hlda) state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
