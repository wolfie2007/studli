#!/usr/bin/env python3
"""Small, dependency-free Flutter verification helper for app-engineering skill.

The helper reports what it actually found and preserves subprocess exit codes.
It never runs pub get, changes snapshots, modifies source files, or auto-fixes code.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

SKIP_DIRS = {
    ".git", ".dart_tool", ".flutter-plugins", ".idea", ".vscode",
    "build", "node_modules", "vendor", "Pods", "DerivedData", ".gradle",
}


def run_capture(args: list[str], cwd: Path, timeout: int = 20) -> dict[str, Any]:
    """Run a fixed, read-only inspection command and return captured evidence."""
    try:
        completed = subprocess.run(
            args,
            cwd=str(cwd),
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=timeout,
            check=False,
            shell=(os.name == "nt" and args[0] in {"git"}),
        )
        return {"returncode": completed.returncode, "output": completed.stdout.strip()}
    except (OSError, subprocess.TimeoutExpired) as exc:
        return {"returncode": None, "output": str(exc)}


def find_pubspecs(root: Path, max_depth: int = 5) -> list[Path]:
    found: list[Path] = []
    try:
        for base, dirs, files in os.walk(root):
            base_path = Path(base)
            rel = base_path.relative_to(root)
            depth = len(rel.parts)
            dirs[:] = [d for d in dirs if d not in SKIP_DIRS and not d.startswith(".")]
            if depth >= max_depth:
                dirs[:] = []
            if "pubspec.yaml" in files:
                found.append(base_path)
    except OSError:
        pass
    return sorted(set(found), key=lambda p: str(p).lower())


def choose_package(root: Path, package_arg: str | None) -> tuple[Path | None, list[Path], str | None]:
    packages = find_pubspecs(root)
    if package_arg:
        candidate = (root / package_arg).resolve()
        try:
            candidate.relative_to(root.resolve())
        except ValueError:
            return None, packages, "--package must point inside --root."
        if not (candidate / "pubspec.yaml").is_file():
            return None, packages, f"No pubspec.yaml found in package: {candidate}"
        return candidate, packages, None

    if (root / "pubspec.yaml").is_file():
        return root, packages, None
    if len(packages) == 1:
        return packages[0], packages, None
    if not packages:
        return None, packages, f"No pubspec.yaml found under {root} (searched up to 5 directory levels)."
    choices = "\n".join(f"  - {p.relative_to(root)}" for p in packages)
    return None, packages, "Multiple Flutter/Dart packages found. Select one with --package PATH:\n" + choices


def git_evidence(root: Path) -> dict[str, Any]:
    check = run_capture(["git", "rev-parse", "--show-toplevel"], root)
    if check["returncode"] != 0:
        return {"available": False, "reason": "The selected root is not inside a Git worktree."}
    return {
        "available": True,
        "worktree_root": check["output"],
        "status": run_capture(["git", "status", "--short"], root),
        "unstaged_diff_stat": run_capture(["git", "diff", "--stat"], root),
        "staged_diff_stat": run_capture(["git", "diff", "--cached", "--stat"], root),
    }


def count_pngs_without_generated_dirs(root: Path) -> int:
    count = 0
    for base, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS and not d.startswith(".")]
        count += sum(1 for name in files if name.lower().endswith(".png"))
    return count


def inspect(args: argparse.Namespace) -> int:
    root = Path(args.root).resolve()
    if not root.is_dir():
        print(f"ERROR: root directory does not exist: {root}", file=sys.stderr)
        return 2
    package, packages, error = choose_package(root, args.package)
    report: dict[str, Any] = {
        "command": "inspect",
        "root": str(root),
        "flutter_on_path": shutil.which("flutter"),
        "dart_on_path": shutil.which("dart"),
        "packages_found": [str(p.relative_to(root)) or "." for p in packages],
        "git": git_evidence(root),
    }
    if error:
        report["selection_error"] = error
    else:
        assert package is not None
        report["selected_package"] = str(package.relative_to(root)) or "."
        report["project_signals"] = {
            "lib_dir": (package / "lib").is_dir(),
            "test_dir": (package / "test").is_dir(),
            "test_dart_files": len(list((package / "test").rglob("*.dart"))) if (package / "test").is_dir() else 0,
            "integration_test_dir": (package / "integration_test").is_dir(),
            "integration_test_dart_files": len(list((package / "integration_test").rglob("*.dart"))) if (package / "integration_test").is_dir() else 0,
            "android_dir": (package / "android").is_dir(),
            "ios_dir": (package / "ios").is_dir(),
            "web_dir": (package / "web").is_dir(),
            "analysis_options": (package / "analysis_options.yaml").is_file(),
            "test_asset_png_count": sum(
                count_pngs_without_generated_dirs(p)
                for p in (package / "test", package / "integration_test")
                if p.is_dir()
            ),
            "has_workflows": (root / ".github" / "workflows").is_dir(),
        }
    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 2 if error else 0


def run_step(label: str, command: list[str], cwd: Path, timeout: int) -> dict[str, Any]:
    print(f"\n{'=' * 74}\nSTEP: {label}\nCWD:  {cwd}\nCMD:  {' '.join(command)}\n{'=' * 74}", flush=True)
    started = time.monotonic()
    try:
        # On Windows, Flutter/Dart commands commonly resolve to .bat shims.
        use_shell = os.name == "nt"
        if use_shell:
            # Arguments are generated internally from fixed command names/options, not raw user commands.
            command_text = subprocess.list2cmdline(command)
            completed = subprocess.run(command_text, cwd=str(cwd), shell=True, timeout=timeout, check=False)
        else:
            completed = subprocess.run(command, cwd=str(cwd), timeout=timeout, check=False)
        code: int | None = completed.returncode
        state = "PASS" if code == 0 else "FAIL"
        detail = None
    except subprocess.TimeoutExpired:
        code = None
        state = "TIMEOUT"
        detail = f"Timed out after {timeout} seconds."
    except OSError as exc:
        code = None
        state = "ERROR"
        detail = str(exc)
    elapsed = round(time.monotonic() - started, 2)
    print(f"\nSTEP_RESULT: {state}; exit_code={code}; elapsed_seconds={elapsed}" + (f"; detail={detail}" if detail else ""), flush=True)
    return {"label": label, "command": command, "cwd": str(cwd), "status": state, "exit_code": code, "elapsed_seconds": elapsed, "detail": detail}


def verify(args: argparse.Namespace) -> int:
    root = Path(args.root).resolve()
    if not root.is_dir():
        print(f"ERROR: root directory does not exist: {root}", file=sys.stderr)
        return 2
    package, packages, error = choose_package(root, args.package)
    if error or package is None:
        print(f"ERROR: {error}", file=sys.stderr)
        return 2
    flutter = shutil.which("flutter")
    if not flutter:
        print("ERROR: 'flutter' was not found on PATH. No checks were run.", file=sys.stderr)
        return 2

    results: list[dict[str, Any]] = []
    results.append(run_step("Flutter static analysis", ["flutter", "analyze"], package, args.timeout))

    test_dir = package / "test"
    if test_dir.is_dir() and any(test_dir.rglob("*_test.dart")):
        results.append(run_step("Flutter unit/widget tests", ["flutter", "test"], package, args.timeout))
    else:
        print("\nSTEP_RESULT: SKIP; no *_test.dart files found under test/; no test suite was executed.", flush=True)
        results.append({"label": "Flutter unit/widget tests", "status": "SKIP", "detail": "No *_test.dart files under test/."})

    if args.include_integration:
        integration_dir = package / "integration_test"
        if integration_dir.is_dir() and any(integration_dir.rglob("*.dart")):
            results.append(run_step("Flutter integration tests (device/environment dependent)", ["flutter", "test", "integration_test"], package, args.timeout))
        else:
            print("\nSTEP_RESULT: SKIP; --include-integration was requested but no Dart files were found under integration_test/.", flush=True)
            results.append({"label": "Flutter integration tests", "status": "SKIP", "detail": "No Dart files under integration_test/."})

    build_map = {
        "apk-debug": ["flutter", "build", "apk", "--debug"],
        "appbundle": ["flutter", "build", "appbundle"],
        "ios": ["flutter", "build", "ios", "--no-codesign"],
        "web": ["flutter", "build", "web"],
    }
    if args.build:
        build_command = build_map[args.build]
        results.append(run_step(f"Flutter build: {args.build}", build_command, package, args.timeout))

    failed = any(r.get("status") in {"FAIL", "TIMEOUT", "ERROR"} for r in results)
    report: dict[str, Any] = {
        "command": "verify",
        "root": str(root),
        "package": str(package.relative_to(root)) or ".",
        "results": results,
        "overall": "FAIL" if failed else ("PASS_WITH_SKIPS" if any(r.get("status") == "SKIP" for r in results) else "PASS"),
        "note": "Only listed commands were executed. No dependency install, auto-fix, snapshot update, or visual inspection is performed by this script.",
    }
    serialized = json.dumps(report, ensure_ascii=False)
    print("\n" + "=" * 74 + "\nAPP_ENGINEERING_RESULT=" + serialized, flush=True)
    if args.report:
        report_path = Path(args.report).resolve()
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Report written to: {report_path}")
    return 1 if failed else 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Inspect a Flutter project or run a non-mutating verification gate.")
    sub = parser.add_subparsers(dest="command", required=True)

    p_inspect = sub.add_parser("inspect", help="Report project structure, existing tests, tool availability, and git changes.")
    p_inspect.add_argument("--root", default=".", help="Repository/workspace root (default: current directory).")
    p_inspect.add_argument("--package", help="Relative path to a package directory containing pubspec.yaml.")
    p_inspect.set_defaults(func=inspect)

    p_verify = sub.add_parser("verify", help="Run flutter analyze and the package's unit/widget tests.")
    p_verify.add_argument("--root", default=".", help="Repository/workspace root (default: current directory).")
    p_verify.add_argument("--package", help="Relative path to a package directory containing pubspec.yaml.")
    p_verify.add_argument("--timeout", type=int, default=1200, help="Per-command timeout in seconds (default: 1200).")
    p_verify.add_argument("--include-integration", action="store_true", help="Also run flutter test integration_test when Dart test files exist there; requires the appropriate environment/device.")
    p_verify.add_argument("--build", choices=["apk-debug", "appbundle", "ios", "web"], help="Optionally run one platform build after analysis/tests.")
    p_verify.add_argument("--report", help="Optional path to write a JSON result report. The file is created/overwritten.")
    p_verify.set_defaults(func=verify)
    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    if hasattr(args, "timeout") and args.timeout <= 0:
        parser.error("--timeout must be greater than zero")
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
