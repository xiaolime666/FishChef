from __future__ import annotations

import os
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / ".deps"))

from lupa.lua51 import LuaError, LuaRuntime  # type: ignore  # noqa: E402


def lua_quote(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: run_lua_cli.py <cli.lua> [args...]")
        return 2

    cli_path = Path(sys.argv[1]).resolve()
    os.chdir(cli_path.parent.parent.parent)

    lua = LuaRuntime(unpack_returned_tuples=True)
    args = sys.argv[2:]
    arg_table = ", ".join(
        f"[{index}]={lua_quote(value)}" for index, value in enumerate(args, start=1)
    )
    lua.execute(f"arg = {{{arg_table}}}")

    try:
        lua.execute(f"dofile({lua_quote(str(cli_path))})")
    except LuaError as exc:
        print(exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
