// ==========================================
// Passive-agent test
//   The agent only runs its monitor. Stimulus comes from "elsewhere" - a pin-level source
//   inside the test that stands in for an upstream block / another agent.
//   out_ready still comes from the env's sink.
//   Run with:  +UVM_TESTNAME=cuboid_passive_test
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_passive_test extends cuboid_test;
    `uvm_component_utils(cuboid_passive_test)

    bit [15:0] cv[5] = '{16'd0, 16'd100, 16'd1000, 16'd20000, 16'd65535};

    function new(string name = "cuboid_passive_test", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        // Must be set BEFORE the agent is built
        uvm_config_db#(uvm_active_passive_enum)::set(this, "env.agt", "is_active", UVM_PASSIVE);
        super.build_phase(phase);
    endfunction

    function void start_of_simulation_phase(uvm_phase phase);
        super.start_of_simulation_phase(phase);
        if(env.agt.get_is_active() != UVM_PASSIVE || env.agt.drv != null || env.agt.seqr != null)
            `uvm_error("TEST", "Agent is expected to be PASSIVE (no driver / sequencer)")
    endfunction

    task drive_beat(bit [15:0] data, int unsigned gap);
        if(gap != 0) begin
            vif.in_valid <= 1'b0;
            repeat(gap) @(posedge vif.clk);
        end
        vif.in_valid <= 1'b1;
        vif.in_data  <= data;
        do @(posedge vif.clk); while(vif.in_ready !== 1'b1);
    endtask

    virtual task run_stimulus();
        cuboid_seq_item it = cuboid_seq_item::type_id::create("it");

        exp_txn += 125 + num_rand;
        vif.in_valid <= 1'b0;
        vif.in_data  <= '0;
        wait(vif.rst_n === 1'b1);
        @(posedge vif.clk);

        for(int i = 0; i < 125 + num_rand; i++) begin
            if(i < 125) begin   // directed corners first
                if(!it.randomize() with { length == local::cv[local::i/25];
                                          width  == local::cv[(local::i/5)%5];
                                          height == local::cv[local::i%5]; }) begin
                    `uvm_error("TEST", "Corner randomization failed")
                end
            end
            else begin
                if(!it.randomize()) begin
                    `uvm_error("TEST", "Randomization failed")
                end
            end
            drive_beat(it.length, it.gap_l);
            drive_beat(it.width,  it.gap_w);
            drive_beat(it.height, it.gap_h);
        end
        vif.in_valid <= 1'b0;
    endtask
endclass
