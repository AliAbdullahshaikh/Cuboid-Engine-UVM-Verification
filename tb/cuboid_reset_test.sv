// ==========================================
// Reset test: asynchronous reset in the middle of a transaction
//   A: 20 normal transactions
//   B: 3 x (6 transactions with a reset pulse injected)
//        k=0 : after the 2nd input beat (mid-input)
//        k=1 : while the result is pending (out_valid high)
//        k=2 : while the DUT is calculating
//      The item in flight when reset hits is dropped by the driver; the monitor flushes
//      what the DUT forgot; no uvm_error / assertion may fire.
//   C: 20 normal transactions - all must be checked correctly (DUT recovered)
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_reset_test extends cuboid_test;
    `uvm_component_utils(cuboid_reset_test)

    function new(string name = "cuboid_reset_test", uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual task run_stimulus();
        // A
        run_random_seq(20);
        wait_for_scoreboard();

        // B
        for(int k = 0; k < 3; k++) begin
            cuboid_seq s = cuboid_seq::type_id::create($sformatf("rseq_b%0d", k));
            s.num_trans = 6;
            fork
                s.start(env.agt.seqr);
                reset_pulse(k);
            join
            wait_idle();
        end

        // C
        exp_txn = env.scb.num_checked;
        run_random_seq(20);
    endtask

    task reset_pulse(int kind);
        case(kind)
            0: repeat(2) begin
                   do @(posedge vif.clk); while(!(vif.in_valid === 1'b1 && vif.in_ready === 1'b1));
               end
            1: begin
                   do @(posedge vif.clk); while(vif.out_valid !== 1'b1);
               end
            default: begin
                   do @(posedge vif.clk); while(!(vif.in_ready === 1'b0 && vif.out_valid === 1'b0));
               end
        endcase
        repeat($urandom_range(1, 0)) @(posedge vif.clk);
        `uvm_info("TEST", $sformatf("Asserting reset (scenario %0d)", kind), UVM_LOW)
        vif.rst_n <= 1'b0;
        repeat($urandom_range(5, 2)) @(posedge vif.clk);
        vif.rst_n <= 1'b1;
    endtask

    task wait_idle();
        repeat(3) @(posedge vif.clk);
        while(!(vif.in_ready === 1'b1 && vif.out_valid === 1'b0 && vif.rst_n === 1'b1)) @(posedge vif.clk);
        repeat(5) @(posedge vif.clk);
    endtask
endclass
