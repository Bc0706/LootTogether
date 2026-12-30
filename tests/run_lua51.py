import sys
import lupa.lua51 as lua51

def main():
    scripts = sys.argv[1:] or ["tests/run.lua"]
    for script in scripts:
        rt = lua51.LuaRuntime(unpack_returned_tuples=True)
        rt.execute(f"assert(loadfile({script!r}))()")

if __name__ == "__main__":
    main()
