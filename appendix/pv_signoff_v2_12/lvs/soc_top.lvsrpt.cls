##############################################################################################################
#####  
#####                                       Pegasus LVS COMPARISON
#####  
#####  Version                       :   24.10-p017
#####  NVN Run Start                 :   Thu Dec 10 15:25:22 2026
#####  ERC Summary File              :   result.sum
#####  Extraction Report File        :   soc_top.lvsrpt
#####  Comparison Report File        :   soc_top.lvsrpt.cls
#####  Top Cell                      :   soc_top  <vs>  soc_top
#####  
#####  Run Result                    :   MATCH
#####  
#####  Run Summary                   :   [INFO]  ERC Results: Empty
#####                                :   [INFO]  Extraction Clean
#####                                :   [INFO]  Cells Have Been Blackboxed
#####                                :   [INFO]  Some Sections Have Been Truncated
#####                                :   [INFO]  Unconnected Corresponding Top Cell Pin(s) Exists
#####  
#####  Layout Design                 :   /home/s23521043/rv32i-phuc/pnr/run_pv_stream_v2_12/soc_top_pv.gds (gdsii)
#####  Layout File                   :   svdb/soc_top.net (cdl)
#####  Schematic File                :   /home/eda/library/cadence/gsclib045_all_v4.7/gsclib045/cdl/gsclib045.cdl (cdl)
#####  Schematic File                :   source_lvs.v (verilog)
#####  Rules File                    :   /home/s23521043/rv32i-phuc/pnr/run_pv_lvs_v2_12/rules.pvl
#####  Pin Swap File                 :   soc_top.lvsrpt.cps
#####  
#####  Extraction CPU Time           :   0h 1m 24s - (84s)
#####  Extraction Exec Time          :   0h 1m 26s - (86s)
#####  Extraction Peak Memory Usage  :   211.00MB
#####  NVN CPU Time                  :   0h 0m 12s - (12s)               
#####  NVN Exec Time                 :   0h 0m 13s - (13s)               
#####  NVN Peak Memory Usage         :   701.64MB
#####  LVS Total CPU Time            :   0h 1m 36s - (96s)               
#####  LVS Total Exec Time           :   0h 1m 39s - (99s)               
#####  LVS Total Peak Memory Usage   :   701.64MB
#####  
##############################################################################################################


##############################################################################################################
#
#                                            CELL MATCH STATISTICS                                            
#
##############################################################################################################

Cell Statistic Descriptions                  | Count
---------------------------------------------+----------
Cells matched                                |         2
Cells expanded                               |         0
Cells not run                                |         0
Cells which mismatch                         |         0
---------------------------------------------+----------
Total                                        |         2


Cell Statistic Detail                        | Count
---------------------------------------------+----------
Cells with parameter mismatches              |         0
Cells with mismatched instance subtypes      |         0
Cells that have been blackboxed              |         1


##############################################################################################################
#
#                                             CELL MATCH SUMMARY                                              
#
##############################################################################################################

                  |     Initial Pins     |     Compare Pins     |            | 
Cell              |   lay    :    sch    |   lay    :    sch    | Status     | Detail
------------------+----------+-----------+----------+-----------+------------+--------------
sram_2k_macro     |       79 :        79 |       79 :        79 | match      | black box
soc_top           |      109 :       109 |      109 :       109 | match      | truncated


##############################################################################################################
#
#                                                  LVS RULES                                                  
#
##############################################################################################################

Command Line LVS Rule Values
----------------------------

    schematic_primary                       soc_top {-source_top_cell soc_top}
    schematic_path                          source_lvs.v {-source_verilog source_lvs.v}
    schematic_format                        VERILOG {-source_verilog source_lvs.v}
    schematic_path                          /home/eda/library/cadence/gsclib045_all_v4.7/gsclib045/cdl/gsclib045.cdl
                                            {-source_verilog source_lvs.v}
    schematic_format                        CDL {-source_verilog source_lvs.v}

LVS Rules Given in the Rules File
---------------------------------

    layout_path                             /home/s23521043/rv32i-phuc/pnr/run_pv_stream_v2_12/soc_top_pv.gds
                                            gdsii
    layout_primary                          soc_top
    lvs_netlist                             yes -allow_inconsistent_model
    lvs_black_box                           sram_2k_macro -source_layout
                                             
    lvs_filter_option                       AG RC RE RG -source_layout
    lvs_reduce_device                       C ( g45cmim ) -parallel yes ...
    lvs_check_property                      MN ( g45n1svt ) l l -tolerance 0
    lvs_check_property                      MN ( g45n1svt ) w w -tolerance 0
    lvs_check_property                      MN ( g45n1hvt ) l l -tolerance 0
    lvs_check_property                      MN ( g45n1hvt ) w w -tolerance 0
    lvs_check_property                      MN ( g45n1lvt ) l l -tolerance 0
    lvs_check_property                      MN ( g45n1lvt ) w w -tolerance 0
    lvs_check_property                      MN ( g45n1nvt ) l l -tolerance 0
    lvs_check_property                      MN ( g45n1nvt ) w w -tolerance 0
    lvs_check_property                      MN ( g45n2svt ) l l -tolerance 0
    lvs_check_property                      MN ( g45n2svt ) w w -tolerance 0
    lvs_check_property                      MN ( g45n2nvt ) l l -tolerance 0
    lvs_check_property                      MN ( g45n2nvt ) w w -tolerance 0
    lvs_check_property                      MN ( g45ncap1 ) l l -tolerance 0
    lvs_check_property                      MN ( g45ncap1 ) w w -tolerance 0
    lvs_check_property                      MN ( g45ncap2 ) l l -tolerance 0
    lvs_check_property                      MN ( g45ncap2 ) w w -tolerance 0
    lvs_check_property                      MP ( g45p1svt ) l l -tolerance 0
    lvs_check_property                      MP ( g45p1svt ) w w -tolerance 0
    lvs_check_property                      MP ( g45p1hvt ) l l -tolerance 0
    lvs_check_property                      MP ( g45p1hvt ) w w -tolerance 0
    lvs_check_property                      MP ( g45p1lvt ) l l -tolerance 0
    lvs_check_property                      MP ( g45p1lvt ) w w -tolerance 0
    lvs_check_property                      MP ( g45p2svt ) l l -tolerance 0
    lvs_check_property                      MP ( g45p2svt ) w w -tolerance 0
    lvs_check_property                      MP ( g45pcap1 ) l l -tolerance 0
    lvs_check_property                      MP ( g45pcap1 ) w w -tolerance 0
    lvs_check_property                      MP ( g45pcap2 ) l l -tolerance 0
    lvs_check_property                      MP ( g45pcap2 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm1 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm1 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm2 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm2 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm3 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm3 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm4 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm4 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm5 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm5 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm6 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm6 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm7 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm7 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm8 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm8 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm9 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm9 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm10 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm10 ) l l -tolerance 0
    lvs_check_property                      R ( g45rm11 ) w w -tolerance 0
    lvs_check_property                      R ( g45rm11 ) l l -tolerance 0
    lvs_check_property                      R ( g45rsnd ) w w -tolerance 0
    lvs_check_property                      R ( g45rsnd ) l l -tolerance 0
    lvs_check_property                      R ( g45rnsnd ) w w -tolerance 0
    lvs_check_property                      R ( g45rnsnd ) l l -tolerance 0
    lvs_check_property                      R ( g45rsnp ) w w -tolerance 0
    lvs_check_property                      R ( g45rsnp ) l l -tolerance 0
    lvs_check_property                      R ( g45rnsnp ) w w -tolerance 0
    lvs_check_property                      R ( g45rnsnp ) l l -tolerance 0
    lvs_check_property                      R ( g45rspd ) w w -tolerance 0
    lvs_check_property                      R ( g45rspd ) l l -tolerance 0
    lvs_check_property                      R ( g45rnspd ) w w -tolerance 0
    lvs_check_property                      R ( g45rnspd ) l l -tolerance 0
    lvs_check_property                      R ( g45rspp ) w w -tolerance 0
    lvs_check_property                      R ( g45rspp ) l l -tolerance 0
    lvs_check_property                      R ( g45rnspp ) w w -tolerance 0
    lvs_check_property                      R ( g45rnspp ) l l -tolerance 0
    lvs_check_property                      R ( g45rnws ) w w -tolerance 0
    lvs_check_property                      R ( g45rnws ) l l -tolerance 0
    lvs_check_property                      R ( g45rnwo ) w w -tolerance 0
    lvs_check_property                      R ( g45rnwo ) l l -tolerance 0
    lvs_check_property                      D ( g45nd1svt ) A A -tolerance 0
    lvs_check_property                      D ( g45nd1svt ) P P -tolerance 0
    lvs_check_property                      D ( g45nd1lvt ) A A -tolerance 0
    lvs_check_property                      D ( g45nd1lvt ) P P -tolerance 0
    lvs_check_property                      D ( g45nd1hvt ) A A -tolerance 0
    lvs_check_property                      D ( g45nd1hvt ) P P -tolerance 0
    lvs_check_property                      D ( g45nd1nvt ) A A -tolerance 0
    lvs_check_property                      D ( g45nd1nvt ) P P -tolerance 0
    lvs_check_property                      D ( g45nd2svt ) A A -tolerance 0
    lvs_check_property                      D ( g45nd2svt ) P P -tolerance 0
    lvs_check_property                      D ( g45nd2nvt ) A A -tolerance 0
    lvs_check_property                      D ( g45nd2nvt ) P P -tolerance 0
    lvs_check_property                      D ( g45pd1svt ) A A -tolerance 0
    lvs_check_property                      D ( g45pd1svt ) P P -tolerance 0
    lvs_check_property                      D ( g45pd1lvt ) A A -tolerance 0
    lvs_check_property                      D ( g45pd1lvt ) P P -tolerance 0
    lvs_check_property                      D ( g45pd1hvt ) A A -tolerance 0
    lvs_check_property                      D ( g45pd1hvt ) P P -tolerance 0
    lvs_check_property                      D ( g45pd2svt ) A A -tolerance 0
    lvs_check_property                      D ( g45pd2svt ) P P -tolerance 0
    lvs_check_property                      Q ( g45vpnp2 ) A A -tolerance 0
    lvs_check_property                      Q ( g45vpnp5 ) A A -tolerance 0
    lvs_check_property                      Q ( g45vpnp10 ) A A -tolerance 0
    lvs_check_property                      Q ( g45vnpn2 ) A A -tolerance 0
    lvs_check_property                      Q ( g45vnpn5 ) A A -tolerance 0
    lvs_check_property                      Q ( g45vnpn10 ) A A -tolerance 0
    lvs_check_property                      C ( g45cmim ) l l -tolerance 0
    lvs_check_property                      C ( g45cmim ) w w -tolerance 0
    lvs_check_property                      L ( g45inda ) width width -tolerance 0
    lvs_check_property                      L ( g45inda ) space space -tolerance 0
    lvs_check_property                      L ( g45inda ) nr nr -tolerance 0
    lvs_check_property                      L ( g45inda ) rad rad -tolerance 0
    lvs_check_property                      L ( g45inds ) width width -tolerance 0
    lvs_check_property                      L ( g45inds ) space space -tolerance 0
    lvs_check_property                      L ( g45inds ) nr nr -tolerance 0
    lvs_check_property                      L ( g45inds ) rad rad -tolerance 0
    lvs_report_file                         soc_top.lvsrpt
    lvs_map_device                          M ( g45n1svt ) MN ( g45n1svt ) -source_layout
    lvs_map_device                          M ( g45n1hvt ) MN ( g45n1hvt ) -source_layout
    lvs_map_device                          M ( g45n1lvt ) MN ( g45n1lvt ) -source_layout
    lvs_map_device                          M ( g45n1nvt ) MN ( g45n1nvt ) -source_layout
    lvs_map_device                          M ( g45n2svt ) MN ( g45n2svt ) -source_layout
    lvs_map_device                          M ( g45n2nvt ) MN ( g45n2nvt ) -source_layout
    lvs_map_device                          M ( g45p1svt ) MP ( g45p1svt ) -source_layout
    lvs_map_device                          M ( g45p1hvt ) MP ( g45p1hvt ) -source_layout
    lvs_map_device                          M ( g45p1lvt ) MP ( g45p1lvt ) -source_layout
    lvs_map_device                          M ( g45p2svt ) MP ( g45p2svt ) -source_layout
    unit                                    -length u
    input_scale                             2000
    text_depth                              -primary

Default LVS Rule Values
-----------------------

    lvs_abort                               -softchk no
    lvs_abort                               -supply_error no
    lvs_abort                               -check_device_for_property_rule no
    lvs_abort                               -missing_hcell no
    lvs_abort                               -erc_error yes
    lvs_abort                               -inconsistent_reduction yes
    layout_case_sensitive                   no
    layout_format                           gdsii
    // layout_cpf_file                       
    // schematic_cpf_file                    
    schematic_case_sensitive                no
    // hcell_file                            
    // hcell                                 
    // lvs_exclude_hcell                     
    // lvs_gen_hcells                        
    // lvs_delete_cell                       
    lvs_push_devices                        yes
    lvs_push_devices_properties             no
    lvs_netlist                             yes -substrate_comment
    lvs_netlist                             yes -box_contents
    lvs_netlist                             yes -unnamed_box_pins
    lvs_netlist                             yes -properties_comment
    // lvs_write_netlist                     
    // lvs_write_netlist_reduced             
    // lvs_delete_cell_pin                   
    // lvs_interposer                        
    lvs_spice                               yes -allow_floating_pins
    lvs_spice                               yes -allow_duplicate_subcircuit_names
    lvs_spice                               no  -conditional_ldd
    lvs_spice                               no  -prefer_pins
    lvs_spice                               no  -override_globals
    lvs_spice                               no  -redefine_param
    lvs_spice                               no  -replicate_devices
    lvs_spice                               no  -replicate_devices_enhanced
    lvs_spice                               yes -slash_is_space
    lvs_spice                               yes -keep_back_slash
    lvs_spice                               no  -allow_unquoted_strings
    lvs_spice                               no  -allow_inline_parameters
    lvs_spice                               no  -calculate_mos_area
    lvs_spice                               no  -strict_wl
    lvs_spice                               no  -cull_primitive_subcircuits
    lvs_spice                               no  -ignore_option_scale
    lvs_spice                               no  -show_neg_param_warning
    lvs_spice                               no  -scale_x_parameters
    lvs_spice                               yes -strict_subckts_order
    lvs_spice                               no -ignore_higher_include_for_inst_master
    // lvs_spice_option                      
    lvs_reverse_wl                          no
    // lvs_spice_multiplier_name             
                                             
    lvs_compare_case                        no
    lvs_cname                               no  -cell
    lvs_cname                               yes -pin
    lvs_cname                               yes -net
    lvs_cname                               no  -instance
    lvs_non_user_name                       -port "^[0-9]+$"
    lvs_non_user_name                       -net  "^[0-9]+$"
    // lvs_non_user_name                    -instance 
    lvs_out_of_range_exclude_zero           no
    // lvs_group_models                      
    lvs_strict_subtypes                     no
    lvs_exact_subtypes                      no
    lvs_preserve_box_ports                  no
    // lvs_cpoint                            
    // lvs_power_name                        
    // lvs_ground_name                       
    // lvs_cell_list                         
    // lvs_device_type                       
    lvs_auto_pin_swap                       yes -swap_threshold 4000000
    lvs_swap_non_cpoint_pins                yes
    // lvs_swap_pins                         
    lvs_all_cap_pins_swappable              no
    lvs_builtin_device_pin_swap             yes
    // lvs_join_nets                         
    lvs_ignore_ports                        no
    lvs_compare_port_names                  no
    lvs_find_shorts                         no
    lvs_global_sigs_are_ports               yes
    lvs_discard_pins                        no
    lvs_break_ambig_max                     32
    lvs_filter                              no  -bipolar
    lvs_filter                              no  -capacitors
    lvs_filter                              no  -diodes
    lvs_filter                              no  -mos
    lvs_filter                              no  -resistors
    // lvs_filter_device                     
    // lvs_filter_device_keep_net            
    lvs_reduction_priority                  -parallel
    lvs_reduce_split_gates                  yes
    lvs_derive_logic                        yes -sram
    lvs_derive_logic                        no  -dram
    lvs_derive_logic                        no  -rom
    lvs_recognize_gates                     -all  
    // lvs_recognize_gates_tolerance         
    lvs_reduce                              yes -parallel_bipolar
    lvs_reduce                              yes -parallel_caps
    lvs_reduce                              yes -series_caps
    lvs_reduce                              yes -parallel_diodes
    lvs_reduce                              no  -series_diodes
    lvs_reduce                              yes -parallel_mos
    lvs_reduce                              no  -series_mos
    lvs_reduce                              yes -parallel_resistors
    lvs_reduce                              yes -series_resistors
    // lvs_reduce_do_not_merge               
    lvs_expand_on_device_climbing           no
    lvs_expand_unbalanced_cells             yes
    lvs_expand_cell_on_error                no
    // lvs_check_all_properties_by_name      
    // lvs_property_map                      
    // lvs_transfer_property                 
    lvs_report_max                          50 -mismatched_net_limit 100
    lvs_warn_max                            50
    lvs_inconsistent_reduction_threshold    1000000
    // lvs_report_opt                        
    lvs_report_units                        yes
    // lvs_short_equivalent_nodes            
    lvs_keep_data                           no
    lvs_keep_source_cells                   no
    lvs_create_match_db                     no
    unit                                    -resistance ohm
    unit                                    -capacitance pf
    lvs_verilog_bus_map_by_position         no
    lvs_verilog_keep_backslash              no
    lvs_verilog_detect_buses                no
    lvs_do_not_normalize                    no
    // lvs_generic_device                    
    virtual_connect                         no  -colon
    virtual_connect                         yes -semicolon_as_colon
    virtual_connect                         -depth primary
    // virtual_connect                      -name 
    virtual_connect                         no -report
    virtual_connect                         no -incremental
    lvs_preserve_parameterized_cells        no
    lvs_check_color                         no
    // lvs_schematic_color_path              
    // lvs_assign_conflict_layer             
    // lvs_conflict_layer_check             
    lvs_check_color_label                   no
    // lvs_preserve_cells                    
    port                                    -depth -primary
    lvs_high_shorts_max                     10000000

Effective LVS Rule Values
-------------------------

    lvs_swap_non_cpoint_pins                yes -unbound_pin_threshold 10000
    lvs_filter_option                       AG RC RE RG -source
    lvs_filter_option                       AG RC RE RG -layout


##############################################################################################################
#
#                                               CELL COMPARISON                                               
#
##############################################################################################################

                              +------------------------------------------------+
                              |                                                |
                              |        ------->>>   MATCH   <<<-------         |
                              |                                                |
                              |             soc_top  <vs>  soc_top             |
                              |                                                |
                              |                                                |
                              +------------------------------------------------+
                              | * Some sections truncated                      |
                              +------------------------------------------------+

+===[soc_top]=================================================================================================
|                                                 STATISTICS                                                  
+=============================================================================================================


                  |          Original          |          Filtered          |         Reduced          
Cell              |     lay      :     sch     |     lay      :     sch     |     lay     :    sch
------------------+--------------+-------------+--------------+-------------+-------------+------------
MP [4 pins]       |              :             |              :             |             :            
 MP(G45P1SVT)     |     *184,505 :     149,439 |     *184,505 :     149,439 |      66,745 :      66,745
 MP:ParMos2#1     |            - :           - |            - :           - |      13,712 :      13,712
 MP:ParMos3#1 .  .|.  .  .  .  - :.  .  .  . - |.  .  .  .  - :.  .  .  . - |.  .   1,475 :.  .   1,475
 MP:SerMos2#1     |            - :           - |            - :           - |      18,732 :      18,732
 MP:SerMos3#1 .  .|.  .  .  .  - :.  .  .  . - |.  .  .  .  - :.  .  .  . - |.  .   8,834 :.  .   8,834
 MP:SerMos4#1     |            - :           - |            - :           - |       3,502 :       3,502
 MP:SerMos5#1 .  .|.  .  .  .  - :.  .  .  . - |.  .  .  .  - :.  .  .  . - |.  .  .  313 :.  .  .  313
 MP:SerMos6#1     |            - :           - |            - :           - |         280 :         280
MN [4 pins]   .  .|.  .  .  .  . :.  .  .  .   |.  .  .  .  . :.  .  .  .   |.  .  .  .   :.  .  .  .  
 MN(G45N1SVT)     |     *184,092 :     149,439 |     *184,092 :     149,439 |      52,409 :      52,409
 MN:ParMos2#1 .  .|.  .  .  .  - :.  .  .  . - |.  .  .  .  - :.  .  .  . - |.  .   3,987 :.  .   3,987
 MN:ParMos3#1     |            - :           - |            - :           - |       1,429 :       1,429
 MN:SerMos2#1 .  .|.  .  .  .  - :.  .  .  . - |.  .  .  .  - :.  .  .  . - |.  .  31,097 :.  .  31,097
 MN:SerMos3#1     |            - :           - |            - :           - |       9,106 :       9,106
 MN:SerMos4#1 .  .|.  .  .  .  - :.  .  .  . - |.  .  .  .  - :.  .  .  . - |.  .   1,336 :.  .   1,336
 MN:SerMos5#1     |            - :           - |            - :           - |         113 :         113
 MN:SerMos6#1     |            - :           - |            - :           - |          30 :          30
sram_2k_macro     |            8 :           8 |            8 :           8 |           8 :           8
------------------+--------------+-------------+--------------+-------------+-------------+------------
Total             |      368,605 :     298,886 |      368,605 :     298,886 |     213,108 :     213,108
==================+==============+=============+==============+=============+=============+============
Pins              |              :             |              :             |         109 :         109
Nets              |              :             |              :             |      72,264 :      72,264
==================+==============+=============+==============+=============+=============+============

+===[soc_top]=================================================================================================
|                                      DEVICES REMOVED DURING REDUCTION                                       
+=============================================================================================================


                  |       Parallel       |      Series       |      Split Gate      |     Deleted Nets     
Cell              |    lay     :   sch   |   lay   :   sch   |    lay     :   sch   |    lay     :   sch
------------------+------------+---------+---------+---------+------------+---------+------------+---------
MP [4 pins]       |            :         |         :         |            :         |            :         
 MP(G45P1SVT)     |     29,155 :       - |       - :       - |      5,911 :       - |      3,064 :        0
MN [4 pins]       |            :         |         :         |            :         |            :         
 MN(G45N1SVT)     |     22,251 :       - |       - :       - |     12,402 :       - |      6,365 :        0
------------------+------------+---------+---------+---------+------------+---------+------------+---------

+===[soc_top]=================================================================================================
|                                           INITIAL CORRESPONDENCES                                           
+====================================================================================================truncated

Type | Name
-----+--------------------------------------------------------------------------------------------------------
Pin  | clk gpio_i[0] gpio_i[10] gpio_i[11] gpio_i[12] gpio_i[13] gpio_i[14] gpio_i[15] gpio_i[16] gpio_i[17]
     | gpio_i[18] gpio_i[19] gpio_i[1] gpio_i[20] gpio_i[21] gpio_i[22] gpio_i[23] gpio_i[24] gpio_i[25]
     | gpio_i[26] gpio_i[27] gpio_i[28] gpio_i[29] gpio_i[2] gpio_i[30] gpio_i[31] gpio_i[3] gpio_i[4]
     | gpio_i[5] gpio_i[6] gpio_i[7] gpio_i[8] gpio_i[9] gpio_o[0] gpio_o[10] gpio_o[11] gpio_o[12] gpio_o[13]
     | gpio_o[14] gpio_o[15] gpio_o[16] gpio_o[17] gpio_o[18] gpio_o[19] gpio_o[1] gpio_o[20] gpio_o[21]
     | gpio_o[22] gpio_o[23] gpio_o[24]


++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
++++++ Section truncated to 50 issues, adjust this using the lvs_report_max rule +++++++++++++++++++++++++++++
++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++


##############################################################################################################
#
#                                                END OF REPORT                                                
#
##############################################################################################################

