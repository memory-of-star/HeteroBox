module iopll(
    input logic refclk,
    input logic rst,
    output logic locked,
    output logic outclk_0
  );

  always_ff @(posedge refclk) begin
    if (rst) begin
        outclk_0 <= 0;
        locked <= 0;
    end
    else begin
        outclk_0 <= ~outclk_0;
        locked <= 1;
    end
  end

endmodule