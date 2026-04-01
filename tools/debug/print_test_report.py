from __future__ import annotations

import json
from pathlib import Path


REPORT_PATH = Path("/home/yuhui/Games/Iron_Doctrine/.logs/test_results.json")


def main() -> None:
    if not REPORT_PATH.exists():
        raise SystemExit(f"No test report found at {REPORT_PATH}")

    report = json.loads(REPORT_PATH.read_text(encoding="utf-8"))
    print("Iron Doctrine Test Report")
    print()
    print(f"Pass count: {report.get('pass_count', 0)}")
    print(f"Failure count: {report.get('failure_count', 0)}")
    print()
    print("Suite summary:")
    for suite_name in sorted(report.get("suite_counts", {}).keys()):
        summary = report["suite_counts"][suite_name]
        print(f"  {suite_name}: {summary.get('passed', 0)} passed / {summary.get('total', 0)} total")
    print()
    print("Test files:")
    for result in report.get("results", []):
        status = result.get("status", "unknown").upper()
        print(f"  {status:<6} {result.get('file', '')}")
        for failure in result.get("failures", []):
            print(f"         - {failure}")


if __name__ == "__main__":
    main()
