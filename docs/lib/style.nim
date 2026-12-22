## The style module of the yammy docs (from the yamly explainer): every colour and CSS rule, from named tokens.
## Candy: a cream background with sprinkles, bubblegum pink, mint, lemon, lilac and sky,
## striped like a candy cane under each heading, round corners everywhere.
## Fonts: Fredoka (headings), Nunito (text), JetBrains Mono (Google Fonts, the one remote
## host artifacts allow).
import std/json
import nimib

const
  fonts = """<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Fredoka:wght@500;600;700&family=Nunito:ital,wght@0,400;0,700;1,400&family=JetBrains+Mono:wght@400;600&display=swap" rel="stylesheet">"""

  tokens = {
    "--bg": "#fff7fb", "--ink": "#3b2340", "--muted": "#7a6680", "--line": "#f1d3e2", "--card": "#ffffff",
    "--pink": "#e0307f", "--pink-hi": "#ff6fae", "--pink-soft": "#ffe3f0",
    "--mint": "#0f8a64", "--mint-hi": "#3fd6a5", "--mint-soft": "#daf6ec",
    "--lemon": "#8a6500", "--lemon-hi": "#ffd84d", "--lemon-soft": "#fff4c7",
    "--lilac": "#6a3fd0", "--lilac-hi": "#a98bff", "--lilac-soft": "#eee6ff",
    "--sky": "#16739f", "--sky-hi": "#5ec8f2", "--sky-soft": "#ddf2fc",
    "--code-bg": "#ffffff", "--out-bg": "#fdf0f6",
    "--kw": "#c0266d", "--bullet": "#c0266d", "--str": "#0f8a64", "--num": "#6a3fd0", "--com": "#9a8aa0", "--type": "#16739f",
    # the names the review mode (shared/review, tabelline's) reads, from this page's own
    "--surface": "#ffffff", "--shade": "#fdf0f6", "--secondary": "#ff9cc8", "--secondary-soft": "#ffe3f0",
    "--primary-text": "#c0266d", "--neutral-1": "#fdf0f6",
    "--round": "Fredoka, \"Baloo 2\", system-ui, sans-serif",
    "--font": "Nunito, system-ui, sans-serif",
    "--mono": "\"JetBrains Mono\", ui-monospace, Menlo, Consolas, monospace"}

  css = """
html{-webkit-text-size-adjust:100%}
body{margin:0 auto;max-width:44rem;padding:1rem max(1rem,env(safe-area-inset-right)) 3rem max(1rem,env(safe-area-inset-left));
  color:var(--ink);font:400 17px/1.62 var(--font);background-color:var(--bg);
  background-image:radial-gradient(circle at 12px 14px,var(--pink-soft) 3px,transparent 4px),
    radial-gradient(circle at 46px 40px,var(--mint-soft) 3px,transparent 4px),
    radial-gradient(circle at 30px 70px,var(--lemon-soft) 3px,transparent 4px),
    radial-gradient(circle at 70px 18px,var(--sky-soft) 3px,transparent 4px);
  background-size:84px 84px;background-attachment:local}
[hidden]{display:none!important}
h1{font:700 2.4rem/1.1 var(--round);color:var(--pink);margin:1.2rem 0 .4rem;letter-spacing:-.01em}
h1 em{font-style:normal;color:var(--lilac)}
h2{font:600 1.6rem/1.25 var(--round);color:var(--ink);margin:2.8rem 0 .7rem;padding-bottom:.45rem;
  background:repeating-linear-gradient(-45deg,var(--pink-hi) 0 7px,#fff 7px 14px) bottom/100% 6px no-repeat}
h3{font:600 1.2rem/1.3 var(--round);color:var(--lilac);margin:1.8rem 0 .3rem}
a{color:var(--pink);text-underline-offset:2px}
strong{color:var(--ink)}
code,pre{font-variant-ligatures:none}
code{font:13px/1.45 var(--mono);background:var(--pink-soft);padding:.05em .3em;border-radius:5px;overflow-wrap:anywhere}
header,footer{font-size:.85rem;color:var(--muted)}
header a,footer a{color:var(--muted)}
header code{background:none;font:inherit;padding:0}
hr{border:0;border-top:2px dotted var(--line)}
blockquote{margin:1rem 0;padding:.2rem 1rem;border-left:5px solid var(--pink-hi);background:var(--pink-soft);border-radius:0 14px 14px 0}
table{border-collapse:collapse;width:100%;font-size:.88rem;margin:.8rem 0;display:block;overflow-x:auto}
th,td{border-bottom:1px solid var(--line);padding:.35rem .5rem .35rem 0;text-align:left;vertical-align:top}
th{border-bottom:2px solid var(--ink)}
td code,th code{font-size:12px}
.tabella{overflow-x:auto;background:var(--card);border-radius:14px;padding:.2rem .5rem;border:2px solid var(--line)}
.tabella table{display:table;width:auto;min-width:100%}
.tabella td,.tabella th{min-width:7rem}
.tabella td:nth-child(n+2){min-width:9rem}
.tabella:has(td.tb_right) td.tb_right,.tabella:has(td.tb_right) th.tb_right{min-width:4.5rem}
/* code: small, scrolling inside its box, highlighted at build time (nimib-theme) */
body pre{overflow-x:auto;background:var(--code-bg);border:2px solid var(--line);border-radius:12px;padding:.6rem .75rem;margin:.6rem 0}
body pre > code{display:block;overflow-x:auto;font:13px/1.45 var(--mono);background:transparent;padding:0;white-space:pre;overflow-wrap:normal}
body pre.nb-output,body pre.out{font:12.5px/1.45 var(--mono);background:var(--out-bg);color:var(--ink);white-space:pre;overflow-x:auto;border-style:dashed}
.hljs-keyword,.hljs-selector-tag{color:var(--kw);font-weight:600}
.hljs-string,.hljs-template-string{color:var(--str)}
.hljs-number,.hljs-literal{color:var(--num)}
.hljs-comment,.hljs-meta{color:var(--com);font-style:italic}
.hljs-type,.hljs-built_in,.hljs-title,.hljs-attr{color:var(--type)}
.hljs-bullet{color:var(--pink);font-weight:700}
/* blocks (blocks.nim) */
.lede{font-size:1.12rem;color:var(--muted);margin:.2rem 0 1rem}
.tldr{background:var(--card);border:2px solid var(--pink-hi);padding:.4rem 1rem;margin:1.2rem 0;border-radius:18px;
  box-shadow:6px 6px 0 var(--pink-soft)}
.tldr-label,.toc-label{display:block;font:600 .8rem/1.4 var(--round);letter-spacing:.06em;text-transform:uppercase;color:var(--pink);margin-top:.4rem}
.tldr ul{padding-left:1.1rem;margin:.4rem 0}
.tldr li{margin:.35rem 0}
.toc{margin:1rem 0;padding:.3rem 1rem;border:2px solid var(--line);background:var(--card);border-radius:16px}
.toc ol{margin:.4rem 0;padding-left:1.3rem}
.toc li{margin:.2rem 0}
.toc ol ol{margin:.1rem 0 .3rem;padding-left:1.1rem;font-size:.92rem}
.toc-up{font:600 .72rem/1.4 var(--round);color:var(--pink);text-decoration:none;margin-left:.4em;white-space:nowrap;vertical-align:middle}
aside.note{background:var(--card);border:2px solid var(--line);border-left-width:8px;padding:.5rem .9rem;margin:1rem 0;font-size:.95rem;border-radius:6px 16px 16px 6px}
aside.note.idea{border-color:var(--mint-hi);background:var(--mint-soft)}
aside.note.sour{border-color:var(--lemon-hi);background:var(--lemon-soft)}
aside.note.nim{border-color:var(--lilac-hi);background:var(--lilac-soft)}
aside.note.careful{border-color:var(--sky-hi);background:var(--sky-soft)}
aside.note .note-label{display:block;font:600 .78rem/1.4 var(--round);letter-spacing:.06em;text-transform:uppercase;color:var(--muted)}
aside.note p{margin:.3rem 0}
aside.note ul{margin:.3rem 0;padding-left:1.1rem}
details.fold{margin:.8rem 0;border:2px solid var(--line);border-radius:14px;background:var(--card);padding:.3rem .8rem}
details.fold summary{cursor:pointer;font:600 .98rem/1.5 var(--round)}
figure.yamldoc{margin:1rem 0}
figure.src{margin:1rem 0}
figure.src figcaption{font:600 .8rem/1.4 var(--round);color:var(--muted);margin:0 0 .2rem .3rem}
figure.src figcaption a{color:inherit}
figure.yamldoc figcaption{font:600 .85rem/1.4 var(--round);color:var(--muted);margin:0 0 .2rem .3rem}
figure.yamldoc pre{border-color:var(--mint-hi);background:#fbfffd}
/* the playground: yammy compiled to JS */
figure.pg{margin:1.2rem 0;background:var(--card);border:2px solid var(--pink-hi);border-radius:18px;padding:.7rem .8rem;box-shadow:6px 6px 0 var(--lilac-soft)}
.pg-bar{display:flex;flex-wrap:wrap;gap:.4rem .6rem;align-items:center;margin:0 0 .5rem}
.pg-bar label{font:600 .85rem/1.3 var(--round);color:var(--muted)}
.pg-bar select{font:16px/1.2 var(--font);color:var(--ink);background:var(--pink-soft);border:2px solid var(--line);border-radius:10px;padding:.45rem .5rem;min-height:44px;max-width:100%}
.pg-badge{font:600 .9rem/1 var(--round);padding:.4rem .7rem;border-radius:999px;margin-left:auto}
.pg-badge.ok{color:var(--mint);background:var(--mint-soft)}
.pg-badge.bad{color:var(--pink);background:var(--pink-soft)}
figure.pg textarea{box-sizing:border-box;width:100%;min-height:10rem;font:16px/1.45 var(--mono);font-variant-ligatures:none;color:var(--ink);background:#fbfffd;
  border:2px solid var(--mint-hi);border-radius:12px;padding:.5rem .6rem;resize:vertical}
figure.pg textarea:focus,.pg-bar select:focus{outline:3px solid var(--lilac-hi);outline-offset:1px}
body pre.pg-out{font:12.5px/1.45 var(--mono);white-space:pre;overflow-x:auto;margin:.5rem 0 0;border-style:dashed;min-height:3rem}
body pre.pg-out.ok{background:var(--mint-soft);border-color:var(--mint-hi)}
body pre.pg-out.bad{background:var(--pink-soft);border-color:var(--pink-hi)}
.fe-cols{display:grid;grid-template-columns:minmax(0,1fr);gap:.8rem}
@media (min-width:640px){.fe-cols{grid-template-columns:minmax(0,1fr) minmax(0,1fr)}}
.fe-form fieldset{border:2px solid var(--line);border-radius:14px;margin:0 0 .5rem;padding:.3rem .7rem .5rem;min-width:0}
.fe-form legend{font:600 .95rem/1.3 var(--round);color:var(--lilac);padding:0 .3rem}
.ff{display:grid;grid-template-columns:7.5rem minmax(0,1fr);align-items:center;gap:.2rem .5rem;margin:.35rem 0}
.ff label{font:600 .85rem/1.3 var(--mono);color:var(--ink);overflow-wrap:anywhere}
.ff small{grid-column:2;font-size:.72rem;color:var(--muted);margin-top:-.15rem}
.ff input[type=text],.ff input[type=number],.ff select,.ff textarea{box-sizing:border-box;width:100%;font:16px/1.3 var(--font);color:var(--ink);
  background:var(--pink-soft);border:2px solid var(--line);border-radius:10px;padding:.4rem .5rem;min-height:44px}
.ff textarea{font-family:var(--mono);resize:vertical}
.ff-check{grid-template-columns:auto minmax(0,1fr)}
.ff-check input{width:24px;height:24px;accent-color:var(--pink);margin:0}
.ff input:focus,.ff select:focus,.ff textarea:focus{outline:3px solid var(--lilac-hi);outline-offset:1px}
.fe-side{display:flex;flex-direction:column;gap:.4rem;align-items:flex-start}
.fe-side textarea{box-sizing:border-box;width:100%;flex:1;min-height:18rem;font:16px/1.45 var(--mono);font-variant-ligatures:none;color:var(--ink);background:#fbfffd;
  border:2px solid var(--mint-hi);border-radius:12px;padding:.5rem .6rem;resize:vertical}
.fe .pg-badge{margin-left:0}
figure.pg figcaption{font-size:.85rem;color:var(--muted);margin-top:.4rem}
.pg-strict{display:inline-flex;align-items:center;gap:.3rem;min-height:44px}
.pg-strict input{width:22px;height:22px;accent-color:var(--pink);margin:0}
/* the site: header menu, footer, cards */
header.site{display:flex;flex-wrap:wrap;align-items:center;gap:.4rem .8rem;padding:.3rem 0 .7rem;border-bottom:2px dotted var(--line)}
.brand{font:700 1.35rem/1.2 var(--round);color:var(--pink);text-decoration:none}
nav.menu{display:flex;flex-wrap:wrap;gap:.35rem}
nav.menu a{font:600 .84rem/1.2 var(--round);padding:.4rem .65rem;border-radius:999px;background:var(--card);border:2px solid var(--line);
  text-decoration:none;color:var(--ink);white-space:nowrap}
nav.menu a[aria-current]{background:var(--pink);border-color:var(--pink);color:#fff}
footer.site{margin-top:3rem;padding-top:.6rem;border-top:2px dotted var(--line)}
.cards{display:grid;grid-template-columns:1fr;gap:.7rem;margin:1rem 0}
@media (min-width:600px){.cards{grid-template-columns:1fr 1fr}}
a.card{display:block;background:var(--card);border:2px solid var(--line);border-left:10px solid var(--pink-hi);border-radius:8px 18px 18px 8px;
  padding:.55rem .85rem;text-decoration:none;color:var(--ink)}
a.card:nth-child(5n+2){border-left-color:var(--mint-hi)}
a.card:nth-child(5n+3){border-left-color:var(--lemon-hi)}
a.card:nth-child(5n+4){border-left-color:var(--lilac-hi)}
a.card:nth-child(5n+5){border-left-color:var(--sky-hi)}
.card-title{display:block;font:600 1.08rem/1.3 var(--round);color:var(--pink)}
.card-text{display:block;font-size:.9rem;margin-top:.2rem}
.api-sig{margin:.2rem 0}
.api-item{margin:1.1rem 0 1.4rem}
.api-item h4{font:600 1.02rem/1.3 var(--mono);margin:0 0 .2rem;color:var(--sky)}
.api-kind{font:600 .72rem/1 var(--round);text-transform:uppercase;letter-spacing:.06em;color:var(--muted);margin-left:.4rem}
"""

proc useCandyStyle*(nb: var Nb) =
  ## Replace nimib's default theme (water.css and highlight.js from CDNs) with this page's own
  ## CSS. Code is highlighted at build time.
  var root = ":root{"
  for (name, value) in tokens:
    root.add name & ":" & value & ";"
  root.add "}"
  nb.doc.context["stylesheet"] = %(fonts & "<style>" & root & css & "</style>")
  nb.doc.context["highlight"] = %""
  nb.doc.context["highlightJs"] = %""
  nb.doc.context["disableHighlightJs"] = %true
