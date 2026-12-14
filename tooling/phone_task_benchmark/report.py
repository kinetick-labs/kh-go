#!/usr/bin/env python3
"""Compare task observations with the same single-call and run scenarios."""

import argparse
import csv
import hashlib
import io
import json
from pathlib import Path


METRICS = ("main_model_calls", "fast_model_calls", "main_tool_output_chars",
           "fast_observation_chars", "native_internal_output_chars", "elapsed_ms")
PHASES = ("main_model", "fast_model", "capture", "dispatch", "device_wait", "user_wait", "unallocated")


def integer(value, name, *, unknown=False):
    if value is None and unknown:
        return None
    if type(value) is not int or value < 0:
        raise ValueError(f"Invalid nonnegative integer: {name}")
    return value


def total(values):
    values = list(values)
    return None if any(value is None for value in values) else sum(values)


def same_file(left, right):
    return left.resolve() == right.resolve() or left.exists() and right.exists() and left.samefile(right)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--single", type=Path, required=True)
    parser.add_argument("--run", type=Path, required=True)
    parser.add_argument("--task-dir", type=Path, required=True)
    parser.add_argument("--output-prefix", type=Path, required=True)
    parser.add_argument("--single-time", type=Path, help="Actual single-route --time-accounting JSON")
    parser.add_argument("--run-time", type=Path, help="Actual run-route --time-accounting JSON")
    args = parser.parse_args()
    sources = {}

    def read(path):
        data = path.read_bytes()
        sources[str(path.resolve())] = hashlib.sha256(data).hexdigest()
        return data.decode("utf-8")

    def baseline(path):
        text = read(path)
        if text.splitlines()[0] != "# phone-device-benchmark-v2":
            raise ValueError(f"Unexpected baseline format: {path}")
        rows = {}
        reader = csv.DictReader((line for line in text.splitlines() if not line.startswith("#")), delimiter="\t")
        for row in reader:
            key = row["scenario"]
            if not key or key in rows:
                raise ValueError(f"Duplicate or empty scenario in {path}")
            values = {}
            for field in ("model_calls", "output_chars", "elapsed_ms", "wait_ms", "user_wait_ms"):
                raw = row[field]
                if not raw or not raw.isascii() or not raw.isdecimal():
                    raise ValueError(f"Invalid {field} in {path}: {key}")
                values[field] = int(raw)
            rows[key] = values
        if not rows:
            raise ValueError(f"Empty baseline: {path}")
        return rows

    try:
        single, run = baseline(args.single), baseline(args.run)
        tasks = {}
        task_paths = sorted(args.task_dir.glob("*/result.json"))
        for path in task_paths:
            result = json.loads(read(path))
            key = result["scenario"]
            if key != path.parent.name or key in tasks:
                raise ValueError(f"Duplicate or mismatched task scenario: {path}")
            if result.get("control") != "original_scenario" or "fixture_error" in result:
                raise ValueError(f"Negative controls and fixture errors are not comparison rows: {path}")
            counts = result["counts"]
            for field in METRICS:
                integer(counts[field], f"{key}/{field}", unknown=field == "elapsed_ms")
            elapsed = counts["elapsed_ms"]
            if elapsed is not None and "device_clock_ms" in result["native"]:
                clock = integer(result["native"]["device_clock_ms"], f"{key}/device_clock_ms")
                if elapsed != clock:
                    raise ValueError(f"Task elapsed time and device clock disagree: {key}")
            if type(result["native"]["goal_verified"]) is not bool:
                raise ValueError(f"Missing goal verification: {key}")
            if result["native"]["goal_verified"] and result["native"]["assertion_failures"]:
                raise ValueError(f"Successful row retains a failed assertion: {key}")
            if counts["main_model_calls"] != len(result["main_mcp"]) or counts["fast_model_calls"] != len(result["dart"]["sends"]):
                raise ValueError(f"Request counters disagree with the recorded boundaries: {key}")
            names = [call["request"]["params"]["name"] for call in result["main_mcp"]]
            if "task" not in names:
                raise ValueError(f"No task was attempted: {key}")
            result["route"] = "task" if names == ["task"] else "+".join(names)
            tasks[key] = result
        if set(single) != set(run) or set(single) != set(tasks):
            raise ValueError("The three routes must contain exactly the same distinct scenario keys")
        if bool(args.single_time) != bool(args.run_time):
            raise ValueError("Provide both time-accounting inputs or neither")
        accounting = None
        if args.single_time:
            accounting = {"single": json.loads(read(args.single_time)), "run": json.loads(read(args.run_time)),
                          "task": {key: result["native"]["time_accounting_ms"] for key, result in tasks.items()}}
            for route, rows in accounting.items():
                if set(rows) != set(single):
                    raise ValueError(f"Time-accounting scenario keys do not match: {route}")
                for key, phases in rows.items():
                    if (route == "task" and phases is None
                            and tasks[key]["native"]["goal_verified"] is False
                            and tasks[key]["counts"]["elapsed_ms"] is None):
                        continue
                    if set(phases) != set(PHASES):
                        raise ValueError(f"Incomplete phase accounting: {route}/{key}")
                    for phase, value in phases.items():
                        integer(value, f"{route}/{key}/{phase}")
                    if route == "task":
                        native = tasks[key]["native"]
                        if sum(phases.values()) != native["device_clock_ms"] or phases["device_wait"] != native["wait_ms"]:
                            raise ValueError(f"Task phase ledger does not reconcile: {key}")
                        if phases["main_model"] + phases["fast_model"] != native["model_delay_ms"]:
                            raise ValueError(f"Task model-delay ledger does not reconcile: {key}")
                    else:
                        row = (single if route == "single" else run)[key]
                        if (sum(phases.values()), phases["device_wait"], phases["user_wait"]) != (row["elapsed_ms"], row["wait_ms"], row["user_wait_ms"]):
                            raise ValueError(f"Baseline phase ledger does not reconcile: {route}/{key}")

        outputs = [Path(str(args.output_prefix) + suffix) for suffix in (".tsv", ".md", ".sources.json")]
        inputs = [args.single, args.run, *task_paths, Path(__file__)]
        if args.single_time:
            inputs += [args.single_time, args.run_time]
        for index, output in enumerate(outputs):
            if any(same_file(output, path) for path in [*inputs, *outputs[:index]]):
                raise ValueError(f"An output aliases an input or another output: {output}")
        read(Path(__file__))

        keys = sorted(single)
        verified = [key for key in keys if tasks[key]["native"]["goal_verified"]]
        header = ["scenario", "goal_verified", "task_route", "single_main_calls", "run_main_calls",
                  "task_main_calls", "task_fast_calls", "single_output_utf16", "run_output_utf16",
                  "task_main_output_utf16", "task_fast_observation_utf16", "task_native_internal_utf16",
                  "single_elapsed_ms", "run_elapsed_ms", "task_elapsed_ms"]
        tsv = io.StringIO()
        tsv.write("# phone-task-benchmark-v1\n")
        writer = csv.writer(tsv, delimiter="\t", lineterminator="\n")
        writer.writerow(header)
        for key in keys:
            task, one, plan = tasks[key], single[key], run[key]
            c = task["counts"]
            writer.writerow([key, str(task["native"]["goal_verified"]).lower(), task["route"],
                             one["model_calls"], plan["model_calls"], c["main_model_calls"], c["fast_model_calls"],
                             one["output_chars"], plan["output_chars"], c["main_tool_output_chars"],
                             c["fast_observation_chars"], c["native_internal_output_chars"],
                             one["elapsed_ms"], plan["elapsed_ms"], c["elapsed_ms"]])

        def show(value):
            return "unknown" if value is None else str(value)

        def table(selected):
            rows = []
            for title, data in (("Step by Step", single), ("Conservative run", run)):
                rows.append([title, len(selected), sum(data[k]["model_calls"] for k in selected), 0,
                             sum(data[k]["output_chars"] for k in selected), 0,
                             sum(data[k]["elapsed_ms"] for k in selected)])
            rows.append(["task startup (with explicit fallback)", len(selected),
                         *[total(tasks[k]["counts"][field] for k in selected) for field in
                           ("main_model_calls", "fast_model_calls", "main_tool_output_chars", "fast_observation_chars", "elapsed_ms")]])
            return ["| Route | Scenario count | Primary-side requests | Fast-path requests | Primary-side body UTF-16 | Fast-path observation UTF-16 | Logical ms |",
                    "|---|---:|---:|---:|---:|---:|---:|",
                    *["| " + " | ".join(show(v) for v in row) + " |" for row in rows]]

        markdown = ["# Actual count for the task route", "",
                    "The main side is a script MCP request; the fast path is the production HTTP client.send. Devices and models are fixtures.",
                    "Main-side body counts the actual ToolOutput.text; fast-track observation counts the screens/collected_data in the actual request, and resends are counted again.",
                    "Both columns are UTF-16 and do not include the full prompt, wrapper, images, or token. The internal native body is only an auxiliary column in the TSV.",
                    "Logical time includes declared model latency, device events, and real gate paths; it is not wall-clock or real-device time. Unknown times are left blank rather than converted to 0.", "",
                    "## All executed scenarios", "",
                    "Restricted rows also retain counts that have occurred; a short duration missing the necessary follow-up work cannot be interpreted as a gain.", "", *table(keys), "",
                    "## Strictly equivalent subset", "",
                    "All three routes use exactly the same set of scenario keys; only when all original assertions for task pass does it enter this table.", "", *table(verified), "",
                    "## Restricted scenarios", ""]
        for key in keys:
            if key not in verified:
                markdown += [f"- `{key}`: " + "; ".join(tasks[key]["native"]["assertion_failures"])]
        if len(verified) == len(keys):
            markdown.append("There are no restricted scenarios this time.")
        phase_totals = None
        if accounting is not None:
            markdown += ["", "## Actual Time Ledger of the Strictly Equivalent Subset", "",
                         "Each advance call accumulates the actual advanced logical milliseconds with mutually exclusive labels, not inferred by multiplying request count by a uniform delay.",
                         "Capture and dispatch remain declared fixture costs; unknown or unlabeled advances are kept as unallocated."]
            if any(tasks[key]["counts"]["elapsed_ms"] is None for key in verified):
                markdown += ["", "There are rows with unknown full elapsed; full time differences are not aggregated this time."]
            else:
                phase_totals = {route: {phase: sum(rows[key][phase] for key in verified) for phase in PHASES}
                                for route, rows in accounting.items()}
                markdown += ["", "| Actual ledger item | step ms | run ms | task startup ms | task − step | task − run |",
                             "|---|---:|---:|---:|---:|---:|"]
                labels = ("Main-side thinking", "Fast-mode thinking", "Device capture", "Action dispatch", "Device wait", "Confirmation and manual waiting", "Unassigned")
                for phase, label in zip(PHASES, labels):
                    a, b, c = [phase_totals[route][phase] for route in ("single", "run", "task")]
                    markdown.append(f"| {label} | {a} | {b} | {c} | {c-a:+d} | {c-b:+d} |")
                markdown += ["", "The total time per route equals the sum of these seven items. It describes the ledger delta for this run's fixed events and policy,",
                             "Changing model latency does not guarantee that waits, read counts, or routes remain unchanged."]
        evidence = {"input_sha256": sources, "all_scenarios": keys, "verified_scenarios": verified,
                    "unknown_elapsed_scenarios": [key for key in keys if tasks[key]["counts"]["elapsed_ms"] is None],
                    "verified_phase_totals_ms": phase_totals}
        outputs[0].parent.mkdir(parents=True, exist_ok=True)
        for path, value in zip(outputs, (tsv.getvalue(), "\n".join(markdown) + "\n", json.dumps(evidence, ensure_ascii=False, indent=2) + "\n")):
            path.write_text(value, encoding="utf-8")
        print(json.dumps({"executed": len(keys), "verified": len(verified), "outputs": [str(p) for p in outputs]}))
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
