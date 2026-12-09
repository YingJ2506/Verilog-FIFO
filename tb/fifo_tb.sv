`timescale 1ns/1ps

module afifo_tb_1 #(
  parameter DEPTH = 16,
  parameter WIDTH = 8,
  parameter WT_CLK_PERIOD = 10,		// 1s/10ns = 100 Mhz
  parameter RD_CLK_PERIOD = 14		// 1s/14ns = 71.43Mhz
)();
  logic wt_clk, rd_clk;
  logic wt_rst, rd_rst;
  logic wt_en, rd_en;
  logic [WIDTH-1:0]din, dout;
  logic full, empty;
  logic overflow, underflow;
  
  logic [31:0] seed = 111; //set seed
  logic [WIDTH-1:0] test_data = '0;   // all bits are 0
  
  int write_count = 0;
  int read_count = 0;
  int overflow_count = 0;
  int underflow_count = 0;
  logic pre_overflow = 0;  
  logic pre_underflow = 0;
  
  
  // instance module
  afifo_rtl_1 dut1 (.wt_clk(wt_clk),
                    .wt_rst(wt_rst),
                    .wt_en(wt_en),
                    .din(din),
                    .full(full),
                    .overflow(overflow),
                    
                    .rd_clk(rd_clk),
                    .rd_rst(rd_rst),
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
    data = (start_data == 0) ? test_data : start_data;  // for input num or default from 0
    $display("[%0t] Write start: %0d items from 0x%02h", $time, count, data);
    repeat(count) begin
      write_single(data);
      data = data + 1;
    end
    test_data = data;  		// for tracking num when stop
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
    
    fork		// write & read at the same time
      begin
        wt_en = 0;
        while (wt_count < wt_cycle) begin
          @(posedge wt_clk);
          do_write = ($urandom(seed) % 2 == 0) && !full;    // 50% do write & must not in full
          if (do_write) begin
            rand_data = ($urandom(seed)) & ((1<<WIDTH) - 1); // random-32bits data + AND mask lock in WIDTH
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
  
  task automatic reset_afifo (input int duration = 50);
    $display("[%0t] Reset afifo start.", $time);
    wt_rst = 1;
    rd_rst = 1;
    wt_en = 0;
    rd_en = 0;
    #duration;
    wt_rst = 0;
    rd_rst = 0;
    #50;
    $display("[%0t] Reset afifo end.", $time);
  endtask
    
  // tb
  initial begin  
    $dumpfile("afifo_tb_1.vcd");
    $dumpvars(0, dut1);
    
    $display("---Start aFIFO Test---");
    $display(" Time  | ct | wt_p | rd_p | din | dout | full | empty");

    wt_en = 0;
    rd_en = 0;
    din = 0;
    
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
//         reset_afifo(30);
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
  
  // Display write operations
  always @(posedge wt_clk) begin
    if (wt_en) begin
      $display("%6t | WR | wt_p:%2d | din:%3d | full:%b | ovf:%b | wt_ct:%2d", 
               $time, dut1.wt_p, din, full, overflow, dut1.wt_ct);
    end
  end
  
  // Display read operations
  always @(posedge rd_clk) begin
    if (rd_en) begin
      $display("%6t | RD | rd_p:%2d | dout:%3d | empty:%b | udf:%b | rd_ct:%2d", 
               $time, dut1.rd_p, dout, empty, underflow, dut1.rd_ct);
    end
  end
  
  // count overflow/underflow  (Count only switch on)
  always_ff @(posedge wt_clk) begin 
    if (overflow && !pre_overflow) overflow_count <= overflow_count + 1;
    pre_overflow <= overflow;
  end
  
  always_ff @(posedge rd_clk) begin 
    if (underflow && !pre_underflow) underflow_count <= underflow_count + 1;
    pre_underflow <= underflow;
  end  
  
  // assert
  always @(posedge wt_clk) begin
    if (!wt_rst) begin
      assert (dut1.wt_p <= DEPTH) 
        else $error("Write counter overflow at time %t", $time);
    end
  end
  
  always @(posedge rd_clk) begin
    if (!rd_rst) begin
      assert (dut1.rd_p <= DEPTH) 
        else $error("Read counter overflow at time %t", $time);
    end
  end
  
  
  // Timeout protection
  initial begin
    #50000;
    $error("Testbench timeout!");
    $finish;
  end
  
endmodule