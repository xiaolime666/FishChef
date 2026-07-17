from __future__ import annotations

import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / ".deps"))

from lupa.lua51 import LuaRuntime  # type: ignore  # noqa: E402


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: check_lua_syntax.py <file.lua>")
        return 2

    lua = LuaRuntime(unpack_returned_tuples=True)
    checker = lua.eval(
        """
        function(path)
            local fn, err = loadfile(path)
            if fn then
                return true, "syntax_ok"
            end
            return false, err
        end
        """
    )
    ok, message = checker(str(Path(sys.argv[1]).resolve()))
    print(message)
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
