#!/usr/bin/env python3
"""Check baseline RTL/vector artifacts that Lab 6 Part 2 still reuses.

This deliberately checks source preservation, not simulation correctness.
RTL/vector hashes come from the user-supplied Lab 3 Part 4 archive. Three
inherited testbench blocks are compared after removing comments/whitespace
and the descriptor qualification needed to call them from a UVM sequence.
An optional --baseline path additionally compares against a local Lab 3 copy.
"""

import argparse
import hashlib
from pathlib import Path
import re
import sys


EXPECTED_FILES = {
    "rtl/apb_matmul_csr.sv": "ec850ab0bb27542f1db2681e644dfa9821b40fe6fabc8ed59e7b1b321c673e46",
    "rtl/lab3_apb_pkg.sv": "e4c519cda50d8b676a4b4d440bb7720459e0f3f72f7878fbd13df27d8d0aad23",
    "rtl/lab3_ram.sv": "4f77812156b80ade8f6046842dea0495960ead4bbc269b687b165659718176f3",
    "rtl/matmul_8x8_with_ram.sv": "3404a91ae1adf2cd2dfb271f4df7e1fd10e779d85a7a2e21732f9e65d60931cf",
    "rtl/matmul_apb_top.sv": "4ebff8103b010c5cee406377ca4878ad76a918842d133ff54db6bd2549c49168",
    "rtl/vendor/fp8_adder.sv": "0848aae2c9786b181f5741dc988740ef1448550413b1414306052ef4233a3a3f",
    "rtl/vendor/fp8_multiplier.sv": "d5c67e0876c2b9e37a5f1f465404fa5a880c69d3e4638bc36e3625dd5490668e",
    "vectors/all_ones_a.mem": "8958dd2280ac90bf8f45e83cf550ba4dd5c15ef0568de1dd4570591680c8132e",
    "vectors/all_ones_b.mem": "8958dd2280ac90bf8f45e83cf550ba4dd5c15ef0568de1dd4570591680c8132e",
    "vectors/all_ones_c.mem": "b834e0a8bb805aa5dc42f35625ac1eae7d2b9a4aa8716515dcf0c6c1fe8b1ace",
    "vectors/cross_tile_permutation_a.mem": "3d9e04627b9ccd1bade933424498fef1107165902622e462dc91dd169ceb2fcc",
    "vectors/cross_tile_permutation_b.mem": "7298991660a09fecf96dae6bab134f83b131477c1742d88ac5112c58310f7688",
    "vectors/cross_tile_permutation_c.mem": "0aa89991e8d22696baf7be6d0716e3d3d5fe82ad15f252cdc6090e56f7db6f11",
    "vectors/dense_signed_a.mem": "197b7cf047ef3791eaa8361a6066e16ff7156aa413483dfc5b50c2ef3b110f7d",
    "vectors/dense_signed_b.mem": "73c204ac9ebc79c15a912ad74c22d51895e3d9ac813499fcdb6958c2f838c564",
    "vectors/dense_signed_c.mem": "85cd173d3ff234d6e49d5bba9254fc0f0c0a71c9ee71fd442edd85195e100bd8",
    "vectors/finite_overflow_a.mem": "830a15d11bea618a447f279ade1d00f4600df3d7cf6893004ec2449e4680f1f7",
    "vectors/finite_overflow_b.mem": "830a15d11bea618a447f279ade1d00f4600df3d7cf6893004ec2449e4680f1f7",
    "vectors/finite_overflow_c.mem": "2da66ccbfbf6bd768e3bb388508c94cbd72ea793a8b8ccd02e32819307b9f007",
    "vectors/identity_varied_a.mem": "6370812bd2c79f0b6a96a85cb106063d6e7d8853f5f6d48fdc524e307f7472fd",
    "vectors/identity_varied_b.mem": "7298991660a09fecf96dae6bab134f83b131477c1742d88ac5112c58310f7688",
    "vectors/identity_varied_c.mem": "7298991660a09fecf96dae6bab134f83b131477c1742d88ac5112c58310f7688",
    "vectors/invalid_inf_zero_a.mem": "2da66ccbfbf6bd768e3bb388508c94cbd72ea793a8b8ccd02e32819307b9f007",
    "vectors/invalid_inf_zero_b.mem": "c50718f4f11455951654fa9f73972527baa9ab61e411a89e381185d116c4d6f0",
    "vectors/invalid_inf_zero_c.mem": "a5fa023207e58f08e0e9fb0f48101940fbe3fa76bed0e3b0110632f108e2384b",
    "vectors/manifest.json": "06505da5441aaf724352fb4d10757d8fea1b0dc4597a791fe6a940adeda202ef",
    "vectors/underflow_pulse_a.mem": "47d5bf4e9264c3cc4d92c56a8878604558ba43943c99e5f5988ee32ebfb89fd2",
    "vectors/underflow_pulse_b.mem": "47d5bf4e9264c3cc4d92c56a8878604558ba43943c99e5f5988ee32ebfb89fd2",
    "vectors/underflow_pulse_c.mem": "c50718f4f11455951654fa9f73972527baa9ab61e411a89e381185d116c4d6f0",
}

# RTL comparisons ignore comments and formatting so concise documentation edits
# do not weaken the check against changes to the actual design tokens.
EXPECTED_RTL_TOKENS = {
    "rtl/apb_matmul_csr.sv": "9c6d68824a6f733b247c380c3e6e5f1cc0685ab314391a2062179e9126c26d36",
    "rtl/lab3_apb_pkg.sv": "d3ee91024540c3b13a8edc924f4309044c944b4a7e13031c634d7ffc19e25adf",
    "rtl/lab3_ram.sv": "c4c9fade7f32a9f73dfb9df63fa649e553ce8998918892009043f0f5feae7e29",
    "rtl/matmul_8x8_with_ram.sv": "2ccdd005df4d789c689c9b1c06ae6dd216b8cea48c6549181ea3752647080475",
    "rtl/matmul_apb_top.sv": "26d008a84f82fef6f3ae851dd861644242ac8e9857828ed600314215a117150e",
    "rtl/vendor/fp8_adder.sv": "042f0c287cd0eb627e479e701acfe7323cb1d35ced8356108ad2deefaf0543d4",
    "rtl/vendor/fp8_multiplier.sv": "99e4dfe1f56b6e10adfdb1efb442e3a108e4780e8efea44290e7dc7093fa327d",
}

# Populated from the same original baseline, after the normalization below.
EXPECTED_BLOCKS = {
    "result_matches": "31032b1c4001135ae7ef7b81b77d6884afc46d360812fa6d832a8de25f5d8585",
    "load_matrices": "93ea64b9d621fdd823ab5f446e7699d79b71e66642ea01be411d647b3705b4d4",
    "C_readback_and_guard": "ed6e4598952feccfa588f31ea5377ec71396bd261ef2280df901081f601730ab",
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical_source(source):
    source = re.sub(r"/\*.*?\*/|//[^\n]*", "", source, flags=re.S)
    tokens = re.findall(r'"(?:\\.|[^"\\])*"|[^\s]', source)
    return "".join(tokens).encode("utf-8")


def canonical(block):
    # The RAM/checker logic keeps the same variables except that case
    # descriptors are now held in the control interface.
    block = re.sub(r"/\*.*?\*/|//[^\n]*", "", block, flags=re.S)
    for qualified, original in (
        ("ctrl.case_name", "name"),
        ("ctrl.base_c", "base_c"),
        ("ctrl.sc", "sc"),
    ):
        block = block.replace(qualified, original)
    # Keep string contents intact; only inter-token whitespace is ignored.
    tokens = re.findall(r'"(?:\\.|[^"\\])*"|[^\s]', block)
    return "".join(tokens).encode("utf-8")


def blocks(text):
    found = {}
    for name, pattern in (
        ("result_matches", r"\bfunction\s+automatic\s+logic\s+result_matches\b.*?\bendfunction\b"),
        ("load_matrices", r"\btask\s+automatic\s+load_matrices\b.*?\bendtask\b"),
        ("C_readback_and_guard", r"\bfor\s*\(\s*col\s*=\s*0\s*;.*?\$fatal\s*\(\s*1\s*,\s*\"Result drain wrote past the matrix\"\s*\)\s*;"),
    ):
        match = re.search(pattern, text, flags=re.S)
        if match is None:
            raise ValueError("Could not locate preserved block: " + name)
        found[name] = digest(canonical(match.group(0)))
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", type=Path, help="Optional original LAB3/PART4 directory")
    parser.add_argument("--print-baseline-digests", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    errors = []

    if args.print_baseline_digests:
        if args.baseline is None:
            parser.error("--print-baseline-digests requires --baseline")
        print(blocks((args.baseline / "tb/tb_matmul_apb.sv").read_text()))
        return 0

    for relative, expected in sorted(EXPECTED_FILES.items()):
        path = root / relative
        if not path.is_file():
            errors.append("Missing preserved file: " + relative)
            continue
        current = path.read_bytes()
        if relative in EXPECTED_RTL_TOKENS:
            current_signature = digest(canonical_source(current.decode("utf-8")))
            expected_signature = EXPECTED_RTL_TOKENS[relative]
        else:
            current_signature = digest(current)
            expected_signature = expected
        if current_signature != expected_signature:
            errors.append("Baseline content mismatch: " + relative)
        if args.baseline is not None:
            original = args.baseline / relative
            if not original.is_file():
                errors.append("Local baseline differs or is missing: " + relative)
            elif relative in EXPECTED_RTL_TOKENS:
                if canonical_source(original.read_text()) != canonical_source(current.decode("utf-8")):
                    errors.append("Local baseline differs or is missing: " + relative)
            elif original.read_bytes() != current:
                errors.append("Local baseline differs or is missing: " + relative)

    try:
        current_blocks = blocks((root / "tb/tb_matmul_uvm.sv").read_text())
        for name, expected in EXPECTED_BLOCKS.items():
            if current_blocks[name] != expected:
                errors.append("Preserved TB block changed: " + name)
        if args.baseline is not None:
            baseline_blocks = blocks((args.baseline / "tb/tb_matmul_apb.sv").read_text())
            for name in EXPECTED_BLOCKS:
                if current_blocks[name] != baseline_blocks[name]:
                    errors.append("Local baseline TB block differs: " + name)
    except (OSError, ValueError) as error:
        errors.append(str(error))

    if errors:
        for error in errors:
            print("FAIL: " + error, file=sys.stderr)
        return 1
    print("PASS: {} baseline RTL/vector files and 3 inherited checker blocks.".format(len(EXPECTED_FILES)))
    print("RTL token checks ignore comments and whitespace; vectors are checked byte-for-byte.")
    print("Static preservation check only; compile and simulate separately.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
