"""Run the touch/gamepad and charged-skill regressions with the Luau CLI."""
from pathlib import Path
import argparse
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CONTROLLERS = "src/StarterPlayer/StarterPlayerScripts/Controllers"
FILES = {
    "Mode": "src/ReplicatedStorage/InputMode.luau",
    "Block": f"{CONTROLLERS}/BlockController.luau",
    "Device": f"{CONTROLLERS}/DeviceController.luau",
    "Equip": "src/StarterPlayer/StarterCharacterScripts/Actions/EquipWeapon.luau",
}
THUNDER = "src/ServerStorage/Services/SkillService/Artifact/Legendary/ThunderHeart/ThunderWrath.luau"


def literal(value: str) -> str:
    equals = ""
    while f"]{equals}]" in value:
        equals += "="
    return f"[{equals}[{value}]{equals}]"


def source(path: str) -> str:
    return literal((ROOT / path).read_text(encoding="utf-8"))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("luau", nargs="?", default=shutil.which("luau"))
    args = parser.parse_args()
    if not args.luau:
        parser.error("Pass the path to the Luau CLI executable.")

    sources = ",\n".join(f"{name} = {source(path)}" for name, path in FILES.items())
    mobile = source("tests/MobileGamepadInput.spec.luau")
    charged = source("tests/ChargedSkillLifecycle.spec.luau")
    bundle = (
        f"local Touch = assert(loadstring({mobile}))()\n"
        f"print(Touch({{{sources}}}))\n"
        f"local Charge = assert(loadstring({charged}))()\n"
        f"print(Charge({source(THUNDER)}))\n"
    )
    with tempfile.TemporaryDirectory(prefix="samurai-mobile-gamepad-") as directory:
        script = Path(directory) / "test.luau"
        script.write_text(bundle, encoding="utf-8")
        subprocess.run([args.luau, str(script)], check=True)


if __name__ == "__main__":
    main()
