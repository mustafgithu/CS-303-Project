module top_module(
    input clk,              // 27MHz  Clock
    input rst,              // BTN2 (Physical button is active low)
    
    input enterA,           // BTN3
    input enterB,           // BTN0
    input [2:0] letterIn,   // SW2, SW1, SW0
    input sp_mode,          // SW3
    
    output [7:0] led,       // LEDs
    output a_out, b_out, c_out, d_out, e_out, f_out, g_out, p_out, // Segments

    output [3:0] an         
);
    // 1.) Internal wires
    
    wire clk_50Hz;                  // slowed clock parameter
    wire clean_enterA, clean_enterB; // debounced button pulses
    
    // 4 digit SSD light info coming from mastermind
    wire [6:0] w_ssd3, w_ssd2, w_ssd1, w_ssd0; 
    
    // Internal wire for the 8-bit segment data coming from ssd driver
    wire [7:0] ssd_bus; 

    
    
    

    // 2.) Clock divider connection
    clk_divider u_clk_div (
        .clk_in(clk),
        .divided_clk(clk_50Hz)
    );

    // 3.) Debouncer connection
    
    debouncer db_A (
        .clk(clk_50Hz),
        .rst(~rst), // complement because debouncer wants posedge clock
        .noisy_in(~enterA), 
        .clean_out(clean_enterA)
    );

    debouncer db_B (
        .clk(clk_50Hz),
        .rst(~rst), 
        .noisy_in(~enterB), 
        .clean_out(clean_enterB)
    );

    // 4.) mastermind connection
   
    mastermind u_game (
        .clk(clk_50Hz),
        .rst(rst),            
        .enterA(clean_enterA), //connected to clean button sigmal
        .enterB(clean_enterB),
        .letterIn(letterIn),
        .sp_mode(sp_mode),
        .LEDX(led),           
        .SSD3(w_ssd3),
        .SSD2(w_ssd2),
        .SSD1(w_ssd1),
        .SSD0(w_ssd0)
    );

    
    // 5.) ssd connection (display info for all ssds comes as input but only one outputted at a time )
      // but since it uses 27MHz clock, we dont notice it 
    ssd u_ssd_driver (
        .clk(clk),           
        .disp3({1'b1, w_ssd3}), // Add dot bit (1=off) ( since we never light dots in our project)
        .disp2({1'b1, w_ssd2}),
        .disp1({1'b1, w_ssd1}),
        .disp0({1'b1, w_ssd0}),
        .seven(ssd_bus),      // display output for only one ssd
        .segment(an)          // which one is it
    );

    // assign outputs of top module to ssd light info
    assign a_out = ~ssd_bus[0]; 
    assign b_out = ~ssd_bus[1];
    assign c_out = ~ssd_bus[2];
    assign d_out = ~ssd_bus[3];
    assign e_out = ~ssd_bus[4];
    assign f_out = ~ssd_bus[5];
    assign g_out = ~ssd_bus[6]; 
    assign p_out = ~ssd_bus[7]; 

endmodule