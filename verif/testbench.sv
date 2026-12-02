`timescale 1ns / 1ps

import uvm_pkg::*;
`include "uvm_macros.svh"

//--------------------------------------------------------
//Include Files   (compile cuboid_engine.v together with this file)
//--------------------------------------------------------
`include "cuboid_interface.sv"
`include "cuboid_seq_item.sv"
`include "cuboid_seq.sv"
`include "cuboid_sequencer.sv"
`include "cuboid_driver.sv"
`include "cuboid_monitor.sv"
`include "cuboid_agent.sv"
`include "cuboid_sink.sv"
`include "cuboid_scoreboard.sv"
`include "cuboid_env.sv"
`include "cuboid_test.sv"
`include "cuboid_passive_test.sv"
`include "cuboid_reset_test.sv"

// ==========================================
// Top Module
// ==========================================
module top;
    logic clk = 0;
    always #5 clk = ~clk;

    cuboid_interface intf(clk);

    cuboid_engine dut (
        .clk(intf.clk),
        .rst_n(intf.rst_n),
        .in_data(intf.in_data),
        .in_valid(intf.in_valid),
        .in_ready(intf.in_ready),
        .area_out(intf.area_out),
        .vol_out(intf.vol_out),
        .perim_out(intf.perim_out),
        .out_valid(intf.out_valid),
        .out_ready(intf.out_ready)
    );

    initial begin
        uvm_config_db#(virtual cuboid_interface)::set(null, "*", "vif", intf);
        // Tests: cuboid_base_test | cuboid_corner_test | cuboid_backpressure_test |
        //        cuboid_passive_test | cuboid_reset_test   (select with +UVM_TESTNAME=<name>)
        run_test("cuboid_base_test");
    end

    initial begin
        intf.rst_n     = 0;
        intf.in_valid  = 0;
        intf.in_data   = 0;
        intf.out_ready = 1;
        #20;
        intf.rst_n     = 1;
    end

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, top);
    end
endmodule
