"""Run Lua 5.1 gameplay regressions with a small Defold API stub.

Install lupa, or use the project-local .tools/python dependencies.
This checks game logic, not the actual engine renderer/audio/input backend.
"""
from importlib import import_module
from pathlib import Path
import os
import sys
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / '.tools/python'))

os.chdir(ROOT)
for name in ('lua51', 'luajit21'):
    print(f'Running {name}', flush=True)
    lua = import_module(f'lupa.{name}').LuaRuntime(unpack_returned_tuples=True)
    for suite in ('geometry', 'perspective', 'gameplay'):
        lua.execute(f"dofile('tests/{suite}.lua')")
    lua.execute("io.flush()")
