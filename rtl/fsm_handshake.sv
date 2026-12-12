module seq_detect #(
 parameter [3:0] PATTERN = 4'b1011
)(
 input wire clk, rst_n,
 input wire din,
 output wire match
);

localparam [2:0]  IDLE = 3'd0, S1 = 3'd1 , S10 = 3'd2 , S101 = 3'd3 ;
reg [2:0] State , Next_State;

always_comb
begin : STATES
Next_State = IDLE;
case(State)
IDLE : Next_State =  (din==PATTERN[3]) ? S1 : IDLE;
`ifdef BUG_2
S1   : Next_State =  (din==PATTERN[2]) ? S10 : IDLE;
`else
S1   : Next_State =  (din==PATTERN[2]) ? S10 : S1;
`endif
S10  : Next_State =  (din==PATTERN[1]) ? S101 : IDLE;
`ifdef BUG_1
S101 : Next_State =  (din==PATTERN[0]) ? IDLE : S10;
`else
S101 : Next_State =  (din==PATTERN[0]) ? S1 : S10;
`endif
default : Next_State = IDLE;
endcase
end

always @(posedge clk) 
begin
    if(!rst_n)
    begin
      State <= IDLE;
    end
    else
    begin
    State <= Next_State;
    end
end

`ifdef BUG_3
assign match =  (State == S101);
`else
assign match =  (State == S101) && (din == PATTERN[0]);
`endif


endmodule


module handshake_fsm #(
 parameter N = 8
)(
 input wire clk, rst_n,
 input wire start,
 output wire ready,
 output wire busy,
 output wire done
);

reg[1:0] State , Next_State;
reg[($clog2(N)-1):0] counter;
localparam [1:0] IDLE = 2'd0, LOAD = 2'd1, RUN = 2'd2 , DONE = 2'd3;
always_comb
begin : hsk
Next_State = IDLE;
case (State)
    IDLE : Next_State = start ? LOAD : IDLE;
    LOAD : Next_State = RUN;
`ifdef BUG_4
    RUN  : Next_State = (counter==(N-2)) ? DONE : RUN;
`else
    RUN  : Next_State = (counter==(N-1)) ? DONE : RUN;
`endif
    DONE : Next_State = IDLE;
    default: Next_State = IDLE;
endcase
end


always @(posedge clk ) 
begin
    if(!rst_n)
    begin
        State <= IDLE;
        counter <= {$clog2(N){1'b0}};
    end
    else
    begin
       State <= Next_State;
       if(State == LOAD)
       begin
`ifndef BUG_5
       counter <= {$clog2(N){1'b0}};
`endif
       end
       else if(State == RUN)
       begin
          counter <= counter + 1'b1;
       end
    end
end

assign ready = (State==IDLE);
assign busy  = (State==LOAD || State==RUN);
assign done  = (State==DONE); 


endmodule
