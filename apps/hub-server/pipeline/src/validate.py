"""Entrypoint de ciclo de vida Linux; regras pertencem ao pacote vet-knowledge."""

from __future__ import annotations

import ctypes
import importlib.metadata
import json
import os
import platform
import runpy
import signal
import sys
from pathlib import Path
from typing import Never


def installation_error(code: str, message: str) -> Never:
    sys.stdin.buffer.read(32 * 1024**2 + 1)
    print(
        json.dumps(
            {
                "protocolVersion": 1,
                "status": "internal_error",
                "identity": None,
                "error": {"code": code, "file": ".", "pointer": "", "message": message},
            }
        )
    )
    raise SystemExit(3)


def check_installation() -> None:
    try:
        lock = json.loads((Path(__file__).resolve().parents[1] / "validator.lock.json").read_text())
        if (
            platform.python_version() != lock["python"]
            or sys.platform + "_" + platform.machine() != lock["platform"]
        ):
            installation_error("installation.mismatch", "Runtime difere do ambiente fixado")
        pins = [(lock["identity"]["distribution"], lock["identity"]["packageVersion"])]
        pins.extend((entry["distribution"], entry["version"]) for entry in lock["dependencies"])
        for name, version in pins:
            if importlib.metadata.version(name) != version:
                installation_error("installation.mismatch", "Dependência difere da versão fixada")
    except importlib.metadata.PackageNotFoundError:
        installation_error("installation.unavailable", "Dependência do validador indisponível")
    except OSError, ValueError, KeyError, TypeError:
        installation_error(
            "installation.unavailable", "Lock da instalação indisponível ou inválido"
        )


def main() -> None:
    if sys.platform != "linux" or len(sys.argv) < 3:
        raise SystemExit(70)
    try:
        parent_pid = int(sys.argv[1])
    except ValueError:
        raise SystemExit(70) from None
    libc = ctypes.CDLL(None, use_errno=True)
    prctl = libc.prctl
    prctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong]
    prctl.restype = ctypes.c_int
    if parent_pid < 1 or prctl(1, signal.SIGKILL, 0, 0, 0) != 0:
        raise SystemExit(70)
    if os.getppid() != parent_pid:
        raise SystemExit(70)
    check_installation()
    sys.argv = ["vet_knowledge", *sys.argv[2:]]
    runpy.run_module("vet_knowledge", run_name="__main__", alter_sys=True)


if __name__ == "__main__":
    main()
