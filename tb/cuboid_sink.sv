// ==========================================
// Sink: drives out_ready (downstream back-pressure).
//   Independent of the agent, so it works with ACTIVE and PASSIVE agents.
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"

typedef enum {SINK_ALWAYS_READY, SINK_RANDOM, SINK_BURST} cuboid_sink_mode_e;

class cuboid_sink extends uvm_component;
    `uvm_component_utils(cuboid_sink)
    virtual cuboid_interface vif;

    cuboid_sink_mode_e mode      = SINK_RANDOM;
    int unsigned       ready_pct = 50;   // SINK_RANDOM: probability (%) that out_ready is high in a cycle
    int unsigned       stall_min = 8;    // SINK_BURST : out_ready low for stall_min..stall_max cycles,
    int unsigned       stall_max = 150;  //              then high for run_min..run_max cycles
    int unsigned       run_min   = 1;
    int unsigned       run_max   = 4;

    function new(string name = "cuboid_sink", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual cuboid_interface)::get(this, "", "vif", vif))
            `uvm_fatal("SINK", "No virtual interface found")
    endfunction

    task run_phase(uvm_phase phase);
        int unsigned stall_left = 0;
        int unsigned run_left   = 0;
        vif.out_ready <= 1'b1;
        forever begin
            @(posedge vif.clk);
            case(mode)
                SINK_ALWAYS_READY: vif.out_ready <= 1'b1;
                SINK_RANDOM:       vif.out_ready <= ($urandom_range(100, 1) <= ready_pct);
                SINK_BURST: begin
                    if(stall_left == 0 && run_left == 0) begin
                        stall_left = $urandom_range(stall_max, stall_min);
                        run_left   = $urandom_range(run_max, (run_min == 0) ? 1 : run_min);
                    end
                    if(stall_left > 0) begin
                        vif.out_ready <= 1'b0;
                        stall_left--;
                    end
                    else begin
                        vif.out_ready <= 1'b1;
                        run_left--;
                    end
                end
            endcase
        end
    endtask
endclass
