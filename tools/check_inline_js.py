from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(".")
pattern = re.compile(r"<script\\b([^>]*)>(.*?)</script\\s*>", re.IGNORECASE | re.DOTALL)
checked = 0
failed = []

for html_path in sorted(ROOT.rglob("*.html")):
    if ".git" in html_path.parts:
        continue
    source = html_path.read_text(encoding="utf-8")
    for index, match in enumerate(pattern.finditer(source), start=1):
        attributes, javascript = match.groups()
        if re.search(r"\\bsrc\\s*=", attributes, re.IGNORECASE):
            continue
        if not javascript.strip():
            continue
        checked += 1
        with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as temp:
            temp.write(javascript)
            temp_path = Path(temp.name)
        try:
            result = subprocess.run(
                ["node", "--check", str(temp_path)],
                text=True,
                capture_output=True,
                check=False,
            )
            if result.returncode:
                failed.append((html_path.as_posix(), index, result.stderr.strip()))
        finally:
            temp_path.unlink(missing_ok=True)

if failed:
    for path, index, error in failed:
        print(f"JavaScript syntax error: {path} inline script #{index}\\n{error}")
    raise SystemExit(1)

print(f"Inline JavaScript syntax passed: {checked} script block(s).")
