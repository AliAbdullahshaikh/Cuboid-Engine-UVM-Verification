// ==========================================
// Sequence Item
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_seq_item extends uvm_sequence_item;
    rand bit [15:0] length;
    rand bit [15:0] width;
    rand bit [15:0] height;

    // Driver-side idle cycles inserted BEFORE each input beat (not seen by the DUT/scoreboard)
    rand bit [3:0]  gap_l;
    rand bit [3:0]  gap_w;
    rand bit [3:0]  gap_h;

    // Expected Values
    bit [31:0] exp_area;
    bit [63:0] exp_vol;
    bit [31:0] exp_perim;

    // Actual Values from DUT
    bit [31:0] act_area;
    bit [63:0] act_vol;
    bit [31:0] act_perim;

    // Dimension distribution.  Corners 0 / 65535 each get weight 2.
    // ':/' divides the weight over the whole range ( ':=' would give EVERY value the weight).
    // Dominant "normal" region is 1..1000 (weight 16 of 28); 1001..65534 is kept so that
    // the 4096..65534 coverage bin and area overflow are reachable.
    constraint c_dim {
        length dist { 16'd0 := 2, 16'd65535 := 2, [16'd1    : 16'd255]   :/ 8,
                      [16'd256 : 16'd1000]  :/ 8, [16'd1001 : 16'd4095]  :/ 3,
                      [16'd4096: 16'd65534] :/ 5 };
        width  dist { 16'd0 := 2, 16'd65535 := 2, [16'd1    : 16'd255]   :/ 8,
                      [16'd256 : 16'd1000]  :/ 8, [16'd1001 : 16'd4095]  :/ 3,
                      [16'd4096: 16'd65534] :/ 5 };
        height dist { 16'd0 := 2, 16'd65535 := 2, [16'd1    : 16'd255]   :/ 8,
                      [16'd256 : 16'd1000]  :/ 8, [16'd1001 : 16'd4095]  :/ 3,
                      [16'd4096: 16'd65534] :/ 5 };
    }

    // Input idle gaps: mostly back-to-back, sometimes short, occasionally long
    constraint c_gap {
        gap_l dist { 0 :/ 6, [1:3] :/ 3, [4:8] :/ 1 };
        gap_w dist { 0 :/ 6, [1:3] :/ 3, [4:8] :/ 1 };
        gap_h dist { 0 :/ 6, [1:3] :/ 3, [4:8] :/ 1 };
    }

    `uvm_object_utils_begin(cuboid_seq_item)
        `uvm_field_int(length, UVM_ALL_ON)
        `uvm_field_int(width, UVM_ALL_ON)
        `uvm_field_int(height, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "cuboid_seq_item");
        super.new(name);
    endfunction

    function string convert2string();
        return $sformatf("L=%0d W=%0d H=%0d", length, width, height);
    endfunction
endclass
