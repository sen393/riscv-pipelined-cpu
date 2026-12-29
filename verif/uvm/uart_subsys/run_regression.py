#!/usr/bin/env python3

import argparse
import re
import subprocess
from pathlib import Path


# ------------------------------------------------------------
# Regression configuration
# ------------------------------------------------------------

DIRECTED_TESTS = [
    ("uart_tx_test",          "UART_TX_TEST"),
    ("uart_rx_test",          "UART_RX_TEST"),
    ("uart_mmio_test",        "UART_MMIO_TEST"),
    ("uart_error_test",       "UART_ERROR_TEST"),
    ("uart_full_duplex_test", "UART_DUPLEX_TEST"),
    ("uart_reset_test",       "UART_RESET_TEST"),
    ("uart_boundary_test", "UART_BOUNDARY_TEST"),
]

RANDOM_SEEDS = [1, 67, 123, 2026]


# ------------------------------------------------------------
# Parse UVM report summary
# ------------------------------------------------------------

def parse_log(log_path, test_id):

    text = log_path.read_text(errors="replace")

    marker = "--- UVM Report Summary ---"

    if marker not in text:
        return {}, ["Missing UVM report summary"]

    summary = text.rsplit(marker, 1)[1]

    matches = re.findall(
        r"^\s*UVM_(INFO|WARNING|ERROR|FATAL)\s*:\s*(\d+)\s*$",
        summary,
        re.MULTILINE,
    )

    counts = {
        severity: int(count)
        for severity, count in matches
    }

    issues = []

    expected = {"INFO", "WARNING", "ERROR", "FATAL"}

    if set(counts) != expected or len(matches) != 4:
        issues.append("Incomplete UVM severity summary")

    for severity in ("WARNING", "ERROR", "FATAL"):

        if counts.get(severity, 0) != 0:
            issues.append(
                f"{counts[severity]} UVM_{severity}"
            )

    # Check that the test, run phase, and coverage completed
    for report_id in ("TEST_DONE", test_id, "UART_COV"):

        pattern = (
            r"^\s*\["
            + re.escape(report_id)
            + r"\]\s+[1-9]\d*\s*$"
        )

        if not re.search(pattern, summary, re.MULTILINE):
            issues.append(f"Missing report ID: {report_id}")

    # Detect VCS simulator errors that may not appear
    # in the UVM severity summary
    if re.search(
        r"^\s*(Error|Fatal)-\[[^\]]+\]",
        text,
        re.MULTILINE,
    ):
        issues.append("VCS error detected")

    return counts, issues


# ------------------------------------------------------------
# Execute one test
# ------------------------------------------------------------

def run_test(args, test, test_id, seed):

    run_name = f"{test}_seed_{seed}"

    log_path = args.log_dir / f"{run_name}.log"

    command = [
        str(args.sim.resolve()),
        f"+UVM_TESTNAME={test}",
        f"+ntb_random_seed={seed}",
        "-cm", args.cm,
        "-cm_dir", str(args.vdb),
        "-cm_name", run_name,
    ]

    issues = []

    with log_path.open("w") as log:

        try:

            result = subprocess.run(
                command,
                stdout=log,
                stderr=subprocess.STDOUT,
                timeout=args.timeout,
            )

            if result.returncode != 0:
                issues.append(
                    f"Simulator exit code {result.returncode}"
                )

        except subprocess.TimeoutExpired:
            issues.append("Simulation timed out")

        except OSError as exc:
            issues.append(f"Simulator launch failed: {exc}")

    counts, log_issues = parse_log(log_path, test_id)

    issues.extend(log_issues)

    passed = not issues

    print(
        f"{run_name:<39} "
        f"{'PASS' if passed else 'FAIL':<6} "
        f"W={counts.get('WARNING', '-'):<4} "
        f"E={counts.get('ERROR', '-'):<4} "
        f"F={counts.get('FATAL', '-'):<4}"
    )

    for issue in issues:
        print(f"  - {issue}")

    if not passed:
        print(f"  Log: {log_path}")

    return passed


# ------------------------------------------------------------
# Main regression
# ------------------------------------------------------------

def main():

    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--sim",
        type=Path,
        default=Path("./simv_uart_subsys"),
    )

    parser.add_argument(
        "--log-dir",
        type=Path,
        default=Path("uart_regression_logs"),
    )

    parser.add_argument(
        "--vdb",
        type=Path,
        default=Path("uart_subsys.vdb"),
    )

    parser.add_argument(
        "--cm",
        default="line+cond+tgl+fsm+branch+assert",
    )

    parser.add_argument(
        "--timeout",
        type=int,
        default=120,
    )

    args = parser.parse_args()

    args.log_dir.mkdir(parents=True, exist_ok=True)

    results = []

    print("\nUART Subsystem Regression")
    print("=" * 72)

    # Directed tests
    for test, test_id in DIRECTED_TESTS:

        results.append(
            run_test(args, test, test_id, seed=1)
        )

    # Constrained-random tests
    for seed in RANDOM_SEEDS:

        results.append(
            run_test(
                args,
                "uart_random_test",
                "UART_RANDOM_TEST",
                seed,
            )
        )

    passed = sum(results)
    failed = len(results) - passed

    print("=" * 72)
    print(f"Total:  {len(results)}")
    print(f"Passed: {passed}")
    print(f"Failed: {failed}")
    print(f"Logs:   {args.log_dir}")
    print(f"Result: {'PASS' if failed == 0 else 'FAIL'}")

    return 0 if failed == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())

