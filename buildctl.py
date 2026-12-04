#!/usr/bin/env python3
"""Shared T3/OpenCode interface, restricted to this public synthetic repository."""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import uuid

REPO = "untv22-dev/flutter-ci-test-build"
WORKFLOW = "benchmark.yml"


def gh(*args):
    result = subprocess.run(["gh", *args], capture_output=True, text=True, check=False)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip())
    return result.stdout


def api(path):
    return json.loads(gh("api", f"repos/{REPO}/{path}"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    submit = sub.add_parser("submit")
    submit.add_argument("--phase", choices=["cold", "warm"], required=True)
    submit.add_argument("--mode", choices=["debug", "release"], default="debug")
    for command in ["status", "logs", "fetch", "cancel"]:
        p = sub.add_parser(command)
        p.add_argument("run_id", type=int)
        if command == "fetch":
            p.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    repo = json.loads(gh("repo", "view", REPO, "--json", "nameWithOwner,visibility"))
    if repo["visibility"] != "PUBLIC" or repo["nameWithOwner"] != REPO:
        raise RuntimeError("Zero-cost guard: only the allowlisted public synthetic repository is permitted")
    if args.command == "submit":
        request = "ubf-" + str(uuid.uuid4())
        result = gh("workflow", "run", WORKFLOW, "--repo", REPO,
                    "-f", "phase=" + args.phase, "-f", "mode=" + args.mode,
                    "-f", "request_id=" + request)
        match = re.search(r"/actions/runs/(\d+)", result)
        print(json.dumps({"repository": REPO, "request_id": request,
                          "run_id": int(match[1]) if match else None,
                          "dispatch_output": result.strip()}, indent=2))
        return
    run = api(f"actions/runs/{args.run_id}")
    if run["repository"]["full_name"] != REPO or run["path"] != ".github/workflows/" + WORKFLOW:
        raise RuntimeError("Unexpected run repository or workflow")
    summary = {key: run.get(key) for key in ["id", "status", "conclusion", "head_sha", "created_at", "updated_at", "html_url"]}
    if args.command == "status":
        summary["jobs"] = api(f"actions/runs/{args.run_id}/jobs")["jobs"]
        print(json.dumps(summary, indent=2))
    elif args.command == "cancel":
        print(gh("run", "cancel", str(args.run_id), "--repo", REPO))
    elif args.command == "logs":
        print(gh("run", "view", str(args.run_id), "--repo", REPO, "--log"))
    elif args.command == "fetch":
        if run["status"] != "completed":
            raise RuntimeError("Run is still active; fetch after completion")
        output = args.output.resolve()
        output.mkdir(parents=True, exist_ok=False)
        gh("run", "download", str(args.run_id), "--repo", REPO, "--dir", str(output))
        (output / "run.json").write_text(json.dumps(summary, indent=2))
        (output / "workflow.log").write_text(gh("run", "view", str(args.run_id), "--repo", REPO, "--log"))
        verified = []
        for manifest in output.rglob("*-arm64.json"):
            data = json.loads(manifest.read_text())
            name = data["file"]
            if name not in ["android-arm64.apk", "flutter-arm64.apk"]:
                raise RuntimeError("Unexpected manifest filename")
            apk = manifest.with_name(name)
            digest = hashlib.sha256(apk.read_bytes()).hexdigest()
            if digest != data["sha256"]:
                raise RuntimeError("APK checksum mismatch: " + str(apk))
            verified.append({"path": str(apk), "sha256": digest})
        print(json.dumps({"run": summary, "downloaded_to": str(output), "verified_apks": verified}, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
