#!/usr/bin/env python3
"""Packs the app into one channelhop.html that opens straight from a phone or disk."""
import os, re, sys
rd = lambda f: open(f, encoding="utf8").read()
html = rd("index.html").replace('<link rel="stylesheet" href="app.css">', "<style>\n" + rd("app.css") + "</style>")
data = "".join(f'<script type="application/json" id="data-{n}">{rd(n + ".json").replace("</", "<" + chr(92) + "/")}</script>\n' for n in ("channels", "world", "guide", "series", "shorts") if os.path.exists(n + ".json"))
html = html.replace('<script src="idents.js"></script>', data + '<script src="idents.js"></script>')
html = re.sub(r'<script src="(\w+\.js)"></script>', lambda m: "<script>\n" + rd(m[1]) + "</script>", html)
open(sys.argv[1] if len(sys.argv) > 1 else "channelhop.html", "w", encoding="utf8").write(html)
