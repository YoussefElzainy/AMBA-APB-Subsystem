`timescale 1ns / 1ps

module tb_apb_subsystem;

    // Parameters
    localparam DWIDTH    = 32;
    localparam ADDRWIDTH = 32;
    localparam MEMDEPTH  = 4096;
    localparam CLK_PERIOD = 10; // 100 MHz Clock

    // Clock and Reset
    reg pclk;
    reg prstn;

    // System Request Interface
    reg                  req_valid;
    reg                  req_write;
    reg [ADDRWIDTH-1:0] req_addr;
    reg [DWIDTH-1:0]    req_wdata;
    reg [3:0]            req_strb;
    reg [2:0]            req_prot;

    // System Response Interface
    wire                 req_ready;
    wire                 rsp_valid;
    wire                 rsp_error;
    wire                 busy;
    wire                 done;
    wire [DWIDTH-1:0]    rsp_rdata;

    // Output Storage for Tasks
    reg [DWIDTH-1:0]    read_data_buf;

    integer errors = 0;

    task check(input ok, input [8*48-1:0] name);
        begin
            if (ok) $display("PASS: %0s", name);
            else begin errors = errors + 1; $display("FAIL: %0s", name); end
        end
    endtask

    // =========================================================================
    // Device Under Test (DUT) Instantiation
    // =========================================================================
    apb_subsystem_top #(
        .DWIDTH    (DWIDTH),
        .ADDRWIDTH (ADDRWIDTH),
        .MEMDEPTH  (MEMDEPTH)
    ) dut (
        .pclk      (pclk),
        .prstn     (prstn),
        .req_valid (req_valid),
        .req_write (req_write),
        .req_addr  (req_addr),
        .req_wdata (req_wdata),
        .req_strb  (req_strb),
        .req_prot  (req_prot),
        .req_ready (req_ready),
        .rsp_valid (rsp_valid),
        .rsp_error (rsp_error),
        .busy      (busy),
        .done      (done),
        .rsp_rdata (rsp_rdata)
    );

    // =========================================================================
    // Clock Generation
    // =========================================================================
    always #(CLK_PERIOD / 2) pclk = ~pclk;

    // =========================================================================
    // Helper Tasks for Bus Transactions
    // =========================================================================

    // Task: Issue APB Write Transfer
    task apb_write(
        input [ADDRWIDTH-1:0] addr,
        input [DWIDTH-1:0]    data,
        input [3:0]            strb
    );
        begin
            @(posedge pclk);
            while (!req_ready) @(posedge pclk); // Wait until Master is ready
            
            req_valid <= 1'b1;
            req_write <= 1'b1;
            req_addr  <= addr;
            req_wdata <= data;
            req_strb  <= strb;
            req_prot  <= 3'b000;

            @(posedge pclk);
            req_valid <= 1'b0; // Clear valid after master accepts request

            // Wait for transaction completion
            while (!done) @(posedge pclk);
            
            if (rsp_error)
                $display("[WRITE ERROR] Address: 0x%08h flagged PSLVERR!", addr);
            else
                $display("[WRITE SUCCESS] Addr: 0x%08h | Data: 0x%08h | Strobe: 4'b%04b", addr, data, strb);
        end
    endtask

    // Task: Issue APB Read Transfer
    task apb_read(
        input  [ADDRWIDTH-1:0] addr,
        output [DWIDTH-1:0]    data
    );
        begin
            @(posedge pclk);
            while (!req_ready) @(posedge pclk);

            req_valid <= 1'b1;
            req_write <= 1'b0; // Read operation
            req_addr  <= addr;
            req_wdata <= 32'h0;
            req_strb  <= 4'b0000;
            req_prot  <= 3'b000;

            @(posedge pclk);
            req_valid <= 1'b0;

            // Wait for response completion
            while (!done) @(posedge pclk);

            data = rsp_rdata;
            if (rsp_error)
                $display("[READ ERROR] Address: 0x%08h flagged PSLVERR!", addr);
            else
                $display("[READ SUCCESS]  Addr: 0x%08h | Data Read: 0x%08h", addr, data);
        end
    endtask

    // =========================================================================
    // Main Test Stimulus
    // =========================================================================
    initial begin
        // Initialize Inputs
        pclk      = 1'b0;
        prstn     = 1'b0;
        req_valid = 1'b0;
        req_write = 1'b0;
        req_addr  = {ADDRWIDTH{1'b0}};
        req_wdata = {DWIDTH{1'b0}};
        req_strb  = 4'b0000;
        req_prot  = 3'b000;

        $display("\n==================================================");
        $display("       STARTING APB SUBSYSTEM TESTBENCH           ");
        $display("==================================================\n");

        // 1. Reset Pulse
        #20;
        prstn = 1'b1;
        $display("[STATUS] System Reset De-asserted.\n");
        #10;

        // Full-word access, slave 1
        apb_write(32'h0000_0000, 32'hDEAD_BEEF, 4'b1111);
        apb_write(32'h0000_0004, 32'hCAFE_BABE, 4'b1111);
        apb_read(32'h0000_0000, read_data_buf);
        check(read_data_buf === 32'hDEAD_BEEF, "slave 1 read back, word 0");
        apb_read(32'h0000_0004, read_data_buf);
        check(read_data_buf === 32'hCAFE_BABE, "slave 1 read back, word 1");

        // Byte strobes, slave 2
        apb_write(32'h0000_4000, 32'h0000_0000, 4'b1111);
        apb_write(32'h0000_4000, 32'hFFFF_1234, 4'b0011);
        apb_read(32'h0000_4000, read_data_buf);
        check(read_data_buf === 32'h0000_1234, "slave 2 byte strobes");

        // Unmapped address
        apb_write(32'h0000_8000, 32'hA5A5_A5A5, 4'b1111);
        check(rsp_error === 1'b1, "PSLVERR on unmapped address");

        // Consecutive transfers
        apb_write(32'h0000_4008, 32'h1111_2222, 4'b1111);
        apb_write(32'h0000_400C, 32'h3333_4444, 4'b1111);
        apb_read(32'h0000_4008, read_data_buf);
        check(read_data_buf === 32'h1111_2222, "consecutive transfer 1");
        apb_read(32'h0000_400C, read_data_buf);
        check(read_data_buf === 32'h3333_4444, "consecutive transfer 2");

        $display("Errors: %0d", errors);
        $display("==================================================");
        $display("       ALL APB SUBSYSTEM TESTS COMPLETED         ");
        $display("==================================================");
        $finish;
    end

endmodule