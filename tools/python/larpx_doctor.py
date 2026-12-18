"""LarpX Next — Python helper: runtime, drives and environment diagnostics."""
import hashlib
import json
import os
import platform
import shutil
import socket
import sys
import time


def drive_usage():
    drives = []
    if os.name == "nt":
        candidates = [f"{letter}:\\" for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ"]
    else:
        candidates = ["/"]
    for root in candidates:
        if not os.path.exists(root):
            continue
        try:
            usage = shutil.disk_usage(root)
            total = float(usage.total)
            free = float(usage.free)
            drives.append({
                "root": root,
                "total_gb": round(total / (1024 ** 3), 2),
                "free_gb": round(free / (1024 ** 3), 2),
                "used_pct": round((1.0 - free / total) * 100.0, 2) if total else 0.0,
            })
        except OSError as exc:
            drives.append({"root": root, "error": str(exc)})
    return drives


def environment_info():
    info = {
        "cwd": os.getcwd(),
        "pid": os.getpid(),
        "python": platform.python_version(),
        "implementation": platform.python_implementation(),
        "compiler": platform.python_compiler(),
        "executable": sys.executable,
        "path_entries": len(sys.path),
    }
    try:
        info["hostname"] = socket.gethostname()
    except OSError as exc:
        info["hostname_error"] = str(exc)
    try:
        info["user"] = os.environ.get("USERNAME") or os.environ.get("USER") or ""
    except Exception:
        info["user"] = ""
    return info


def file_checksum(path):
    result = {"path": os.path.abspath(path), "exists": os.path.exists(path)}
    if not result["exists"]:
        return result
    try:
        stat = os.stat(path)
        result["size_bytes"] = stat.st_size
        result["modified"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(stat.st_mtime))
        digest = hashlib.sha256()
        with open(path, "rb") as handle:
            for chunk in iter(lambda: handle.read(65536), b""):
                digest.update(chunk)
        result["sha256"] = digest.hexdigest()
    except OSError as exc:
        result["error"] = str(exc)
    return result


def parse_arguments(argv):
    options = {"check": None, "pretty": False}
    index = 0
    while index < len(argv):
        item = argv[index]
        if item == "--pretty":
            options["pretty"] = True
        elif item == "--check" and index + 1 < len(argv):
            options["check"] = argv[index + 1]
            index += 1
        elif item.startswith("--check="):
            options["check"] = item.split("=", 1)[1]
        index += 1
    return options


def main():
    started = time.time()
    options = parse_arguments(sys.argv[1:])
    data = {
        "ok": True,
        "language": "Python",
        "python": platform.python_version(),
        "implementation": platform.python_implementation(),
        "os": platform.platform(),
        "system": platform.system(),
        "release": platform.release(),
        "machine": platform.machine(),
        "cpus": os.cpu_count() or 0,
        "pid": os.getpid(),
        "argv": sys.argv,
        "drives": drive_usage(),
        "environment": environment_info(),
        "elapsed_ms": round((time.time() - started) * 1000.0, 2),
    }
    try:
        root = os.path.abspath(os.sep)
        usage = shutil.disk_usage(root)
        data["system_drive_free_gb"] = round(usage.free / (1024 ** 3), 2)
        data["system_drive_total_gb"] = round(usage.total / (1024 ** 3), 2)
    except OSError as exc:
        data["disk_error"] = str(exc)
    if options["check"]:
        data["checksum"] = file_checksum(options["check"])
    if options["pretty"]:
        print(json.dumps(data, ensure_ascii=False, indent=2))
    else:
        print(json.dumps(data, ensure_ascii=False))


if __name__ == "__main__":
    main()
