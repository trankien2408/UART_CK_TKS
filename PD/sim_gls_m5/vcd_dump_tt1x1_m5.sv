module vcd_dump;
  initial begin
    $dumpfile("hd_c2_tt1x1_m5.vcd");
    $dumpvars(0, tb_spi2apb_uart.dut);
  end
endmodule
