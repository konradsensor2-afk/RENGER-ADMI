"""RC 1.3: dokumentacja PDF dla informatyka SK Nexilis (Markdown → HTML → PDF przez Chrome bez interfejsu).
Użycie: python3 -I generuj_pdf.py <katalog_wyjściowy>"""
import sys, pathlib, subprocess, shutil, html, markdown
HERE = pathlib.Path(__file__).resolve().parent
OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else HERE / "pdf"); OUT.mkdir(parents=True, exist_ok=True)
CHROME = shutil.which("google-chrome") or shutil.which("chromium") or shutil.which("chromium-browser")
CSS = """
@page { size: A4; margin: 18mm 16mm 18mm 16mm; @bottom-center { content: counter(page); } }
body { font-family: "Segoe UI", "DejaVu Sans", Arial, sans-serif; font-size: 11pt; color: #1b1f24; line-height: 1.45; }
.cover { border-left: 8px solid #ff5a1f; padding: 6mm 0 6mm 8mm; margin-bottom: 8mm; }
.cover .c { color: #ff5a1f; font-weight: 800; letter-spacing: .22em; font-size: 10pt; }
.cover .p { letter-spacing: .12em; font-size: 9.5pt; color: #444; } .cover .v { color: #777; font-size: 9pt; }
h1 { font-size: 20pt; margin: 2mm 0 4mm; } h2 { font-size: 14pt; color: #c2410c; margin: 7mm 0 2mm; border-bottom: 1px solid #f1c6b3; padding-bottom: 1mm; }
h3 { font-size: 12pt; margin: 5mm 0 2mm; }
table { border-collapse: collapse; width: 100%; margin: 3mm 0; font-size: 9.5pt; page-break-inside: auto; }
th { background: #2a313b; color: #fff; text-align: left; } th, td { border: 1px solid #c9ced6; padding: 1.5mm 2mm; vertical-align: top; }
tr { page-break-inside: avoid; }
code { font-family: Consolas, "DejaVu Sans Mono", monospace; font-size: 9pt; background: #f2f4f7; padding: 0 1mm; border-radius: 1mm; }
pre { background: #0f1216; color: #e9edf2; padding: 3mm; border-radius: 2mm; font-size: 8.6pt; white-space: pre-wrap; page-break-inside: avoid; }
pre code { background: none; color: inherit; padding: 0; }
.foot { margin-top: 10mm; color: #777; font-size: 8.5pt; border-top: 1px solid #ddd; padding-top: 2mm; }
"""
done = []
for md in sorted(HERE.glob("[0-9][0-9]_*.md")):
    text = md.read_text(encoding="utf-8")
    body = markdown.markdown(text, extensions=["tables", "fenced_code"])
    title = text.splitlines()[0].lstrip("# ").strip()
    page = f"""<!DOCTYPE html><html lang="pl"><head><meta charset="utf-8"><title>{html.escape(title)}</title><style>{CSS}</style></head><body>
<div class="cover"><div class="c">SK NEXILIS POLAND</div><div class="p">RENGER SECURITY ENTERPRISE · RC 1.3 Enterprise Multi-Server Edition</div><div class="v">By CCTVG · Producent: CCTVG – Konrad Szewc · dokument dla informatyka SK Nexilis · 20.12.2026</div></div>
{body}<div class="foot">RENGER RC 1.3 · {html.escape(md.stem.replace('_', ' '))} · przykłady adresów i nazw są fikcyjne</div></body></html>"""
    h = OUT / (md.stem + ".html"); h.write_text(page, encoding="utf-8")
    pdf = OUT / (md.stem + ".pdf")
    subprocess.run([CHROME, "--headless=new", "--no-sandbox", "--disable-gpu", "--no-pdf-header-footer", f"--print-to-pdf={pdf}", h.as_uri()],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
    h.unlink(); done.append(pdf.name)
print("PDF:", len(done)); [print(" ", d) for d in done]
