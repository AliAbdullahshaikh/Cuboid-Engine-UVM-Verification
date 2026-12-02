`timescale 1ns / 1ps
import uvm_pkg::*;
`include "uvm_macros.svh"
// ==========================================
// Interface Definition (+ protocol assertions)
// ==========================================
interface cuboid_interface(input logic clk);
    logic        rst_n;

    // Input Stream
    logic [15:0] in_data;
    logic        in_valid;
    logic        in_ready;

    // Output Stream
    logic [31:0] area_out;
    logic [63:0] vol_out;
    logic [31:0] perim_out;
    logic        out_valid;
    logic        out_ready;

    // ------------------------------------------------------------------
    // Protocol assertions (checked in active AND passive mode)
    // ------------------------------------------------------------------
    // Source rule: valid and data must be held until the beat is accepted
    a_in_hold: assert property (@(posedge clk) disable iff (rst_n !== 1'b1)
        (in_valid && !in_ready) |=> (in_valid && $stable(in_data)))
        else begin `uvm_error("SVA", "in_valid/in_data changed before in_ready accepted the beat") end

    // DUT rule: output must be held while the sink is not ready
    a_out_hold: assert property (@(posedge clk) disable iff (rst_n !== 1'b1)
        (out_valid && !out_ready) |=> (out_valid && $stable(area_out) && $stable(vol_out) && $stable(perim_out)))
        else begin `uvm_error("SVA", "Output dropped/changed while out_valid && !out_ready") end

    // DUT rule: no new input is accepted while a result is pending
    a_busy_blocks_in: assert property (@(posedge clk) disable iff (rst_n !== 1'b1)
        out_valid |-> !in_ready)
        else begin `uvm_error("SVA", "in_ready high while out_valid is high") end

    // No X on control outputs, and no X on data while out_valid
    a_no_x_ctrl: assert property (@(posedge clk) disable iff (rst_n !== 1'b1)
        !$isunknown({in_ready, out_valid}))
        else begin `uvm_error("SVA", "X/Z on in_ready or out_valid") end

    a_no_x_data: assert property (@(posedge clk) disable iff (rst_n !== 1'b1)
        out_valid |-> !$isunknown({area_out, vol_out, perim_out}))
        else begin `uvm_error("SVA", "X/Z on result data while out_valid") end

    // Reset state: idle, ready for input, no output pending
    a_reset_state: assert property (@(posedge clk)
        (rst_n === 1'b0) |=> (in_ready === 1'b1 && out_valid === 1'b0))
        else begin `uvm_error("SVA", "DUT not idle (in_ready=1, out_valid=0) after reset") end

    // Cover points for the protocol corners
    c_in_hs:    cover property (@(posedge clk) disable iff (rst_n !== 1'b1) in_valid && in_ready);
    c_out_hs:   cover property (@(posedge clk) disable iff (rst_n !== 1'b1) out_valid && out_ready);
    c_out_stall3: cover property (@(posedge clk) disable iff (rst_n !== 1'b1) (out_valid && !out_ready) [*3]);
endinterface
