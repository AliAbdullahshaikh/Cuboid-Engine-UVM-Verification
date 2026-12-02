// ==========================================
// Scoreboard: reference model + functional coverage
//   area  = (2*(LW+WH+HL)) mod 2^32   (DUT area_out is 32 bits and wraps - see spec 2.2)
//   vol   = L*W*H                     (64 bit)
//   perim = 4*(L+W+H)                 (32 bit)
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(cuboid_scoreboard)
    uvm_analysis_imp #(cuboid_seq_item, cuboid_scoreboard) imp;

    cuboid_seq_item curr_item;     // declared before the covergroup that uses it
    bit             area_ovf;      // true area did not fit in 32 bits for the current item
    int unsigned    num_checked, num_pass, num_fail, num_area_ovf;

    covergroup cg_cuboid;
        option.per_instance = 1;
        cp_L: coverpoint curr_item.length {
            bins b_zero = {0};  bins b_1_255 = {[1:255]};  bins b_256_4095 = {[256:4095]};
            bins b_4096_65534 = {[4096:65534]};  bins b_max = {65535};
        }
        cp_W: coverpoint curr_item.width {
            bins b_zero = {0};  bins b_1_255 = {[1:255]};  bins b_256_4095 = {[256:4095]};
            bins b_4096_65534 = {[4096:65534]};  bins b_max = {65535};
        }
        cp_H: coverpoint curr_item.height {
            bins b_zero = {0};  bins b_1_255 = {[1:255]};  bins b_256_4095 = {[256:4095]};
            bins b_4096_65534 = {[4096:65534]};  bins b_max = {65535};
        }
        // 5 x 5 x 5 = 125 combinations
        cx_LWH: cross cp_L, cp_W, cp_H;
        // wrap (overflow) of the 32-bit area result was exercised / not exercised
        cp_area_ovf: coverpoint area_ovf { bins no_overflow = {0}; bins overflow = {1}; }
    endgroup

    function new(string name = "cuboid_scoreboard", uvm_component parent);
        super.new(name, parent);
        imp = new("imp", this);
        cg_cuboid = new();
    endfunction

    function void write(cuboid_seq_item item);
        bit [31:0] exp_area, exp_perim;
        bit [63:0] exp_vol, area_full;
        bit        ok = 1;

        curr_item = item;

        // 1. Reference model (locals - the monitor's item is left untouched)
        area_full = 64'd2 * ( (64'(item.length) * item.width)  +
                              (64'(item.width)  * item.height) +
                              (64'(item.height) * item.length) );
        exp_area  = area_full[31:0];
        area_ovf  = (area_full[63:32] != 0);
        if(area_ovf) num_area_ovf++;
        exp_vol   = 64'(item.length) * item.width * item.height;
        exp_perim = 32'd4 * (32'(item.length) + item.width + item.height);

        // 2. Compare
        if(item.act_area !== exp_area) begin
            ok = 0;
            `uvm_error("SCB", $sformatf("Area Mismatch! %s Exp: %0d, Act: %0d",
                       item.convert2string(), exp_area, item.act_area))
        end
        if(item.act_vol !== exp_vol) begin
            ok = 0;
            `uvm_error("SCB", $sformatf("Volume Mismatch! %s Exp: %0d, Act: %0d",
                       item.convert2string(), exp_vol, item.act_vol))
        end
        if(item.act_perim !== exp_perim) begin
            ok = 0;
            `uvm_error("SCB", $sformatf("Perim Mismatch! %s Exp: %0d, Act: %0d",
                       item.convert2string(), exp_perim, item.act_perim))
        end

        num_checked++;
        if(ok) begin
            num_pass++;
            `uvm_info("SCB", $sformatf("PASS: %s", item.convert2string()), UVM_HIGH)
        end
        else num_fail++;

        // 3. Sample coverage
        cg_cuboid.sample();
    endfunction

    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if(num_checked == 0)
            `uvm_error("SCB", "No transactions were checked - monitor/DUT produced nothing")
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("SCB", $sformatf("Checked=%0d Pass=%0d Fail=%0d AreaWrapped=%0d Functional coverage=%0.2f%%",
                  num_checked, num_pass, num_fail, num_area_ovf, cg_cuboid.get_inst_coverage()), UVM_NONE)
    endfunction
endclass
