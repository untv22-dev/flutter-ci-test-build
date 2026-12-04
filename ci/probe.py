"""Collect hardware and APK evidence without dumping environment variables."""
import datetime
import hashlib
import json
import os
import pathlib
import platform
import shutil
import struct
import subprocess
import sys
import zipfile

out = pathlib.Path("out")
out.mkdir(exist_ok=True)
if sys.argv[1] == "resources":
    memory = dict(line.split(":", 1) for line in pathlib.Path("/proc/meminfo").read_text().splitlines())
    disk = shutil.disk_usage(".")
    result = {"utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "cpu_count": os.cpu_count(), "architecture": platform.machine(),
              "memory_kib": int(memory["MemTotal"].split()[0]),
              "disk_total_bytes": disk.total, "disk_free_bytes": disk.free,
              "image_version": os.environ.get("ImageVersion"),
              "java_home": os.environ.get("JAVA_HOME"),
              "cpu_model": next((line.split(":", 1)[1].strip() for line in pathlib.Path("/proc/cpuinfo").read_text().splitlines() if line.startswith("model name")), "unknown")}
    (out / (sys.argv[2] + ".json")).write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
elif sys.argv[1] == "apk":
    apk = pathlib.Path(sys.argv[2])
    with zipfile.ZipFile(apk) as archive:
        libraries = [name for name in archive.namelist() if name.startswith("lib/") and name.endswith(".so")]
        assert libraries, "Expected compiled native libraries"
        assert all(name.startswith("lib/arm64-v8a/") for name in libraries), libraries
        for name in libraries:
            data = archive.read(name)
            assert data[:4] == b"\x7fELF" and struct.unpack_from("<H", data, 18)[0] == 183, name
    result = {"file": apk.name, "bytes": apk.stat().st_size,
              "sha256": hashlib.sha256(apk.read_bytes()).hexdigest(), "libraries": libraries,
              "architecture": "AArch64 ELF (183)", "runtime_tested": False}
    (out / (apk.stem + ".json")).write_text(json.dumps(result, indent=2))
    print(json.dumps(result, indent=2))
