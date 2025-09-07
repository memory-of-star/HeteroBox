module clock_control (
		input  wire  inclk,       //       inclk.clk
		output wire  clock_div1x, // clock_div1x.clk
		output wire  clock_div2x  // clock_div2x.clk
	);

    assign clock_div1x = inclk;

    assign clock_div2x = clock_div2x_reg;

    logic clock_div2x_reg;

    always_ff @(posedge inclk) begin
        clock_div2x_reg <= ~clock_div2x_reg;
    end

endmodule