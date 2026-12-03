// ==========================================
// Sequencer
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_sequencer extends uvm_sequencer #(cuboid_seq_item);
    `uvm_component_utils(cuboid_sequencer)

    // Constructor
    function new(string name = "cuboid_sequencer", uvm_component parent);
        super.new(name, parent);
    endfunction

endclass
