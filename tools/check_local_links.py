from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit
import sys

ROOT = Path(__file__).resolve().parents[1]
errors = []

class LocalReferenceParser(HTMLParser):
    def __init__(self, file):
        super().__init__(convert_charrefs=True)
        self.file = file
    def handle_starttag(self, tag, attrs):
        for key, value in attrs:
            if key not in ("href", "src") or not value:
                continue
            value = value.strip()
            if value.startswith(("#", "http://", "https://", "mailto:", "tel:", "javascript:", "data:")):
                continue
            target = urlsplit(value).path
            if not target:
                continue
            candidate = (ROOT / target.lstrip("/")) if target.startswith("/") else (self.file.parent / target)
            if not candidate.exists():
                errors.append(f"{self.file.relative_to(ROOT)}: missing {key} target: {value}")

html_files = sorted(ROOT.rglob("*.html"))
for file in html_files:
    if any(part.startswith(".") for part in file.relative_to(ROOT).parts):
        continue
    parser = LocalReferenceParser(file)
    try:
        parser.feed(file.read_text(encoding="utf-8"))
        parser.close()
    except Exception as exc:
        errors.append(f"{file.relative_to(ROOT)}: HTML parse error: {exc}")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print(f"Checked {len(html_files)} HTML pages: all local href/src targets exist.")
