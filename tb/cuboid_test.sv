// ==========================================
// Tests (ACTIVE agent)
//   cuboid_test              : common base (configures env, objections, drain); 100 random txns
//   cuboid_base_test         : 600 random transactions, random out_ready (50 %)
//   cuboid_corner_test       : directed corners (125) + zeros (35) + area overflow (51)
//   cuboid_backpressure_test : long out_ready stalls, 200 random transactions
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"

class cuboid_test extends uvm_test;
    `uvm_component_utils(cuboid_test)
    cuboid_env env;
    virtual cuboid_interface vif;

    int unsigned exp_txn  = 0;     // transactions the scoreboard must have checked at the end
    int unsigned num_rand = 100;

    function new(string name = "cuboid_test", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual cuboid_interface)::get(this, "", "vif", vif))
            `uvm_fatal("TEST", "No virtual interface found")
        env = cuboid_env::type_id::create("env", this);
        uvm_top.set_timeout(5ms, 0);   // watchdog
    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
        super.end_of_elaboration_phase(phase);
        configure_sink();
    endfunction

    // Override to change the out_ready behaviour of a test
    virtual function void configure_sink();
        env.sink.mode      = SINK_RANDOM;
        env.sink.ready_pct = 50;
    endfunction

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        run_stimulus();
        wait_for_scoreboard();
        phase.drop_objection(this);
    endtask

    virtual task run_stimulus();
        run_random_seq(num_rand);
    endtask

    task run_random_seq(int unsigned n);
        cuboid_seq s = cuboid_seq::type_id::create("rseq");
        s.num_trans = n;
        exp_txn    += n;
        s.start(env.agt.seqr);
    endtask

    // Wait until every expected transaction has been checked (or time out)
    task wait_for_scoreboard();
        fork
            begin
                fork
                    wait(env.scb.num_checked >= exp_txn);
                    begin
                        repeat(exp_txn * 1000 + 1000) @(posedge vif.clk);
                        `uvm_error("TEST", $sformatf("Timeout: scoreboard checked %0d of %0d transactions",
                                   env.scb.num_checked, exp_txn))
                    end
                join_any
                disable fork;
            end
        join
        repeat(5) @(posedge vif.clk);   // let any stray extra output show up
    endtask
endclass

// ------------------------------------------------------------------
class cuboid_base_test extends cuboid_test;
    `uvm_component_utils(cuboid_base_test)
    function new(string name = "cuboid_base_test", uvm_component parent);
        super.new(name, parent);
        num_rand = 600;
    endfunction
endclass

// ------------------------------------------------------------------
class cuboid_corner_test extends cuboid_test;
    `uvm_component_utils(cuboid_corner_test)
    function new(string name = "cuboid_corner_test", uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual task run_stimulus();
        cuboid_corner_seq   cseq = cuboid_corner_seq::type_id::create("cseq");
        cuboid_zero_seq     zseq = cuboid_zero_seq::type_id::create("zseq");
        cuboid_overflow_seq oseq = cuboid_overflow_seq::type_id::create("oseq");
        exp_txn += cseq.num_trans + zseq.num_trans + oseq.num_trans;
        cseq.start(env.agt.seqr);
        zseq.start(env.agt.seqr);
        oseq.start(env.agt.seqr);
    endtask
endclass

// ------------------------------------------------------------------
class cuboid_backpressure_test extends cuboid_test;
    `uvm_component_utils(cuboid_backpressure_test)
    function new(string name = "cuboid_backpressure_test", uvm_component parent);
        super.new(name, parent);
        num_rand = 200;
    endfunction

    virtual function void configure_sink();
        env.sink.mode      = SINK_BURST;   // out_ready low for 8..150 cycles, high for 1..4
        env.sink.stall_min = 8;
        env.sink.stall_max = 150;
        env.sink.run_min   = 1;
        env.sink.run_max   = 4;
    endfunction
endclass
