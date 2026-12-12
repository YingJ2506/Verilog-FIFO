`timescale 1ns/1ps

module afifo_tb #(
  parameter DEPTH = 16,
  parameter WIDTH = 8,
  parameter WT_CLK_PERIOD = 10,
  parameter RD_CLK_PERIOD = 14
)();
  logic wt_clk, rd_clk;
  logic wt_rst_n, rd_rst_n;
  logic wt_en, rd_en;
  logic [WIDTH-1:0]din, dout;
  logic full, empty;
  logic overflow, underflow;
  
  logic [31:0] seed = 111;
  logic [WIDTH-1:0] test_data = '0;
  
  int write_count = 0;
  int read_count = 0;
  int overflow_count = 0;
  int underflow_count = 0;
  logic pre_overflow = 0;  
  logic pre_underflow = 0;
  
  
  // scoreboard
  class afifo_scoreboard;
    logic [WIDTH-1:0] wr_q [$];
    int errors = 0;
    int total_compared = 0;
    
    function void write_predict(input logic [WIDTH-1:0] data);
      wr_q.push_back(data);
    endfunction
    
    function void check_read(input logic [WIDTH-1:0] actual);
      if (wr_q.size() == 0) begin
        $display("[%0t] SCOREBOARD ERROR: no expected data, actual=%0h", $time, actual);
        errors++;
      end else begin
        logic [WIDTH-1:0] expected = wr_q.pop_front();
        if (expected !== actual) begin
          $display("[%0t] SCOREBOARD ERROR: expected=%0h actual=%0h", $time, expected, actual);
          errors++;
        end
        total_compared++;
      end
    endfunction
    
    function void clear();
      wr_q.delete();
      errors = 0;
      total_compared = 0;
    endfunction
    
    function void report();
      $display("========================================");
      $display("Scoreboard Report:");
      $display("  Total compared : %0d", total_compared);
      $display("  Errors         : %0d", errors);
      $display("  Remaining q    : %0d", wr_q.size());
      if (errors == 0 && wr_q.size() == 0)
        $display("  RESULT: PASS");
      else
        $display("  RESULT: FAIL");
      $display("========================================");
    endfunction
  endclass
  
  afifo_scoreboard sb = new();
  
  
  // instance module
  afifo_rtl dut1 (.wt_clk(wt_clk),
                    .wt_rst_n(wt_rst_n),
                    .wt_en(wt_en),
                    .din(din),
                    .full(full),
                    .overflow(overflow),
                    
                    .rd_clk(rd_clk),
                    .rd_rst_n(rd_rst_n),
                    .rd_en(rd_en),
                    .dout(dout),
                    .empty(empty),
                    .underflow(underflow)
                   );
  
  // write clk generate
  initial begin
    wt_clk = 0;
    forever #(WT_CLK_PERIOD/2) wt_clk = ~wt_clk;
  end
  // read clk generate
  initial begin
    rd_clk = 0;
    forever #(RD_CLK_PERIOD/2) rd_clk = ~rd_clk;
  end
  
  // task
  task automatic write_single (input [WIDTH-1:0] data);
    @(posedge wt_clk);
    wt_en = 1;
    din = data;
    @(posedge wt_clk);
    wt_en = 0;
  endtask
  
  task automatic write_continue (input int count, input [WIDTH-1:0] start_data = 0);
    logic [WIDTH-1:0] data;
    data = (start_data == 0) ? test_data : start_data;
    $display("[%0t] Write start: %0d items from 0x%02h", $time, count, data);
    repeat(count) begin
      write_single(data);
      data = data + 1;
    end
    test_data = data;
    $display("[%0t] Write end", $time);
  endtask
  
  task automatic read_single ();
    @(posedge rd_clk);
    rd_en = 1;
    @(posedge rd_clk);
    rd_en = 0;
  endtask
  
  task automatic read_continue (input int count);
    $display("[%0t] read start: %0d items", $time, count);
    repeat(count) begin
      read_single();
    end
    $display("[%0t] read end", $time);
  endtask
  
  task automatic wait_wt_cycles(input int cycles);
    repeat(cycles) @(posedge wt_clk);
  endtask
  
  task automatic wait_rd_cycles(input int cycles);
    repeat(cycles) @(posedge rd_clk);
  endtask
  
  task automatic random_test (input int wt_cycle, input int rd_cycle);
    logic do_write, do_read;
    logic [WIDTH-1:0] rand_data;
    int wt_count = 0;
    int rd_count = 0;
    
    $display("[%0t] Random test start: wt_cycle=%0d, rd_cycle=%0d", $time, wt_cycle, rd_cycle);
    
    fork
      begin
        wt_en = 0;
        while (wt_count < wt_cycle) begin
          @(posedge wt_clk);
          do_write = ($urandom(seed) % 2 == 0) && !full;
          if (do_write) begin
            rand_data = ($urandom(seed)) & ((1<<WIDTH) - 1);
            wt_en = 1;
            din = rand_data;
          end else begin
            wt_en = 0;
          end
          wt_count = wt_count + 1;
        end
      end
      
      begin
        rd_en = 0;
        while (rd_count < rd_cycle) begin
          @(posedge rd_clk);
          do_read = (($urandom(seed) % 2) == 0) && !empty;
          if (do_read) begin
            rd_en = 1;
          end else begin
            rd_en = 0;
          end
          rd_count = rd_count + 1;
        end
      end
    join
    
    $display("[%0t] Random test end.", $time);
    
  endtask
  
  task automatic reset_wt_domain (input int duration = 50);
    $display("[%0t] Reset write domain start.", $time);
    wt_rst_n = 0;
    wt_en = 0;
    #duration;
    wt_rst_n = 1;
    #50;
    $display("[%0t] Reset write domain end.", $time);
  endtask
  
  task automatic reset_rd_domain (input int duration = 50);
    $display("[%0t] Reset read domain start.", $time);
    rd_rst_n = 0;
    rd_en = 0;
    #duration;
    rd_rst_n = 1;
    #50;
    $display("[%0t] Reset read domain end.", $time);
  endtask
  
  task automatic reset_afifo (input int duration = 50);
    $display("[%0t] Reset aFIFO start (both domains).", $time);
    wt_rst_n = 0;
    rd_rst_n = 0;
    wt_en = 0;
    rd_en = 0;
    #duration;
    wt_rst_n = 1;
    rd_rst_n = 1;
    repeat(10) @(posedge wt_clk);
    repeat(10) @(posedge rd_clk);
    sb.clear();
    $display("[%0t] Reset aFIFO end.", $time);
  endtask
      
  // tb
  initial begin  
    $dumpfile("afifo_tb.vcd");
    $dumpvars(0, dut1);
    
    $display("---Start aFIFO Test---");
    $display(" Time  | wbin | wgray | rgray_sync | din | dout | full | empty");
  
    wt_en = 0;
    rd_en = 0;
    din = 0;
    wt_rst_n = 0;
    rd_rst_n = 0;
    
    // reset
    reset_afifo(100);
    // write test
    $display("-Write test-");
    write_continue(3);
    wait_wt_cycles(5);
    // read test
    $display("-Read test-");         
    read_continue(2);
    wait_rd_cycles(5);
    // overflow test
    $display("-Overflow test-"); 
    write_continue(DEPTH);
    write_single(66);
    wait_wt_cycles(5);
    // underflow test
    $display("-Underflow test-");
    read_continue(DEPTH);
    read_single();
    wait_rd_cycles(5);
    // write & read at the same time
//     $display("-write & read test-");
//     fork
//       write_continue(5);
//       begin
//         wait_rd_cycles(5);
//         read_continue(4);
//       end
//     join
//     wait_wt_cycles(5);
    // random test
//     $display("-random test-");
//     random_test(10,10);
//     wait_wt_cycles(10);
    // reset in process
//     $display("-reset in process test-");
//     fork
//       write_continue(5,77);
//       begin
//         wait_wt_cycles(5);
//         reset_wt_domain(30);
//       end
//     join
//     wait_wt_cycles(5);
    // stress test
    $display("-stress test-");
    reset_afifo();
    write_continue(DEPTH);
    wait_wt_cycles(5);
    read_continue(DEPTH);
    wait_rd_cycles(5);
    
    #100;
    sb.report();
    $display("--- Test Summary ---");
    $display("========================================");
    $display("Total writes    : %0d", write_count);
    $display("Total reads     : %0d", read_count);
    $display("Overflow count  : %0d", overflow_count);
    $display("Underflow count : %0d", underflow_count);
    $display("========================================");
    $display("\n---End FIFO Test---");
    $finish;
  end
  
  
  // write/read count
  always @(posedge wt_clk) begin
    if (wt_en && !full) write_count++;
  end
  
  always @(posedge rd_clk) begin
    if (rd_en && !empty) read_count++;
  end
  
  // scoreboard: predict write data
  always @(posedge wt_clk) begin
    if (wt_en && !full) begin
      sb.write_predict(din);
    end
  end
  
  // scoreboard: check read data
  always @(posedge rd_clk) begin
    if (rd_en && !empty) begin
      #1;
      sb.check_read(dout);
    end
  end
  
  // Display write operations
  always @(posedge wt_clk) begin
    if (wt_en) begin
      $display("%6t | WR | wbin:%2d wgray:%2d rgray_sync:%2d | din:%3d | full:%b | ovf:%b",
               $time, dut1.wbin[3:0], dut1.wgray, dut1.rgray_sync, din, full, overflow);
    end
  end
  
  // Display read operations
  always @(posedge rd_clk) begin
    if (rd_en) begin
      $display("%6t | RD | rbin:%2d rgray:%2d wgray_sync:%2d | dout:%3d | empty:%b | udf:%b",
               $time, dut1.rbin[3:0], dut1.rgray, dut1.wgray_sync, dout, empty, underflow);
    end
  end
  
  // count overflow/underflow (edge detect)
  always_ff @(posedge wt_clk) begin 
    if (overflow && !pre_overflow) overflow_count <= overflow_count + 1;
    pre_overflow <= overflow;
  end
  
  always_ff @(posedge rd_clk) begin 
    if (underflow && !pre_underflow) underflow_count <= underflow_count + 1;
    pre_underflow <= underflow;
  end
  
  // assertions
  always @(posedge wt_clk) begin
    if (wt_rst_n) begin
      assert (dut1.wbin[3:0] < DEPTH)
        else $error("Write pointer address overflow at time %t", $time);
    end
  end
  
  always @(posedge rd_clk) begin
    if (rd_rst_n) begin
      assert (dut1.rbin[3:0] < DEPTH)
        else $error("Read pointer address overflow at time %t", $time);
    end
  end
  
  
  // Timeout protection
  initial begin
    #50000;
    $error("Testbench timeout!");
    $finish;
  end
  
endmodule