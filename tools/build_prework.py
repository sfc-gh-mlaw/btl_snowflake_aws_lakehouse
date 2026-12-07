"""Embed aws/athena_load_raw_iceberg.sql in the pre-work stack's seed function.

The stack reads only the CSVs from DataBaseUrl, so the Athena script travels inside
aws/cloudformation/prework.yaml. Re-run after editing the script:

    python3 tools/build_prework.py           # rewrite the embedded copy
    python3 tools/build_prework.py --check   # fail if the two copies differ
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SQL = ROOT / "aws" / "athena_load_raw_iceberg.sql"
TEMPLATE = ROOT / "aws" / "cloudformation" / "prework.yaml"
INDENT = " " * 10  # the seed function's ZipFile block indentation
BLOCK = re.compile(r"(?ms)^( *# BEGIN ATHENA_SQL[^\n]*\n).*?(^ *# END ATHENA_SQL)")


def embedded(sql: str) -> str:
    for bad in ('"""', "\\"):
        if bad in sql:
            sys.exit(f"{SQL.name} contains {bad!r}, which would break the embedded Python string")
    body = "\n".join((INDENT + line) if line.strip() else "" for line in sql.rstrip("\n").split("\n"))
    return f'{INDENT}ATHENA_SQL = """\n{body}\n{INDENT}"""\n'


def main() -> None:
    sql, template = SQL.read_text(), TEMPLATE.read_text()
    m = BLOCK.search(template)
    if not m:
        sys.exit(f"ATHENA_SQL markers not found in {TEMPLATE}")
    new = template[: m.end(1)] + embedded(sql) + template[m.start(2):]
    if "--check" in sys.argv:
        if new != template:
            sys.exit(f"{TEMPLATE.relative_to(ROOT)} is out of date: run python3 tools/build_prework.py")
        print(f"{TEMPLATE.relative_to(ROOT)}: embedded Athena script is up to date")
        return
    TEMPLATE.write_text(new)
    print(f"{TEMPLATE.relative_to(ROOT)}: embedded {SQL.name} ({len(sql)} chars)")


if __name__ == "__main__":
    main()
