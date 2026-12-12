// base_test.sv -- week-1 bring-up test: proves the UVM flow runs end to end.
// Later: build the env here and extend this class for every real test.
class base_test extends uvm_test;
  `uvm_component_utils(base_test)

  virtual apb_if  apb_vif;
  virtual uart_if uart_vif;

  function new(string name = "base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", apb_vif))
      `uvm_fatal("NOVIF", "apb_vif not set in config_db")
    if (!uvm_config_db#(virtual uart_if)::get(this, "", "uart_vif", uart_vif))
      `uvm_fatal("NOVIF", "uart_vif not set in config_db")
    // TODO(week 2): env = uart_env::type_id::create("env", this);
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    wait (apb_vif.presetn === 1'b1);
    repeat (10) @(posedge apb_vif.pclk);
    `uvm_info("BRINGUP", $sformatf("Reset released; txd idles at %0b", uart_vif.txd), UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass
