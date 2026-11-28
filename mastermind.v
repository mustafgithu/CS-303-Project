module mastermind(

    input clk,
    input rst,
    
    input enterA,
    input enterB,
    input [2:0] letterIn,	
    input sp_mode,
   
    output reg [7:0] LEDX,
    output reg [6:0] SSD3,
    output reg [6:0] SSD2,
    output reg [6:0] SSD1,
    output reg [6:0] SSD0 
    
    );
reg  timer_en;       // set this to 1 when to wait
wire timer_done; // becomes 1 when timer dones
timer_2sec my_timer (
    .clk(clk),
    .reset(rst),
    .enable(timer_en), 
    .done(timer_done)  
);
// letters of players
reg [2:0] secret_1, secret_2, secret_3, secret_4;
reg [2:0] guess_1, guess_2, guess_3, guess_4;

reg[1:0] score_A, score_B;
reg[1:0] lives;

reg[1:0] letter_cnt; 
reg [3:0] rand_cnt; // counter for random letter from rng_module.v

reg [3:0] blink_cnt;   // 4 bit counter for blink
reg blink_state;       // indicator of whether leds are on(1) or off(0)

reg isMakerA;     
reg activePlayer;

// states
reg [3:0] state;
parameter start_state = 4'b0000, show_score = 4'b0001, show_setter= 4'b0010;
parameter get_setter_inputs = 4'b0011, wait_release_setter = 4'b0100,show_breaker= 4'b0101;
parameter show_lives = 4'b0110, get_breaker_inputs = 4'b0111, wait_release_breaker = 4'b1000;
parameter wait_led_press = 4'b1001,evaluate_game_andrelease=4'b1010, show_secret = 4'b1011 ;
parameter show_last_score = 4'b1101, wait_release_restart = 4'b1110;


wire [6:0] decoded_input_letter; // input 
wire [6:0] decoded_score_A;
wire [6:0] decoded_score_B;
wire [6:0] decoded_lives;

wire [6:0] decoded_guess_3, decoded_guess_2, decoded_guess_1, decoded_guess_0; 
wire [6:0] decoded_secret_3, decoded_secret_2, decoded_secret_1, decoded_secret_0;


//decoder calls
letter_decoder u_let (.input_letter(letterIn), .decoded_val(decoded_input_letter));

letter_decoder u_dec3 (.input_letter(guess_1), .decoded_val(decoded_guess_3));
letter_decoder u_dec2 (.input_letter(guess_2), .decoded_val(decoded_guess_2));
letter_decoder u_dec1 (.input_letter(guess_3), .decoded_val(decoded_guess_1));
letter_decoder u_dec0 (.input_letter(guess_4), .decoded_val(decoded_guess_0));

letter_decoder u_dec_sec3 ( .input_letter(secret_1), .decoded_val(decoded_secret_3));
letter_decoder u_dec_sec2 ( .input_letter(secret_2), .decoded_val(decoded_secret_2));
letter_decoder u_dec_sec1 ( .input_letter(secret_3), .decoded_val(decoded_secret_1));
letter_decoder u_dec_sec0 ( .input_letter(secret_4), .decoded_val(decoded_secret_0));

// score A,B and lives enter these modules as inputs and pattern_'s are updated with the outputs of modules
digit_decoder u_scoreA ( .input_num(score_A), .decoded_val(decoded_score_A) );
digit_decoder u_scoreB ( .input_num(score_B), .decoded_val(decoded_score_B) );
digit_decoder u_lives  ( .input_num(lives),   .decoded_val(decoded_lives) );


wire random_val; // random value generated from rng_module(only 0 or 1)
    rng_module u_rng( .clk(clk), .rst(~rst), .rng_out(random_val) );

// new state to get random secret
parameter gen_random = 4'b1111;


always @ (posedge clk or negedge rst)
begin
   if(~rst) begin
    state <= start_state;
    // reset the counter here
    blink_cnt <= 4'b0000;
    blink_state <= 1'b0;

   end
   else begin
    if (blink_cnt == 4'b1111) begin  // if hits 15
             blink_cnt <= 4'b0000;       // reset
             blink_state <= ~blink_state; // complement the stage
        end
        else begin
             blink_cnt <= blink_cnt + 4'b0001; // add 1
        end
    case(state)
    start_state: begin
    blink_cnt <= 0;
    secret_1 <= 3'b000;
    secret_2 <= 3'b000;
    secret_3 <= 3'b000;
    secret_4 <= 3'b000;

    guess_1 <= 3'b000;
    guess_2 <= 3'b000;
    guess_3 <= 3'b000;
    guess_4 <= 3'b000;

    score_A <= 0;
    score_B <= 0;
    lives <= 3;
    letter_cnt <= 0;
    rand_cnt <= 0;
        if (sp_mode == 1) begin // singleplayer mode
            
            if (enterA) begin
                isMakerA     <= 0; // machine is maker 
                activePlayer <= 1; // a is active (breaker)
                state <= gen_random; // before showing score, generate random secret first
            end
            
        end
        else begin
            // classic 2-player mode
            if (enterA) begin
                isMakerA     <= 1;
                activePlayer <= 1; 
                state <= show_score;
            end
            else if (enterB) begin
                isMakerA     <= 0;
                activePlayer <= 0;
                state <= show_score;
            end
        end
    end
    gen_random: begin
        // since rng_module always produces one bit output,
          //  we take one bit of a secret every clock cycle
        rand_cnt <= rand_cnt + 1;

        case(rand_cnt)
            // secret 1 bits
            4'd0: secret_1[0] <= random_val;
            4'd1: secret_1[1] <= random_val;
            4'd2: secret_1[2] <= random_val; 

          -// secret 2 bits
            4'd3: secret_2[0] <= random_val;
            4'd4: secret_2[1] <= random_val;
            4'd5: secret_2[2] <= random_val;

           // secret 3 bits
            4'd6: secret_3[0] <= random_val;
            4'd7: secret_3[1] <= random_val;
            4'd8: secret_3[2] <= random_val;

            // secret 4 bits
            4'd9:  secret_4[0] <= random_val;
            4'd10: secret_4[1] <= random_val;
            4'd11: secret_4[2] <= random_val;

            4'd12: begin
                state <= show_score; // go to show score
                rand_cnt <= 0; // Reset for next game
                
            end
        endcase
    end
    show_score: begin
        // Wait for the 2-second timer to finish
        if(timer_done) begin
            
            if (sp_mode == 1) begin
                // secret is already set by machine
                 state <= show_breaker;
            end
            else begin
                 // classic 2-person mode
                 state <= show_setter;
            end
        end
    end
    show_setter : if(timer_done) state <= get_setter_inputs;
    get_setter_inputs: begin
            
            // when corresponding player presses
            if ((isMakerA && enterA) || (!isMakerA && enterB)) begin
                
                case (letter_cnt)
                    2'd0: secret_1 <= letterIn;
                    2'd1: secret_2 <= letterIn;
                    2'd2: secret_3 <= letterIn;
                    2'd3: secret_4 <= letterIn;
                endcase

                
                state <= wait_release_setter; 
               
            end
    end
    // wait setter to release their finger from button
    wait_release_setter: 
            
        if ( (isMakerA && enterA == 0) || (!isMakerA && enterB == 0) ) begin
                
         if (letter_cnt == 3) begin // if entered all letters(inputs)
               activePlayer <= ~activePlayer;
               state <= show_breaker; // go to next state    
                letter_cnt <= 0; 
         end
         else begin // there are more inputs to get 
                    letter_cnt <= letter_cnt + 1;
                    state <= get_setter_inputs;
        end
                
    end

    show_breaker : if(timer_done) state <= show_lives;
    show_lives : if(timer_done) state <= get_breaker_inputs;
    get_breaker_inputs: begin
        

        if ((!isMakerA && enterA) || (isMakerA && enterB)) begin
                
            case (letter_cnt)
                 2'd0: guess_1 <= letterIn;
                 2'd1: guess_2 <= letterIn;
                 2'd2: guess_3 <= letterIn;
                 2'd3: guess_4 <= letterIn;
            endcase

                
            state <= wait_release_breaker; 
               
        end
     end
     wait_release_breaker:  
            
        if ( (!isMakerA && enterA == 0) || (isMakerA && enterB == 0) ) begin
                
            if (letter_cnt == 3) begin
                    
                 state <= wait_led_press;     
                 letter_cnt <= 0; 
            end
            else begin
                letter_cnt <= letter_cnt + 1;
                state <= get_breaker_inputs;
            end
                
    end
    // here, breaker looks to leds until they press the button
    wait_led_press: begin
        
        if ( (activePlayer == 1 && enterA == 1) || (activePlayer == 0 && enterB == 1) ) 
            state <= evaluate_game_andrelease; 
    end    
    // evaluates where to go next and waits breaker to release the button
    evaluate_game_andrelease : 
    // only if released, do the calculation and go to next state
        if ( (activePlayer == 1 && enterA == 0) || (activePlayer == 0 && enterB == 0) ) begin

        // correct guess
        if (guess_1 == secret_1 && guess_2 == secret_2 && 
             guess_3 == secret_3 && guess_4 == secret_4) begin
              
            if (sp_mode == 1) begin
                score_A <= score_A + 1; // Give point to Player A
                state <= show_last_score; // game is only one round in singleplayer
            end
            // maker was B
            else begin 
            if (!isMakerA) begin score_A <= score_A + 1;
                 if(score_A==1)state <= show_last_score;
                 else state <= show_score;
                end
            // maker was A
            else  begin score_B <= score_B + 1;
                if(score_B==1)state <= show_last_score; // if old score was 1
                else state <= show_score;
                end
                lives <= 3;
                isMakerA <= ~isMakerA; // doesnt make anything if the game is over
            end       
        end

        // guess is not correct
        else begin
            // still have lives
            if (lives > 1) begin
                 lives <= lives - 1;    
                 state <= show_lives; 
                end

            // no lives
            else begin
                  // B couldnt guess
                if (isMakerA) begin score_A <= score_A + 1;
                    state <= show_secret;
                end
                 // A couldnt guess
                else  begin score_B <= score_B + 1;
                    state <= show_secret;
                end
                    isMakerA <= ~isMakerA;
            end
                
        end
    end   
    show_secret : begin 
        if(timer_done) begin 
            if (sp_mode == 1) begin
                state <= show_last_score; // game is only one round in singleplayer
            end
            else begin 
            if(score_B==2||score_A==2) state <= show_last_score; // if game ended, go to show_last_score
            
            else  begin state <= show_score;  // if just round finished , go to show_score
                lives <= 3;end
            end
        end
    end 
        show_last_score: 
        // waits breaker to press to restart the game
        if ( (activePlayer == 1 && enterA == 1) || (activePlayer == 0 && enterB == 1) )begin
            state <= wait_release_restart;
        end
        // wait to release
    wait_release_restart:
        if ( (activePlayer == 1 && enterA == 0) || (activePlayer == 0 && enterB == 0) )begin
            state <= start_state;
    end
    
    endcase
   end
end

// SSD outputs
always @(*) begin
    case(state)

    // show A-b
    start_state: begin SSD3 = 7'b1111111; SSD2 = 7'b0001000; SSD1 = 7'b0111111; SSD0 = 7'b0000011;end

    // show score_A - score_B 
    show_score,show_last_score,wait_release_restart: begin
            SSD3 = 7'b1111111; // empty       
            SSD2 = decoded_score_A;     
            SSD1 = 7'b0111111; // dash      
            SSD0 = decoded_score_B;     
        end

    // show active player   
    show_setter, show_breaker: begin
        
        SSD3 = 7'b1111111; // empty
        SSD2 = 7'b0001100; // P 
        SSD1 = 7'b0111111; // dash
        if (activePlayer == 1)  SSD0 = 7'b0001000; // A
        else SSD0 = 7'b0000011; // b
    end

    // show inputs of setter (A***, -L**)
    get_setter_inputs,wait_release_setter:begin
        case(letter_cnt)
        2'd0 : begin SSD3 = decoded_input_letter; SSD2 = 7'b1111111; SSD1 = 7'b1111111; SSD0 = 7'b1111111;end
        2'd1 : begin SSD3 = 7'b0111111; SSD2 = decoded_input_letter; SSD1 = 7'b1111111; SSD0 = 7'b1111111;end
        2'd2 : begin SSD3 = 7'b0111111; SSD2 = 7'b0111111; SSD1 = decoded_input_letter; SSD0 = 7'b1111111;end
        2'd3 : begin SSD3 = 7'b0111111; SSD2 = 7'b0111111; SSD1 = 7'b0111111; SSD0 = decoded_input_letter;end
        endcase
    end

    // show lives
    show_lives: begin
            SSD3 = 7'b1111111; 
            SSD2 = 7'b1000111;      // 'L'
            SSD1 = 7'b0111111;      // '-'
            SSD0 = decoded_lives;   
    end

    // show inputs of breaker (A***, AL**)
    get_breaker_inputs, wait_release_breaker: begin
        case(letter_cnt)
        2'd0 : begin SSD3 = decoded_input_letter; SSD2 = 7'b1111111; SSD1 = 7'b1111111; SSD0 = 7'b1111111;end
        2'd1 : begin SSD3 = decoded_guess_3; SSD2 = decoded_input_letter; SSD1 = 7'b1111111; SSD0 = 7'b1111111;end
        2'd2 : begin SSD3 = decoded_guess_3; SSD2 = decoded_guess_2; SSD1 = decoded_input_letter; SSD0 = 7'b1111111;end
        2'd3 : begin SSD3 = decoded_guess_3; SSD2 = decoded_guess_2; SSD1 = decoded_guess_1; SSD0 = decoded_input_letter;end
        endcase
    end

    // show total guess when looking to leds for correctness
    wait_led_press,evaluate_game_andrelease: begin
        SSD3 = decoded_guess_3; SSD2 = decoded_guess_2; SSD1 = decoded_guess_1; SSD0 = decoded_guess_0;
    end

    // show total secret
    show_secret: begin
            SSD3 = decoded_secret_3; SSD2 = decoded_secret_2; SSD1 = decoded_secret_1; SSD0 = decoded_secret_0;
    end 
    
    default : begin
        SSD3 = 7'b1111111;  SSD2 = 7'b1111111; SSD1 = 7'b1111111; SSD0 = 7'b1111111; 
    end
    endcase
end

//////LEDS
always @(*) begin
    LEDX = 8'b00000000; 
    // if state is wait_led_press or evaluate_game_andrelease
    if(state==wait_led_press||state==evaluate_game_andrelease) begin
        if(guess_1==secret_1) LEDX[7:6] = 2'b11; // letter is correctly placed
        else if(guess_1==secret_2||guess_1==secret_3||guess_1==secret_4) LEDX[7:6] = 2'b01; // just position is incorrect 
        else LEDX[7:6] = 2'b00; // totaly wrong letter guess

        if(guess_2==secret_2) LEDX[5:4] = 2'b11;
        else if(guess_2==secret_1||guess_2==secret_3||guess_2==secret_4) LEDX[5:4] = 2'b01;
        else LEDX[5:4] = 2'b00;

        if(guess_3==secret_3) LEDX[3:2] = 2'b11;
        else if(guess_3==secret_1||guess_3==secret_2||guess_3==secret_4) LEDX[3:2] = 2'b01;
        else LEDX[3:2] = 2'b00;
        
        if(guess_4==secret_4) LEDX[1:0] = 2'b11;
        else if(guess_4==secret_1||guess_4==secret_2||guess_4==secret_3) LEDX[1:0] = 2'b01;
        else LEDX[1:0] = 2'b00;
    end
    else if (state == show_last_score) begin // blinking
        if (blink_state == 1'b1) 
            LEDX = 8'b11111111; // all on
        else 
            LEDX = 8'b00000000; // all off
    end
    else // close all leds 
        LEDX = 8'b00000000;
end

always @(*) begin
    timer_en = 0;
    
    
    if ( (state == show_score || state == show_lives || state == show_setter || state == show_breaker || state == show_secret) && !timer_done ) begin
        timer_en = 1;
    end
end 
    
endmodule


// Decoders to display values on FPGA device (active low)

module letter_decoder (
    input [2:0]input_letter,   //  3-bit input 
    output reg [6:0] decoded_val //  7-bit decoding
);
    always @(*) begin
        case (input_letter)
            3'd0: decoded_val = 7'b0111111; // "-"
            3'd1: decoded_val = 7'b0001000; // A
            3'd2: decoded_val = 7'b1000110; // C
            3'd3: decoded_val = 7'b0000110; // E
            3'd4: decoded_val = 7'b0001110; // F
            3'd5: decoded_val = 7'b0001001; // H
            3'd6: decoded_val = 7'b1000111; // L
            3'd7: decoded_val = 7'b1000001; // U
            default: decoded_val = 7'b1111111; // Blank
        endcase
    end
endmodule




module digit_decoder (
    input [1:0] input_num,    // The 2-bit number (0-3)
    output reg [6:0] decoded_val
);
    always @(*) begin
        case (input_num)
            2'd0: decoded_val = 7'b1000000; // 0
            2'd1: decoded_val = 7'b1111001; // 1
            2'd2: decoded_val = 7'b0100100; // 2
            2'd3: decoded_val = 7'b0110000; // 3
        endcase
    end
endmodule





module timer_2sec  (
    input clk,
    input reset,
    input enable,
    output reg done 
);
    // change here to update clock frequency
    parameter target = 100;
    reg [7:0] counter;

    
    always @(posedge clk or negedge reset) begin
        if (~reset) begin
            counter <= 0;
        end
        else if (enable) begin
            if (counter < target) begin
                counter <= counter + 1;
            end
            
        end
        else begin
            counter <= 0; 
        end
    end

    
    always @(*) begin
        if (counter >= target) begin
            done = 1'b1;
        end
        else begin
            done = 1'b0;
        end
    end

endmodule