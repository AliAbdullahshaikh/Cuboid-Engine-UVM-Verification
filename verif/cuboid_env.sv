// ==========================================
// Env
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_env extends uvm_env;
    `uvm_component_utils(cuboid_env)
    cuboid_agent      agt;
    cuboid_scoreboard scb;
    cuboid_sink       sink;   // out_ready (back-pressure) generator - independent of the agent

    function new(string name = "cuboid_env", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agt  = cuboid_agent::type_id::create("agt", this);
        scb  = cuboid_scoreboard::type_id::create("scb", this);
        sink = cuboid_sink::type_id::create("sink", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        agt.ap.connect(scb.imp);
    endfunction
endclass
