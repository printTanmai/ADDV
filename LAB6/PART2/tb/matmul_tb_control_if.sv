`timescale 1ns/1ps

// Coordinates the UVM test with the module-side matrix tasks.
interface matmul_tb_control_if(input logic PCLK, PRESETn);
    string case_name;
    bit expected_exception;
    int base_a, base_b, base_c, sa, sb, sc;
    bit try_busy_writes;
    logic [15:0] flags_value;

    bit load_request = 0;
    bit load_done = 0;
    bit check_request = 0;
    bit check_done = 0;

    int accepted_jobs, completed_jobs, run_count, checked_elements;
    int zero_sign_equivalences;
    logic saw_live_exception;
    logic core_exception;

    // Hold case settings until the matrix loader acknowledges completion.
    task automatic load_case(
        input string name,
        input bit exception,
        input int basea, baseb, basec, stridea, strideb, stridec,
        input bit busytest
    );
        @(negedge PCLK);
        case_name = name;
        expected_exception = exception;
        base_a = basea;
        base_b = baseb;
        base_c = basec;
        sa = stridea;
        sb = strideb;
        sc = stridec;
        try_busy_writes = busytest;
        load_request = 1;
        wait (load_done);
        @(negedge PCLK);
        load_request = 0;
        wait (!load_done);
    endtask

    task automatic check_case();
        @(negedge PCLK);
        check_request = 1;
        wait (check_done);
        @(negedge PCLK);
        check_request = 0;
        wait (!check_done);
    endtask
endinterface
