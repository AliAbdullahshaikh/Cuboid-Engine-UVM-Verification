// ==========================================
// Agent  (ACTIVE or PASSIVE, selected through is_active)
//   ACTIVE : driver + sequencer + monitor
//   PASSIVE: monitor only (nothing is driven by this agent)
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_agent extends uvm_agent;
    `uvm_component_utils(cuboid_agent)

    cuboid_driver    drv;    // null when passive
    cuboid_sequencer seqr;   // null when passive (FIX: now the factory-created cuboid_sequencer)
    cuboid_monitor   mon;    // always present

    // Agent-level analysis port so the env never reaches into agt.mon
    uvm_analysis_port #(cuboid_seq_item) ap;

    function new(string name = "cuboid_agent", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);   // uvm_agent reads "is_active" from config_db here
        ap  = new("ap", this);
        mon = cuboid_monitor::type_id::create("mon", this);

        if(get_is_active() == UVM_ACTIVE) begin
            drv  = cuboid_driver::type_id::create("drv", this);
            seqr = cuboid_sequencer::type_id::create("seqr", this);
            `uvm_info("AGT", "Agent is ACTIVE", UVM_LOW)
        end
        else begin
            `uvm_info("AGT", "Agent is PASSIVE (monitor only)", UVM_LOW)
        end
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        mon.ap.connect(ap);
        if(get_is_active() == UVM_ACTIVE)
            drv.seq_item_port.connect(seqr.seq_item_export);
    endfunction
endclass
