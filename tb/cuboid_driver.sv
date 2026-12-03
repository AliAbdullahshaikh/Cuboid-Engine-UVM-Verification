// ==========================================
// Driver (active agent only) - valid/ready source with idle gaps and reset abort
// ==========================================
import uvm_pkg::*;
`include "uvm_macros.svh"
class cuboid_driver extends uvm_driver #(cuboid_seq_item);
    `uvm_component_utils(cuboid_driver)
    virtual cuboid_interface vif;

    function new(string name = "cuboid_driver", uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual cuboid_interface)::get(this, "", "vif", vif))
            `uvm_fatal("DRV", "No virtual interface found")
    endfunction

    task run_phase(uvm_phase phase);
        vif.in_valid <= 1'b0;
        vif.in_data  <= '0;
        forever begin
            hold_while_in_reset();
            seq_item_port.get_next_item(req);
            drive_item_abortable(req);
            seq_item_port.item_done();
        end
    endtask

    task hold_while_in_reset();
        if(vif.rst_n !== 1'b1) begin
            vif.in_valid <= 1'b0;
            wait(vif.rst_n === 1'b1);
            @(posedge vif.clk);
        end
    endtask

    // If reset asserts while an item is in flight, the item is dropped (the DUT forgets it too)
    task drive_item_abortable(cuboid_seq_item item);
        fork
            begin
                fork
                    drive_item(item);
                    wait(vif.rst_n !== 1'b1);
                join_any
                disable fork;
            end
        join
        if(vif.rst_n !== 1'b1) begin
            vif.in_valid <= 1'b0;
            `uvm_info("DRV", $sformatf("Reset during item (%s) - item dropped", item.convert2string()), UVM_MEDIUM)
        end
    endtask

    // One valid/ready beat, optionally preceded by 'gap' idle cycles.
    // Data+valid are held until the clock edge at which in_ready is high.
    task drive_beat(bit [15:0] data, int unsigned gap);
        if(gap != 0) begin
            vif.in_valid <= 1'b0;
            repeat(gap) @(posedge vif.clk);
        end
        vif.in_valid <= 1'b1;
        vif.in_data  <= data;
        do @(posedge vif.clk); while(vif.in_ready !== 1'b1);
    endtask

    task drive_item(cuboid_seq_item item);
        drive_beat(item.length, item.gap_l);
        drive_beat(item.width,  item.gap_w);
        drive_beat(item.height, item.gap_h);
        vif.in_valid <= 1'b0;   // overridden in the same time step if the next item is ready
    endtask
endclass
