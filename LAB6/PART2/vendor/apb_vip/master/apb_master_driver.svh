/*--------------------------------------------------------------
 *  File Name 	: apb_master_driver.svh
 *  Title 		: APB master driver class 	
 *  Author		: sefaveske@gmail.com	
 *  Date		: 08/19/2018
 *
 *               ##     ####   #    #
 *              #  #   #       #    #
 *             #    #   ####   #    #
 *             ######       #  #    #
 *             #    #  #    #   #  #
 *             #    #   ####     ##
 * ------------------------------------------------------------*/

class apb_master_driver extends uvm_driver#(apb_master_seq_item);
	`uvm_component_utils(apb_master_driver)
	
	virtual apb_if 			vif;
	apb_master_seq_item 	m_apb_master_seq_item;
	localparam int MAX_READY_CYCLES = 64;
		
	//--------------------------------------------------------------------
	//	Methods
	//--------------------------------------------------------------------	
	extern function new(string name = "apb_master_driver", uvm_component parent = null);
	extern virtual function void build_phase(uvm_phase phase);
	extern virtual task run_phase(uvm_phase phase);
	extern virtual task wait_for_reset();
	extern virtual task get_and_drive();
	extern virtual task init_signals();
endclass

// Function: new
// Definition: class constructor
function apb_master_driver::new(string name = "apb_master_driver", uvm_component parent = null);
	super.new(name, parent);
endfunction: new	
	
// Function: build_phase
// Definition: standard uvm_phase
function void apb_master_driver::build_phase(uvm_phase phase);
	super.build_phase(phase);
	if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif) || vif == null) begin
		`uvm_fatal(get_full_name(), "No virtual interface specified for apb_master_driver")
	end 
	
endfunction: build_phase	
	
// Task: run_phase
// Definition: standard uvm_phase	
task apb_master_driver::run_phase(uvm_phase phase);
	super.run_phase(phase);
			
	init_signals();
	wait_for_reset();
	get_and_drive();
	
endtask
	
// Task: get_and_drive
// Definition: this task select the transfer type
task apb_master_driver::get_and_drive();
	bit completed;

	forever begin
		// get_next_item returns the sequence's request object, not a copy.
		seq_item_port.get_next_item(m_apb_master_seq_item);
		wait_for_reset();
		if (m_apb_master_seq_item.delay < 0)
			`uvm_fatal("APB_DELAY", "APB item delay must not be negative")
		repeat (m_apb_master_seq_item.delay) @(negedge vif.PCLK);

		// SETUP: change master outputs away from the DUT's sampling edge.
		@(negedge vif.PCLK);
		if (vif.PRESET_N !== 1'b1)
			`uvm_fatal("APB_RESET", "Reset asserted before APB SETUP")
		vif.PSEL = 1'b1;
		vif.PENABLE = 1'b0;
		vif.PADDR = m_apb_master_seq_item.addr;
		vif.PWRITE = (m_apb_master_seq_item.apb_tr == apb_master_seq_item::WRITE);
		vif.PWDATA = vif.PWRITE ? m_apb_master_seq_item.data : '0;

		// ACCESS: all transfer fields remain stable until a ready handshake.
		@(negedge vif.PCLK);
		vif.PENABLE = 1'b1;
		completed = 1'b0;
		for (int ready_cycle = 0; ready_cycle < MAX_READY_CYCLES; ready_cycle++) begin
			@(posedge vif.PCLK);
			if (vif.PRESET_N !== 1'b1)
				`uvm_fatal("APB_RESET", "Reset asserted during an APB transfer")
			if (vif.PREADY === 1'b1) begin
				// Sample PRDATA at the actual APB completion edge. Returning
				// it in the same request makes it available after finish_item.
				if (m_apb_master_seq_item.apb_tr == apb_master_seq_item::READ)
					m_apb_master_seq_item.data = vif.PRDATA;
				completed = 1'b1;
				break;
			end
		end
		if (!completed)
			`uvm_fatal("APB_TIMEOUT", $sformatf("PREADY did not assert within %0d cycles at address 0x%04h",
												 MAX_READY_CYCLES, m_apb_master_seq_item.addr))

		// Finish ACCESS on a falling edge, leaving a clean IDLE cycle.
		@(negedge vif.PCLK);
		init_signals();
		`uvm_info("APB_MASTER_DRIVER", m_apb_master_seq_item.convert2string(), UVM_HIGH)
		seq_item_port.item_done();
	end
endtask


// Task: wait_for_reset
// Description: This class is used to wait reset signal.
task apb_master_driver::wait_for_reset ();
	// PRESET_N is active low: wait for reset release, not assertion.
	wait (vif.PRESET_N === 1'b1);
endtask

// Task: init_signals
// Description: This class is used give initial value to apb master signals.
task apb_master_driver::init_signals();
	vif.PSEL = 1'b0;
	vif.PWRITE = 1'b0;
	vif.PENABLE = 1'b0;
	vif.PADDR = '0;
	vif.PWDATA = '0;
endtask	



