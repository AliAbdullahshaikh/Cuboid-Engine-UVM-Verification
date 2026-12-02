// ==========================================
// Monitor (used by BOTH active and passive agents - only observes pins)
//   * input thread  : collects 3 accepted beats -> pushes a pending transaction
//   * output thread : on each output handshake pops the oldest pending transaction,
//                     attaches the DUT results and sends it to the scoreboard
//   * backpressure / input-gap functional coverage
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_monitor extends uvm_monitor;
    `uvm_component_utils(cuboid_monitor)
    virtual cuboid_interface vif;
    uvm_analysis_port #(cuboid_seq_item) ap;

    cuboid_seq_item in_q[$];                 // accepted inputs awaiting a result
    int unsigned num_in_txn, num_out_txn, num_flushed;

    // ---- coverage sampling variables ----
    bit          cov_ready;
    int unsigned cov_stall;
    int unsigned cov_gap;

    // Spec 5: out_ready high vs low while out_valid
    covergroup cg_out_ready;
        option.per_instance = 1;
        cp_out_ready: coverpoint cov_ready { bins ready_high = {1}; bins ready_low = {0}; }
    endgroup

    // Length of the stall (cycles with out_valid && !out_ready) before each output handshake
    covergroup cg_stall;
        option.per_instance = 1;
        cp_stall: coverpoint cov_stall {
            bins no_stall    = {0};
            bins short_stall = {[1:3]};
            bins mid_stall   = {[4:15]};
            bins long_stall  = {[16:$]};
        }
    endgroup

    // Idle cycles between input beats of the same transaction
    covergroup cg_in_gap;
        option.per_instance = 1;
        cp_in_gap: coverpoint cov_gap {
            bins back_to_back = {0};
            bins short_gap    = {[1:3]};
            bins long_gap     = {[4:$]};
        }
    endgroup

    function new(string name = "cuboid_monitor", uvm_component parent);
        super.new(name, parent);
        ap = new("ap", this);
        cg_out_ready = new();
        cg_stall     = new();
        cg_in_gap    = new();
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual cuboid_interface)::get(this, "", "vif", vif))
            `uvm_fatal("MON", "No virtual interface found")
    endfunction

    task run_phase(uvm_phase phase);
        fork
            collect_inputs();
            collect_outputs();
        join
    endtask

    task collect_inputs();
        cuboid_seq_item item;
        int unsigned    beat = 0;
        int unsigned    idle = 0;
        forever begin
            @(posedge vif.clk);
            if(vif.rst_n !== 1'b1) begin          // reset: forget everything in flight
                if(beat != 0) num_flushed++;
                num_flushed += in_q.size();
                in_q.delete();
                beat = 0;
                idle = 0;
                continue;
            end
            if(vif.in_valid === 1'b1 && vif.in_ready === 1'b1) begin
                if(beat == 0) item = cuboid_seq_item::type_id::create("item");
                else begin
                    cov_gap = idle;
                    cg_in_gap.sample();
                end
                idle = 0;
                case(beat)
                    0: item.length = vif.in_data;
                    1: item.width  = vif.in_data;
                    2: item.height = vif.in_data;
                endcase
                beat++;
                if(beat == 3) begin
                    in_q.push_back(item);
                    num_in_txn++;
                    beat = 0;
                end
            end
            else if(beat != 0) idle++;
        end
    endtask

    task collect_outputs();
        cuboid_seq_item item;
        int unsigned    stall = 0;
        forever begin
            @(posedge vif.clk);
            if(vif.rst_n !== 1'b1) begin
                stall = 0;
                continue;
            end
            if(vif.out_valid === 1'b1) begin
                cov_ready = (vif.out_ready === 1'b1);
                cg_out_ready.sample();
                if(vif.out_ready === 1'b1) begin
                    cov_stall = stall;
                    cg_stall.sample();
                    stall = 0;
                    if(in_q.size() == 0) begin
                        `uvm_error("MON", "Output handshake observed with no matching input transaction")
                    end
                    else begin
                        item = in_q.pop_front();
                        item.act_area  = vif.area_out;
                        item.act_vol   = vif.vol_out;
                        item.act_perim = vif.perim_out;
                        num_out_txn++;
                        ap.write(item);
                    end
                end
                else stall++;
            end
        end
    endtask

    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if(in_q.size() != 0)
            `uvm_error("MON", $sformatf("%0d input transaction(s) never produced an output", in_q.size()))
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("MON", $sformatf("In=%0d Out=%0d FlushedByReset=%0d | cov: out_ready=%0.1f%% stall=%0.1f%% in_gap=%0.1f%%",
                  num_in_txn, num_out_txn, num_flushed,
                  cg_out_ready.get_inst_coverage(), cg_stall.get_inst_coverage(), cg_in_gap.get_inst_coverage()), UVM_NONE)
    endfunction
endclass
