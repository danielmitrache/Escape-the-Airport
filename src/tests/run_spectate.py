"""Compile Luau and run real revive, separation, Malaise and view code with a mocked Roblox boundary.

Requires the official Luau CLI binaries; this runner does not download dependencies.
python src/tests/run_spectate.py --luau-dir <directory-with-luau.exe>
"""
import argparse
from pathlib import Path
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--luau-dir", required=True, type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    files = sorted((root / "src").rglob("*.luau"))
    for source in files:
        subprocess.run(
            [str(args.luau_dir / "luau-compile.exe"), "--null", str(source)],
            check=True, stdout=subprocess.DEVNULL,
        )
    print(f"PASS: {len(files)} Luau files compiled", flush=True)
    harness = (root / "src/tests/Spectate.spec.luau").read_text(encoding="utf-8")
    for marker, source in {
        "-- LOAD_REVIVE_SERVICE": "src/server/Services/ReviveService.luau",
        "-- LOAD_EXIT_SERVICE": "src/server/Services/ExitService.luau",
        "-- LOAD_SPECTATOR_BODY": "src/server/Util/SpectatorBody.luau",
        "-- LOAD_TOGETHER_SERVICE": "src/server/Services/TogetherService.luau",
        "-- LOAD_MALAISE_SERVICE": "src/server/Services/MalaiseService.luau",
        "-- LOAD_SPECTATE_VIEW": "src/server/Services/SpectateViewService.luau",
    }.items():
        # Replace only the standalone marker line, never the explanatory header comment.
        harness = harness.replace("\n" + marker + "\n", "\n" + (root / source).read_text(encoding="utf-8") + "\n")
    with tempfile.TemporaryDirectory(prefix="holding-pattern-tests-") as directory:
        test = Path(directory) / "spectate-regression.luau"
        test.write_text(harness, encoding="utf-8")
        subprocess.run([str(args.luau_dir / "luau.exe"), str(test)], check=True)


if __name__ == "__main__":
    main()
