# soc.sdc - SDC v1 for soc_top (STA-01).
# Shared by Genus, Innovus and Tempus at school and by OpenSTA at home, so it only uses
# commands all four accept (no remove_from_collection, no library cell names).
# Ports of soc_top: clk, rst_n, gpio_i[31:0], uart_rx, spi_miso, i2c_scl_i, i2c_sda_i,
# gpio_o[31:0], gpio_oe[31:0], uart_tx, spi_sclk, spi_mosi, spi_cs_n, pwm_o, i2c_scl_oe,
# i2c_sda_oe.
# Details and reasons: docs/design/soc_top_integration.md section 4.7.

# 1. Clock: one clock domain, 50 MHz minimum (20 ns), 50% duty cycle.
# SOC_PERIOD is the only number to change for another frequency. synth_soc.tcl replaces this
# line for the F_max sweep (STA-03), and the max IO delays below follow it.
set SOC_PERIOD 20.0
create_clock -name clk -period $SOC_PERIOD -waveform [list 0 [expr {$SOC_PERIOD / 2.0}]] \
    [get_ports clk]

# 2. Clock uncertainty and transition before CTS, same values as Lab 01 and accel.sdc.
# Setup 0.15 ns covers jitter plus part of the 80 ps skew target, hold 0.08 ns covers skew.
# After CTS Innovus and Tempus use the propagated clock, so set_clock_transition no longer applies.
# The uncertainty below then counts the skew part twice (the real skew is in the propagated
# clock). UNC_SETUP and UNC_HOLD of run_all.tcl and sta_soc.tcl can replace it after CTS with a
# jitter-only value. Unset, every tool keeps these numbers (V1 sign-off).
set_clock_uncertainty -setup 0.15 [get_clocks clk]
set_clock_uncertainty -hold  0.08 [get_clocks clk]
set_clock_transition 0.08 [get_clocks clk]

# 3. Input delays, 24% of the period for max (4.8 ns at 20 ns) and 0.3 ns for min (Lab 01 ratio).
# Every input gets a delay, then the false paths below remove the checks that do not apply.
set in_ports [get_ports {gpio_i[*] uart_rx spi_miso i2c_scl_i i2c_sda_i}]
set_input_delay  -clock clk -max [expr {0.24 * $SOC_PERIOD}] $in_ports
set_input_delay  -clock clk -min 0.3 $in_ports

# gpio_i and uart_rx are asynchronous to clk and each bit goes straight into a 2-flop
# synchronizer (gpio_apb, uart_apb), so setup and hold at the first synchronizer flop mean
# nothing. i2c_scl_i is read by nobody (no clock stretching). These paths are false paths.
# Found 19/11 (STA-05): with the propagated clock at the slow corner the clock reaches
# u_gpio_in_s1_reg and u_uart_rx_s1_reg later than the 0.3 ns min input delay, so Tempus
# reported 33 hold violations of -0.199 ns that cannot happen in silicon.
set_false_path -from [get_ports {gpio_i[*] uart_rx i2c_scl_i}]

# spi_miso and i2c_sda_i are sampled without a synchronizer, so setup stays checked. Hold is
# not: spi_apb samples MISO on the clk edge where SCLK reaches its sampling edge, and the slave
# changes MISO only on the other SCLK edge, at least ctrl_div + 1 clk cycles later. i2c_apb
# samples SDA at tick 2 of the SCL high time and SDA changes only while SCL is low. The data
# never changes within a clk cycle after the sampling edge. These were the other 17 hold
# violations at the slow corner on 19/11.
set_false_path -hold -from [get_ports {spi_miso i2c_sda_i}]

# 4. Output delays, 20% of the period for max (4.0 ns at 20 ns) and 0.2 ns for min (Lab 01 ratio).
# Every output comes from a flop (gpio_apb data_out and dir, uart_apb uart_txd, spi_apb sclk,
# mosi and cs_n, pwm_apb pwm_out), the I2C output enables through one inverter (i2c_apb
# scl_reg, sda_reg).
set out_ports [get_ports {gpio_o[*] gpio_oe[*] uart_tx spi_sclk spi_mosi spi_cs_n pwm_o \
                          i2c_scl_oe i2c_sda_oe}]
set_output_delay -clock clk -max [expr {0.20 * $SOC_PERIOD}] $out_ports
set_output_delay -clock clk -min 0.2 $out_ports

# 5. Input slew and output load. set_input_transition replaces the Lab set_driving_cell so
# the file names no library cell and works with GPDK45 and the home Nangate45 library alike.
set_input_transition 0.1 [get_ports {rst_n gpio_i[*] uart_rx spi_miso i2c_scl_i i2c_sda_i}]
set_load -pin_load 0.05 $out_ports

# 6. Asynchronous reset (docs/spec/soc_spec.md section 1).
# rst_n only drives reset synchronizers: u_rst (through an AND with wdt_rst_n of SYSCTRL, V2-06)
# and u_rst_por (pin reset of SYSCTRL), so this false path covers exactly the pin to the
# synchronizers. rst_n is asynchronous to clk and those flops only resample it. wdt_rst_n comes
# from a flop in sysctrl_apb, so its path into u_rst is a normal timed path (recovery/removal).
# The deassert path from u_rst (sync_q) to the reset pin of every other flop is NOT a false
# path: it is a normal timed path, and STA checks recovery (like setup) and removal (like hold)
# on it. Report it with report_timing -check_type recovery / removal (Tempus, Innovus)
# or report_checks -path_group asynchronous (OpenSTA).
set_false_path -from [get_ports rst_n]
# rst_n also gets an input delay so check_timing_intent (Genus) and check_setup (OpenSTA)
# report no input without a delay. The false path above makes the value irrelevant.
set_input_delay -clock clk 0.0 [get_ports rst_n]

# 7. Design rules (30/10). Without these limits Genus left rst_n_sync, driven by one X1 flop
# of reset_sync, unbuffered on about 3500 reset pins: CK->Q about 23 ns and recovery -25 ns in
# Tempus (docs/implementation/timing_results.md). With a limit Genus buffers every high fanout net. The reset
# net also needs ideal_seq_async_pins false in synth_soc.tcl (31/10), otherwise Genus treats
# async reset pins as ideal and skips it. 0.5 ns is well below the period and above the 0.15 ns
# clock target used by CTS. Innovus and Tempus check the same limits.
set_max_transition 0.5 [current_design]
set_max_fanout     32  [current_design]
