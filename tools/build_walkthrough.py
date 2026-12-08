"""Build sql/manual_walkthrough.sql from the lab phase files.

Every ```sql block in .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/phase_[1-8]_*.md, in order.
Re-run after editing any phase file:

    python3 tools/build_walkthrough.py
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PHASES = ROOT / ".snowflake" / "cortex" / "skills" / "Snowflake_AWS_Lakehouse_Skill" / "phases"
OUT = ROOT / "sql" / "manual_walkthrough.sql"

HEADER = """-- ============================================================
-- Snowflake x AWS Better Together for Lakehouse: manual walkthrough
-- GENERATED from .snowflake/cortex/skills/Snowflake_AWS_Lakehouse_Skill/phases/*.md by tools/build_walkthrough.py. Don't edit by hand.
-- Run in a Snowsight SQL worksheet as ACCOUNTADMIN, one block at a time, in order.
-- Replace every <placeholder> with the value from the stack output CoCoLabValues:
--   <aws_account_id> <aws_region> <s3_bucket> <s3tables_bucket> <iam_role_name>
-- Manual steps (IAM trust policy, Athena, Quick, CloudShell) are in the README
-- and in the phase files; this file holds the SQL only. Blocks marked 'only if' are conditional.
-- For a guided, runnable version, use notebooks/btl_lakehouse_manual.ipynb.
-- ============================================================
"""


def build():
    out, n = [HEADER], 0
    for p in sorted(PHASES.glob("phase_[1-8]_*.md")):
        text = p.read_text()
        title = text.splitlines()[0].lstrip("# ").strip()
        out += ["", "-- " + "=" * 60, f"-- {title}", f"-- Source: {p.relative_to(ROOT).as_posix()}", "-- " + "=" * 60]
        for i, m in enumerate(re.finditer(r"^[ \t]*```sql\n(.*?)^[ \t]*```", text, re.S | re.M), 1):
            heads = re.findall(r"^#{2,4} (.+)$", text[:m.start()], re.M)
            lines = m.group(1).rstrip().splitlines()
            indent = min((len(l) - len(l.lstrip()) for l in lines if l.strip()), default=0)
            out += ["", f"-- [{title.split(':')[0]} · block {i} · {heads[-1] if heads else ''}]",
                    "\n".join(l[indent:] for l in lines)]
            n += 1
    OUT.write_text("\n".join(out) + "\n")
    print(f"{OUT.relative_to(ROOT)}: {n} SQL blocks")


if __name__ == "__main__":
    build()
