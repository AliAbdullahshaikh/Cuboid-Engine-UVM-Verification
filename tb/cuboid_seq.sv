// ==========================================
// Sequences
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"

// Constrained-random sequence
class cuboid_seq extends uvm_sequence #(cuboid_seq_item);
    `uvm_object_utils(cuboid_seq)

    int unsigned num_trans = 100;

    function new(string name = "cuboid_seq");
        super.new(name);
    endfunction

    task body();
        repeat(num_trans) begin
            req = cuboid_seq_item::type_id::create("req");
            start_item(req);
            if(!req.randomize()) begin
                `uvm_error("SEQ", "Randomization Failed")
            end
            finish_item(req);
        end
    endtask
endclass

// Directed: every (L,W,H) combination of the 5 coverage bins {0, 1-255, 256-4095, 4096-65534, 65535}
// -> 5^3 = 125 transactions, one representative value per bin.
class cuboid_corner_seq extends uvm_sequence #(cuboid_seq_item);
    `uvm_object_utils(cuboid_corner_seq)

    int unsigned num_trans = 125;
    bit [15:0]   cv[5] = '{16'd0, 16'd100, 16'd1000, 16'd20000, 16'd65535};

    function new(string name = "cuboid_corner_seq");
        super.new(name);
    endfunction

    task body();
        for(int i = 0; i < 125; i++) begin
            req = cuboid_seq_item::type_id::create("req");
            start_item(req);
            if(!req.randomize() with { length == local::cv[local::i/25];
                                       width  == local::cv[(local::i/5)%5];
                                       height == local::cv[local::i%5]; }) begin
                `uvm_error("SEQ", "Corner randomization Failed")
            end
            finish_item(req);
        end
    endtask
endclass

// Directed: every non-empty subset of {L,W,H} forced to 0 (others random), 5 repeats each -> 35
class cuboid_zero_seq extends uvm_sequence #(cuboid_seq_item);
    `uvm_object_utils(cuboid_zero_seq)

    int unsigned num_trans = 35;

    function new(string name = "cuboid_zero_seq");
        super.new(name);
    endfunction

    task body();
        bit [2:0] mask;
        for(int m = 1; m < 8; m++) begin
            mask = 3'(m);
            repeat(5) begin
                req = cuboid_seq_item::type_id::create("req");
                start_item(req);
                if(!req.randomize() with { if (local::mask[0]) length == 0;
                                           if (local::mask[1]) width  == 0;
                                           if (local::mask[2]) height == 0; }) begin
                    `uvm_error("SEQ", "Zero randomization Failed")
                end
                finish_item(req);
            end
        end
    endtask
endclass

// Directed: area-overflow region.  All dims >= 30000 guarantees 2*(LW+WH+HL) >= 2^32
// (threshold is 26755), 50 random items + one all-65535 item -> 51.
class cuboid_overflow_seq extends uvm_sequence #(cuboid_seq_item);
    `uvm_object_utils(cuboid_overflow_seq)

    int unsigned num_trans = 51;

    function new(string name = "cuboid_overflow_seq");
        super.new(name);
    endfunction

    task body();
        for(int i = 0; i <= 50; i++) begin
            req = cuboid_seq_item::type_id::create("req");
            start_item(req);
            if(!req.randomize() with { if (local::i == 50) { length == 65535; width == 65535; height == 65535; }
                                       else { length >= 30000; width >= 30000; height >= 30000; } }) begin
                `uvm_error("SEQ", "Overflow randomization Failed")
            end
            finish_item(req);
        end
    endtask
endclass
