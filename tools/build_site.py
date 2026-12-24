"""Builds the Fotonido website into site/ from website/ and docs/legal/. Run from the repo root.

The site is plain HTML and CSS: no scripts, no cookies, nothing loaded from other sites.
"""
import html
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "website")
OUT = os.path.join(ROOT, "site")
REPO = "https://github.com/mahabub407/fotonido"
DL = REPO + "/releases/latest/download/"
CONTACT = "[CONTACT EMAIL]"  # fill in before the site goes public
YEAR = "2026"

ICONS = {
    "phone": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="2" width="12" height="20" rx="3"/><path d="M11 18h2"/></svg>',
    "monitor": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/></svg>',
    "laptop": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="5" width="14" height="10" rx="1.5"/><path d="M2 19h20"/></svg>',
    "terminal": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 9l3 3-3 3M13 15h4"/></svg>',
    "globe": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/></svg>',
    "down": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v12M6 11l6 6 6-6M5 20h14"/></svg>',
    "home": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 11l9-7 9 7"/><path d="M5 10v10h14V10"/></svg>',
    "shield": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M9 12l2 2 4-4"/></svg>',
    "wifi": '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 9a15 15 0 0 1 20 0M5 12.5a10 10 0 0 1 14 0M8.5 16a5 5 0 0 1 7 0"/><circle cx="12" cy="19.5" r="1"/></svg>',
}

NAV = [("index.html", "Home"), ("index.html#download", "Download"), ("guide.html", "Guide"),
       ("index.html#faq", "Questions"), ("privacy.html", "Privacy")]


def layout(title, body, current, desc):
    nav = "".join(
        f'<a href="{h}"{" aria-current=page" if h == current else ""}>{n}</a>' for h, n in NAV)
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<meta name="claude:search" content="The website for Fotonido, a free app that copies photos and videos from a phone to your own computer over home Wi-Fi. It has download buttons for Android, Windows, Mac and Linux, a setup guide, questions and answers, and the privacy policy, terms of use and cookie notice. A clean teal product site with app screenshots.">
<meta name="description" content="{html.escape(desc)}">
<link rel="icon" href="favicon.png">
<link rel="stylesheet" href="style.css">
</head>
<body>
<header class="top"><div class="wrap">
<a class="brand" href="index.html"><img src="img/icon.png" alt="">Fotonido</a>
<nav aria-label="Main">{nav}</nav>
</div></header>
<main>
{body}
</main>
<footer><div class="wrap">
<div><a class="brand" href="index.html" style="color:#fff"><img src="img/icon.png" alt="">Fotonido</a>
<p style="margin-top:10px">Free photo backup from your phone to your own computer, over your home Wi-Fi.</p></div>
<div><h4>Get started</h4><a href="index.html#download">Download</a><a href="guide.html">Setup guide</a><a href="index.html#faq">Questions</a></div>
<div><h4>Legal</h4><a href="privacy.html">Privacy policy</a><a href="terms.html">Terms of use</a><a href="cookies.html">Cookie notice</a><a href="licenses.html">Open-source licenses</a></div>
<p class="fine">Contact: {html.escape(CONTACT)} · Fotonido is free software, provided as is, without warranty.
Keep another copy of photos that matter to you. · This site uses no cookies and no tracking. · © {YEAR} Fotonido</p>
</div></footer>
</body>
</html>
"""


def inline(t):
    t = html.escape(t, quote=False)
    t = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", t)
    t = re.sub(r"`(.+?)`", r"<code>\1</code>", t)
    t = re.sub(r"(https://[^\s<)]+[^\s<).,])", r'<a href="\1" rel="noopener">\1</a>', t)
    return t


def md_to_html(md):
    """Enough Markdown for the legal pages: headings, paragraphs, lists, bold, code, bare links."""
    out, toc = [], []
    for block in re.split(r"\n\s*\n", md.strip()):
        lines = block.strip().split("\n")
        first = lines[0]
        if first.startswith("# "):
            out.append(f"<h1>{inline(first[2:])}</h1>")
        elif first.startswith("## ") or first.startswith("### "):
            lvl = 2 if first.startswith("## ") else 3
            text = first[lvl + 1:]
            slug = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
            if lvl == 2:
                toc.append((slug, text))
            out.append(f'<h{lvl} id="{slug}">{inline(text)}</h{lvl}>')
        elif first.startswith("- "):
            items, cur = [], None
            for l in lines:
                if l.startswith("- "):
                    if cur is not None:
                        items.append(cur)
                    cur = l[2:]
                else:
                    cur += " " + l.strip()
            items.append(cur)
            out.append("<ul>" + "".join(f"<li>{inline(i)}</li>" for i in items) + "</ul>")
        elif first.startswith("Effective date"):
            out.append(f'<p class="meta-line">{inline(" ".join(lines))}</p>')
        else:
            out.append(f"<p>{inline(' '.join(l.strip() for l in lines))}</p>")
    return "\n".join(out), toc


def legal_page(name, title, desc):
    md = open(os.path.join(ROOT, "docs", "legal", name), encoding="utf-8").read()
    body, toc = md_to_html(md)
    nav = "".join(f'<a href="#{s}">{html.escape(t)}</a>' for s, t in toc)
    return layout(f"{title} · Fotonido",
                  f'<div class="wrap page"><aside class="toc" aria-label="On this page">{nav}</aside>'
                  f'<article class="doc">{body}</article></div>', name.lower().replace(".md", ".html"), desc)


def page(name, title, desc):
    body = open(os.path.join(SRC, name), encoding="utf-8").read()
    body = body.replace("{DL}", DL).replace("{REPO}", REPO)
    body = re.sub(r"\{icon:(\w+)\}", lambda m: ICONS[m.group(1)], body)
    return layout(title, body, name, desc)


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    shutil.copytree(os.path.join(SRC, "img"), os.path.join(OUT, "img"))
    for f in ("style.css", "favicon.png"):
        shutil.copy(os.path.join(SRC, f), OUT)
    pages = {
        "index.html": page("index.html", "Fotonido: free photo backup to your own computer",
                           "Fotonido copies photos and videos from your phone to your own computer over home Wi-Fi. No cloud, no account, no monthly fee."),
        "guide.html": page("guide.html", "Setup guide · Fotonido",
                           "How to install Fotonido on your computer and phone, and how to fix common problems."),
        "licenses.html": page("licenses.html", "Open-source licenses · Fotonido",
                              "The open-source software Fotonido uses, and its licenses."),
        "privacy.html": legal_page("PRIVACY.md", "Privacy policy", "What Fotonido and this website do with your information."),
        "terms.html": legal_page("TERMS.md", "Terms of use", "The terms for using Fotonido and this website."),
        "cookies.html": legal_page("COOKIES.md", "Cookie notice", "This website sets no cookies."),
    }
    for name, text in pages.items():
        open(os.path.join(OUT, name), "w", encoding="utf-8").write(text)
    open(os.path.join(OUT, ".nojekyll"), "w").close()
    print("built", len(pages), "pages into site/")


if __name__ == "__main__":
    main()
