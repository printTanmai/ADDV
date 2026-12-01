/*--------------------------------------------------------------
 *  File Name 	: apb_master_monitor.svh
 *  Title 		: APB master monitor class 
 *  Author		: sefaveske@gmail.com	
 *  Date		: 08/19/2018
 *  
 *
 *               ##     ####   #    #
 *              #  #   #       #    #
 *             #    #   ####   #    #
 *             ######       #  #    #
 *             #    #  #    #   #  #
 *             #    #   ####     ##
 * ------------------------------------------------------------*/

`ifndef _APB_MASTER_MONITOR_
`define _APB_MASTER_MONITOR_

class apb_master_monitor extends uvm_monitor;
	`uvm_component_utils(apb_master_monitor)

	virtual apb_if vif;
	uvm_analysis_port#(apb_master_seq_item) ap;
	
	apb_master_seq_item tr;
	apb_master_config m_cfg;
	bit coverage_enabled = 0;
	
	//------------------------------------------
	// Cover Group(s)
	//------------------------------------------
	// APB_NO_COVERAGE removes only this optional covergroup for tools
	// without covergroup support. It does not disable monitor checking.
`ifndef APB_NO_COVERAGE
	covergroup apb_cov;
		option.per_instance = 1;
		OPCODE: coverpoint tr.apb_tr {
			bins WRITE = {1};
			bins READ = {0};
		}
	endgroup	
`endif
	
	//--------------------------------------------------------------------
	//	Methods
	//--------------------------------------------------------------------
	extern function new(string name , uvm_component parent );
	extern virtual function void build_phase(uvm_phase phase);
	extern virtual task run_phase(uvm_phase phase);
endclass


// Function: new
// Definition: class constructor
function apb_master_monitor::new(string name, uvm_component parent);
	super.new(name, parent);
	ap = new("ap", this);
`ifndef APB_NO_COVERAGE
	apb_cov = new();
`endif
endfunction: new

// Function: build_phase
// Definition: standard uvm_phase
function void apb_master_monitor::build_phase(uvm_phase phase);
	super.build_phase(phase);
	if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif) || vif == null) begin
		`uvm_fatal(get_full_name(), "No virtual interface specified for apb_master_monitor")
	end 
	if (uvm_config_db#(apb_master_config)::get(this, "", "apb_master_config", m_cfg)
		&& m_cfg != null)
		coverage_enabled = m_cfg.has_coverage;
		
endfunction: build_phase

// Task: run_phase
// Definition: standard uvm_phase	
task apb_master_monitor::run_phase(uvm_phase phase);
	forever begin
		@(posedge vif.PCLK);
		// Exactly one publication per completed APB transfer. SETUP and
		// ACCESS wait cycles must not create duplicate transactions.
		if (vif.PRESET_N === 1'b1 && vif.PSEL === 1'b1 &&
			vif.PENABLE === 1'b1 && vif.PREADY === 1'b1) begin
			tr = apb_master_seq_item::type_id::create("tr", this);
			tr.apb_tr = vif.PWRITE ? apb_master_seq_item::WRITE : apb_master_seq_item::READ;
			tr.addr = vif.PADDR;
			tr.data = vif.PWRITE ? vif.PWDATA : vif.PRDATA;
			tr.delay = 0; // Inter-transfer delay belongs to stimulus, not APB pins.
`ifndef APB_NO_COVERAGE
			if (coverage_enabled) apb_cov.sample();
`endif
			`uvm_info("APB_MASTER_MONITOR", tr.convert2string(), UVM_HIGH)
			ap.write(tr);
		end
	end
endtask


`endif
