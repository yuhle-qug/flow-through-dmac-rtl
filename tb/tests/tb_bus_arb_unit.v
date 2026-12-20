`timescale 1ns/1ps
module tb_bus_arb_unit;
    reg clk=0, rst_n=0, start, mode, traffic, manual, ack, abort_task;
    always #5 clk = ~clk;
    initial #50000 $fatal(1,"watchdog");

    wire cpu_req, cpu_grant, cpu_rd_n, cpu_wr_n, cpu_ready;
    wire [7:0] cpu_addr, cpu_wdata, cpu_rdata;
    wire [31:0] stat_done_reqs, stat_bus_stall_cycles, stat_max_req_latency;
    wire hreq, dma_hlda, grant, active, dack, timeout, dma_ready;
    wire ram_rd_n, ram_wr_n;
    wire [7:0] ram_addr, ram_wdata, dma_rdata;
    reg [7:0] mem [0:255];
    wire [7:0] ram_rdata = mem[ram_addr];
    integer delay_cycles, waited, writes;
    wire ram_valid = !ram_rd_n || !ram_wr_n;
    wire ram_ready = ram_valid && waited == delay_cycles;

    // Single-port RAM stub with a programmable number of wait edges.
    always @(posedge clk) begin
        if (!rst_n) begin
            waited <= 0;
            writes <= 0;
        end else begin
            if (!ram_valid || ram_ready) waited <= 0;
            else waited <= waited + 1;
            if (ram_ready && !ram_wr_n) begin
                mem[ram_addr] <= ram_wdata;
                writes <= writes + 1;
            end
            if ((cpu_grant && dma_hlda) || (cpu_ready && dma_ready) ||
                (grant !== dack) || (!ram_rd_n && !ram_wr_n))
                $fatal(1,"bus conflict");
        end
    end

    // Stand-in for M4: read then write, advance only on commit.
    reg writing;
    reg [7:0] data;
    wire transfer = grant && !manual;
    wire [7:0] dma_addr = (writing ? 8'h40 : 8'h10) + writes;
    wire commit = transfer && writing && dma_ready;
    always @(posedge clk)
        if (!rst_n) writing <= 0;
        else if (transfer && dma_ready) begin
            if (!writing) data <= dma_rdata;
            writing <= !writing;
        end

    dma_bus_interface dut(
        .clk(clk), .rst_n(rst_n), .dreq(1'b1), .hlda(manual ? ack : dma_hlda),
        .hreq(hreq), .dack(dack), .task_start_pulse(start), .cfg_mode(mode),
        .word_done_pulse(commit && writes < 7), .core_done_pulse(commit && writes == 7),
        .core_abort_pulse(abort_task), .task_active(active),
        .bus_granted(grant), .bus_timeout_pulse(timeout));
    cpu_bus_master cpu(.enable_traffic(traffic), .req_gap_cycles(4'd0),
                       .safe_base_addr(8'hf0), .*);
    bus_arbiter arb(.dma_hreq(hreq && !manual), .dma_bus_oe(transfer),
                    .dma_rd_n(!transfer || writing), .dma_wr_n(!transfer || !writing),
                    .dma_wdata(data), .*);

    task init_case(input steal, input isolated, input integer stalls);
        begin
            @(negedge clk);
            rst_n=0; mode=steal; manual=isolated; delay_cycles=stalls;
            abort_task=0; ack=0; start=0; traffic=!isolated;
            repeat(2) @(negedge clk);
            rst_n=1;
            @(negedge clk);
            start=1;
            @(negedge clk);
            start=0;
            while (!hreq) @(negedge clk);
        end
    endtask

    task boundary(input integer grant_edge);
        begin
            init_case(0,1,0);
            repeat(grant_edge == 0 ? 63 : grant_edge-1) begin
                @(negedge clk);
                if (!hreq || timeout || grant) $fatal(1,"early timeout/grant");
            end
            ack = grant_edge != 0;
            @(negedge clk);
            if (ack) begin
                if (!grant || timeout) $fatal(1,"late grant rejected");
                abort_task=1;
                @(negedge clk);
                if (active || hreq || grant) $fatal(1,"abort");
                abort_task=0;
                start=1;
                @(negedge clk);
                start=0;
                repeat(3) begin
                    @(negedge clk);
                    if (!active || hreq || grant) $fatal(1,"stale grant");
                end
                ack=0;
                @(negedge clk);
                if (!hreq || grant) $fatal(1,"lost restart");
            end else begin
                if (!timeout || hreq || active || writes) $fatal(1,"timeout");
                @(negedge clk);
                if (timeout) $fatal(1,"timeout pulse width");
            end
        end
    endtask

    integer burst_latency;
    task contention(input steal, input integer stalls);
        integer i, last_cpu;
        begin
            init_case(steal,0,stalls);
            for (i=0;i<8;i=i+1) begin
                mem[16+i]=8'ha0+i;
                mem[64+i]=0;
            end
            for (i=0;i<8;i=i+1) begin
                while (!grant) begin
                    if (!active || timeout) $fatal(1,"lost task");
                    @(negedge clk);
                end
                if (i && ((stat_done_reqs > last_cpu) != steal))
                    $fatal(1,"CPU service at word %0d",i);
                last_cpu=stat_done_reqs;
                repeat(2*(stalls+1)) @(negedge clk);
                if (writes != i+1 || mem[64+i] !== 8'ha0+i)
                    $fatal(1,"copy mismatch %0d",i);
                if (i<7 && (grant == steal || !active)) $fatal(1,"yield");
            end
            if (active || hreq) $fatal(1,"release");
            repeat(4+stalls) @(negedge clk);
            if (!steal) burst_latency=stat_max_req_latency;
            else if (stat_max_req_latency >= burst_latency) $fatal(1,"latency");
            $display("mode=%0d max_latency=%0d stalls=%0d",steal,
                     stat_max_req_latency,stat_bus_stall_cycles);
        end
    endtask

    initial begin
        init_case(0,0,5);
        while (!stat_done_reqs) begin
            if (grant || dma_hlda || !cpu_grant) $fatal(1,"preemption");
            @(negedge clk);
        end
        repeat(2) @(negedge clk);
        if (!grant) $fatal(1,"missing grant");
        $display("T12 PASS");
        boundary(63);
        boundary(64);
        boundary(0); // No grant through edge 64
        $display("T13 PASS (interface only)");
        contention(0,0);
        contention(1,0);
        contention(0,3);
        contention(1,3);
        $display("T19 PASS");
        $finish;
    end
endmodule
