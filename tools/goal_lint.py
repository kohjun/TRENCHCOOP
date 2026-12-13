"""Run from the project root with python tools/goal_lint.py."""
import re
import sys
from importlib.metadata import version
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / ".build/gdlint"))
try:
    from gdtoolkit.linter import DEFAULT_CONFIG, lint_code
except ImportError as exc:
    raise SystemExit(f"{exc}\nInstall with python -m pip install --target .build/gdlint gdtoolkit==4.8.0")

# Follow this project's compact layouts, continuation alignment, grouped
# declarations and RPC signatures. Keep every gdtoolkit basic check active.
CONFIG = {
    **DEFAULT_CONFIG,
    "disable": [
        "class-definitions-order", "max-file-lines", "max-line-length",
        "mixed-tabs-and-spaces", "max-public-methods", "max-returns",
        "function-arguments-number",
    ],
    "function-name": DEFAULT_CONFIG["function-name"] + r"|[A-Z]",
    "class-variable-name": DEFAULT_CONFIG["class-variable-name"] + r"|[A-Z][A-Z0-9_]*",
}
FOLDERS = ("scripts", "tests", "tools", "scenes", "assets", "shaders")
# Literal file paths including autoload entries. Generated paths such as
# res://assets/audio/%s.wav are exercised by the runtime asset checks.
LINK = re.compile(r"""["']\*?res://([^%\\\n"']+\.[a-zA-Z0-9]+)["']""")


def main():
    # Comparing relative POSIX names also catches case-only typos on Windows.
    files = {f.relative_to(ROOT).as_posix() for directory in FOLDERS
             for f in (ROOT / directory).rglob("*") if f.is_file()}
    errors = scripts = links = 0
    for name in sorted(files | {"project.godot"}):
        if not name.endswith((".gd", ".gdshader", ".tscn", ".tres", ".godot")):
            continue
        source = (ROOT / name).read_text(encoding="utf-8-sig")
        if name.endswith(".gd"):
            scripts += 1
            try:
                issues = lint_code(source, CONFIG)
            except Exception as exc:
                print(f"{name}: {exc}")
                errors += 1
                continue
            for issue in issues:
                print(f"{name}:{issue.line}:{issue.column}: {issue.name}: {issue.description}")
                errors += 1
        for line_no, line in enumerate(source.splitlines(), 1):
            if line.lstrip().startswith(("#", ";", "//")):
                continue
            for path in LINK.findall(line):
                if path.partition("/")[0] not in FOLDERS:
                    continue
                links += 1
                if path not in files:
                    print(f"{name}:{line_no}: missing or mis-cased res://{path}")
                    errors += 1
    if not scripts or not links:
        raise SystemExit("No GDScript or resource links discovered")
    print(f"gdtoolkit {version('gdtoolkit')} scripts={scripts} literal_links={links} errors={errors}")
    return int(errors > 0)


if __name__ == "__main__":
    sys.exit(main())
