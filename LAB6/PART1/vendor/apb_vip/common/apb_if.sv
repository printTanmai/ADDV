/*--------------------------------------------------------------
 *  File Name 	: apb_if.sv
 *  Title 		: APB interface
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
`ifndef _APB_IF_
`define _APB_IF_
	
`include "apb_defines.svh"
interface apb_if(input bit PCLK, PRESET_N);
	
	logic [`ADDR_WIDTH-1:0] PADDR;
	logic [`DATA_WIDTH-1:0] PWDATA;
	logic [`DATA_WIDTH-1:0] PRDATA;
	
	logic 		PSEL;
	logic 		PENABLE;
	logic 		PWRITE;
	logic 		PREADY;
	
	
	// Match the driver timing convention: launch on falling edges and
	// observe a transfer at a rising edge. The supplied modports remain
	// available; the driver uses the raw pins with explicit edge controls.
	clocking master_cb @(negedge PCLK);
		default input #1step output #0;
		output PADDR, PSEL, PENABLE, PWRITE, PWDATA;
		input  PRDATA, PREADY;
	endclocking: master_cb
	
	// Part 1 uses only the master agent. Do not declare a slave clocking
	// block with PRDATA/PREADY outputs here: the real DUT already drives
	// these responses through the top-level continuous connections.
	
	modport master(	input  PCLK, PRDATA, PREADY,PRESET_N,
					output PADDR, PSEL, PENABLE, PWRITE, PWDATA	);
	
	modport slave(	input  PCLK, PADDR, PSEL, PENABLE, PWRITE, PWDATA,PRESET_N,
					output PRDATA, PREADY);
	
	
	//----------------------------------------------------
	// Check protocol properties. PRESET_N is active low.
	// These are the supplied VIP's APB protocol checks,
	// not the additional DUT-specific Lab 6 Part 3 checks.
	//----------------------------------------------------	
		
	property psel_valid;
		@(posedge PCLK) disable iff (!PRESET_N)
			!$isunknown({PSEL, PENABLE});
	endproperty: psel_valid

	apb_controls_known: assert property (psel_valid)
		else $error("APB: PSEL or PENABLE is unknown");

	// Every SETUP must be followed by ACCESS with stable address/control.
	property setup_to_stable_1;
		@(posedge PCLK) disable iff (!PRESET_N)
			(PSEL && !PENABLE) |=>
			(PSEL && PENABLE && $stable({PADDR, PWRITE}));
	endproperty
	
	apb_setup_to_access: assert property (setup_to_stable_1)
		else $error("APB: SETUP did not become ACCESS with stable address/control");
	
	// Write data must stay unchanged from SETUP to the ACCESS phase.
	property setup_to_stable_2;
		@(posedge PCLK) disable iff (!PRESET_N)
			(PSEL && !PENABLE && PWRITE) |=> $stable(PWDATA);
	endproperty
	
	apb_setup_write_data: assert property (setup_to_stable_2)
		else $error("APB: write data changed between SETUP and ACCESS");
	
	// PENABLE may only be asserted for a selected slave.
	property setup_to_stable_3;
		@(posedge PCLK) disable iff (!PRESET_N)
			PENABLE |-> PSEL;
	endproperty
	
	apb_enable_requires_select: assert property (setup_to_stable_3)
		else $error("APB: PENABLE asserted without PSEL");

	// A wait state extends ACCESS without changing the transfer fields.
	property write_transfer;
		@(posedge PCLK) disable iff (!PRESET_N)
			(PSEL && PENABLE && !PREADY) |=>
			(PSEL && PENABLE && $stable({PADDR, PWRITE}) &&
			 (!$past(PWRITE) || $stable(PWDATA)));
	endproperty	
	
	apb_hold_during_wait: assert property (write_transfer)
		else $error("APB: transfer changed during an ACCESS wait state");

	// Read data is required to be valid at a completed read, not earlier.
	property read_transfer;
		@(posedge PCLK) disable iff (!PRESET_N)
			(PSEL && PENABLE && !PWRITE && PREADY) |-> !$isunknown(PRDATA);
	endproperty
	
	apb_read_data_known: assert property (read_transfer)
		else $error("APB: PRDATA is unknown at read completion");

	// A completed transfer must end ACCESS, even for back-to-back traffic.
	property completed_transfer;
		@(posedge PCLK) disable iff (!PRESET_N)
			(PSEL && PENABLE && PREADY) |=> !PENABLE;
	endproperty
	apb_completion_to_setup_or_idle: assert property (completed_transfer)
		else $error("APB: ACCESS was not ended after a ready handshake");

	apb_read_completed: cover property (@(posedge PCLK) disable iff (!PRESET_N)
		PSEL && PENABLE && PREADY && !PWRITE);
	apb_write_completed: cover property (@(posedge PCLK) disable iff (!PRESET_N)
		PSEL && PENABLE && PREADY && PWRITE);
	
endinterface

`endif



