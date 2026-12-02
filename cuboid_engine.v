`timescale 1ns / 1ps
// =============================================================================
// cuboid_engine
//   Reads three 16-bit words (L, W, H) over a valid/ready stream, then returns
//   area, volume and perimeter over a second valid/ready stream.
//
//   area_out  = (2*(L*W + W*H + H*L)) mod 2^32   <-- 32-bit port: result WRAPS
//   vol_out   = L*W*H                            (max 65535^3 < 2^48, fits 64 bits)
//   perim_out = 4*(L+W+H)                        (max 786420, fits 32 bits)
//
//   One transaction in flight at a time: in_ready is low from the moment H is
//   accepted until the result has been popped (out_valid && out_ready).
//   rst_n is an active-low ASYNCHRONOUS reset; its release is assumed to be
//   synchronous to clk by the integrator.
// =============================================================================
module cuboid_engine (
    input  wire        clk,
    input  wire        rst_n,

    // Input stream
    input  wire [15:0] in_data,
    input  wire        in_valid,
    output reg         in_ready,

    // Output stream
    output reg  [31:0] area_out,
    output reg  [63:0] vol_out,
    output reg  [31:0] perim_out,
    output reg         out_valid,
    input  wire        out_ready
);

    localparam [2:0] GET_L  = 3'd0;   // (was IDLE; the unused GET_L state was removed)
    localparam [2:0] GET_W  = 3'd1;
    localparam [2:0] GET_H  = 3'd2;
    localparam [2:0] CALC   = 3'd3;
    localparam [2:0] OUTPUT = 3'd4;

    reg [2:0]  state;
    reg [15:0] L, W, H;
    reg [31:0] calc_area;
    reg [63:0] calc_vol;
    reg [31:0] calc_perim;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= GET_L;
            in_ready   <= 1'b1;
            out_valid  <= 1'b0;
            L <= 16'd0; W <= 16'd0; H <= 16'd0;
            calc_area  <= 32'd0;      // now reset (were X until first calculation)
            calc_vol   <= 64'd0;
            calc_perim <= 32'd0;
            area_out   <= 32'd0;
            vol_out    <= 64'd0;
            perim_out  <= 32'd0;
        end else begin
            case (state)
                GET_L: begin
                    in_ready  <= 1'b1;
                    out_valid <= 1'b0;
                    if (in_valid && in_ready) begin
                        L     <= in_data;
                        state <= GET_W;
                    end
                end
                GET_W: begin
                    if (in_valid && in_ready) begin
                        W     <= in_data;
                        state <= GET_H;
                    end
                end
                GET_H: begin
                    if (in_valid && in_ready) begin
                        H        <= in_data;
                        in_ready <= 1'b0;
                        state    <= CALC;
                    end
                end
                CALC: begin
                    // Explicit widths: area/perimeter in 32 bits (area wraps mod 2^32), volume in 64 bits
                    calc_area  <= 32'd2 * ( ({16'd0, L} * {16'd0, W}) +
                                            ({16'd0, W} * {16'd0, H}) +
                                            ({16'd0, H} * {16'd0, L}) );
                    calc_vol   <= {48'd0, L} * {48'd0, W} * {48'd0, H};
                    calc_perim <= 32'd4 * ({16'd0, L} + {16'd0, W} + {16'd0, H});
                    state      <= OUTPUT;
                end
                OUTPUT: begin
                    out_valid <= 1'b1;
                    area_out  <= calc_area;
                    vol_out   <= calc_vol;
                    perim_out <= calc_perim;
                    if (out_valid && out_ready) begin
                        out_valid <= 1'b0;
                        in_ready  <= 1'b1;     // ready for next transaction
                        state     <= GET_L;
                    end
                end
                default: begin   // unreachable; safe recovery (coverage waiver W1 in the spec)
                    state     <= GET_L;
                    in_ready  <= 1'b1;
                    out_valid <= 1'b0;
                end
            endcase
        end
    end
endmodule
