module cordic_sine (
                                        input logic                        clk,
                                        input logic                        rst_n,
                                        input logic                        start,
                                        input logic signed [31:0]  input_angle, // Fixed-point <int,15>
                                        output logic signed [31:0] sine_out,
                                        output logic                       valid
                                        );

   localparam int                                                          FRAC = 15;
   localparam logic signed [31:0]                          AG_CONST = 32'h0000_4DBA;  // 1/1.6467602578655 in fixed-point
   localparam logic signed [31:0]                          PI2 = 32'h0000_C90f;       // pi/2 in fixed-point

   logic signed [31:0]                                             angles [0:15];
   initial begin
      angles[0]  = 32'h0000_6487;  // atan(2^-0)
      angles[1]  = 32'h0000_3B58;  // atan(2^-1)
      angles[2]  = 32'h0000_1F5B;  // atan(2^-2)
      angles[3]  = 32'h0000_0FEA;  // atan(2^-3)
      angles[4]  = 32'h0000_07FD;  // atan(2^-4)
      angles[5]  = 32'h0000_03FF;  // atan(2^-5)
      angles[6]  = 32'h0000_01FF;  // atan(2^-6)
      angles[7]  = 32'h0000_00FF;  // atan(2^-7)
      angles[8]  = 32'h0000_007F;  // atan(2^-8)
      angles[9]  = 32'h0000_003F;  // atan(2^-9)
      angles[10] = 32'h0000_001F;  // atan(2^-10)
      angles[11] = 32'h0000_000F;  // atan(2^-11)
      angles[12] = 32'h0000_0007;  // atan(2^-12)
      angles[13] = 32'h0000_0003;  // atan(2^-13)
      angles[14] = 32'h0000_0001;  // atan(2^-14)
      angles[15] = 32'h0000_0000;  // atan(2^-15)
   end

   typedef enum logic [1:0] {
                                                         IDLE    = 2'd0,
                                                         COMPUTE = 2'd1,
                                                         DONE    = 2'd2
                                                         } state_t;

   state_t state, next_state;

   logic [4:0]  step, next_step;
   logic signed [31:0] x, next_x;
   logic signed [31:0] y, next_y;
   logic signed [31:0] curr_angle, next_curr_angle;
   logic signed [31:0] target_angle, next_target_angle;
   logic [1:0]             quadrant, next_quadrant;

   logic signed [31:0] next_sine_out;
   logic                           next_valid;

   logic signed [31:0] x_shifted;
   logic signed [31:0] y_shifted;
   logic signed [31:0] new_x;
   logic signed [31:0] new_y;
   logic signed [31:0] new_curr_angle;
   logic signed [31:0] adjusted_angle;
   logic [1:0]             computed_quadrant;

   always_comb begin
      // Default: stay in current state
      next_state = state;

      case (state)
        IDLE: begin
           if (start)
             next_state = COMPUTE;
        end

        COMPUTE: begin
           if (step == 5'd15)
             next_state = DONE;
        end

        DONE: begin
           next_state = IDLE;
        end

        default: begin
           next_state = IDLE;
        end
      endcase
   end

   always_comb begin
      next_step = step;
      next_x = x;
      next_y = y;
      next_curr_angle = curr_angle;
      next_target_angle = target_angle;
      next_quadrant = quadrant;
      next_sine_out = sine_out;
      next_valid = 1'b0;

      x_shifted = x >>> step;
      y_shifted = y >>> step;

      if (input_angle > 4*PI2) begin
         if ((input_angle - 4*PI2) > 3*PI2) begin
            computed_quadrant = 2'd3;
            adjusted_angle = 4*PI2 - (input_angle - 4*PI2);
         end else if ((input_angle - 4*PI2) > 2*PI2) begin
            computed_quadrant = 2'd2;
            adjusted_angle = (input_angle - 4*PI2) - 2*PI2;
         end else if ((input_angle - 4*PI2) > PI2) begin
            computed_quadrant = 2'd1;
            adjusted_angle = 2*PI2 - (input_angle - 4*PI2);
         end else begin
            computed_quadrant = 2'd0;
            adjusted_angle = input_angle - 4*PI2;
         end
      end else if (input_angle > 3*PI2) begin
         computed_quadrant = 2'd3;
         adjusted_angle = 4*PI2 - input_angle;
      end else if (input_angle > 2*PI2) begin
         computed_quadrant = 2'd2;
         adjusted_angle = input_angle - 2*PI2;
      end else if (input_angle > PI2) begin
         computed_quadrant = 2'd1;
         adjusted_angle = 2*PI2 - input_angle;
      end else begin
         computed_quadrant = 2'd0;
         adjusted_angle = input_angle;
      end

      if (target_angle > curr_angle) begin
         new_x = x - y_shifted;
         new_y = y + x_shifted;
         new_curr_angle = curr_angle + angles[step];
      end else begin
         new_x = x + y_shifted;
         new_y = y - x_shifted;
         new_curr_angle = curr_angle - angles[step];
      end

      case (state)
        IDLE: begin
           if (start) begin
              next_target_angle = adjusted_angle;
              next_quadrant = computed_quadrant;
              next_x = AG_CONST;
              next_y = 32'd0;
              next_curr_angle = 32'd0;
              next_step = 5'd0;
           end
        end

        COMPUTE: begin
           next_x = new_x;
           next_y = new_y;
           next_curr_angle = new_curr_angle;
           next_step = step + 1;
        end

        DONE: begin
           if (quadrant < 2'd2)
             next_sine_out = y;
           else
             next_sine_out = -y;
           next_valid = 1'b1;
        end

        default: begin
           // Do nothing
        end
      endcase
   end

   always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
         state <= IDLE;
         step <= 5'd0;
         x <= 32'd0;
         y <= 32'd0;
         curr_angle <= 32'd0;
         target_angle <= 32'd0;
         quadrant <= 2'd0;
         sine_out <= 32'd0;
         valid <= 1'b0;
      end else begin
         state <= next_state;
         step <= next_step;
         x <= next_x;
         y <= next_y;
         curr_angle <= next_curr_angle;
         target_angle <= next_target_angle;
         quadrant <= next_quadrant;
         sine_out <= next_sine_out;
         valid <= next_valid;
                 // $display("X %8x Y %8x currangle %8x targetangle %8x", x, y, curr_angle, target_angle);
      end
   end

endmodule
