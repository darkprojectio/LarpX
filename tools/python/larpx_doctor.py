"""LarpX Next — Python helper: runtime and disk probe (optional component)."""
import json
import os
import platform
import shutil
import sys


def main():
    data = {
        "ok": True,
        "language": "Python",
        "python": platform.python_version(),
        "implementation": platform.python_implementation(),
        "os": platform.platform(),
        "cpus": os.cpu_count() or 0,
        "pid": os.getpid(),
        "executable": sys.executable,
    }
    try:
        root = os.path.abspath(os.sep)
        usage = shutil.disk_usage(root)
        data["system_drive_free_gb"] = round(usage.free / (1024 ** 3), 2)
        data["system_drive_total_gb"] = round(usage.total / (1024 ** 3), 2)
    except OSError as exc:
        data["disk_error"] = str(exc)
    print(json.dumps(data, ensure_ascii=False))


if __name__ == "__main__":
    main()
