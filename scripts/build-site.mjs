// Builds the public website (home, privacy policy, terms, trust & safety, support) into site/dist.
//
// The legal wording is read straight from the app's own source
// (SupportSlot/Features/Legal/LegalContent.swift), so the hosted pages and the in-app
// pages can never disagree. Your name, address and support email come from
// site/site.config.json.
//
//   node scripts/build-site.mjs            build for a preview (unset details show as FILL_ME)
//   node scripts/build-site.mjs --strict   refuse to build until every detail is filled in
//   options: --config <file>  --out <folder>

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const opt = (name, fallback) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : fallback; };
const strict = args.includes("--strict");
const configPath = path.resolve(opt("--config", path.join(root, "site/site.config.json")));
const outDir = path.resolve(opt("--out", path.join(root, "site/dist")));
const swiftPath = path.join(root, "SupportSlot/SupportSlot/Features/Legal/LegalContent.swift");

// ---- 1. Details about you ---------------------------------------------------
const config = JSON.parse(fs.readFileSync(configPath, "utf8"));
const required = ["controllerName", "contactAddress", "supportEmail"];
const missing = required.filter((k) => !config[k] || config[k] === "FILL_ME");
if (config.supportEmail && config.supportEmail !== "FILL_ME" && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(config.supportEmail)) missing.push("supportEmail (not a valid email address)");
if (strict && missing.length) {
  console.error(`Not ready to publish. Fill in these in ${path.relative(root, configPath)}: ${missing.join(", ")}`);
  process.exit(1);
}

// ---- 2. Read the legal wording out of the Swift source ----------------------
const unescape = (s) => s.replace(/\\(["\\n])/g, (_, c) => (c === "n" ? "\n" : c));

export function parseLegal(src) {
  const updated = /static let updated = "([^"]*)"/.exec(src)?.[1] ?? "";
  const starts = [...src.matchAll(/static let (terms|privacy|trust) = LegalDocument\(/g)];
  const docs = {};
  starts.forEach((m, i) => {
    const block = src.slice(m.index, i + 1 < starts.length ? starts[i + 1].index : src.length);
    const title = unescape(/title: "((?:[^"\\]|\\.)*)"/.exec(block)[1]);
    const intro = /intro: "((?:[^"\\]|\\.)*)"/.exec(block)?.[1];
    const hasDate = /updated: updated/.test(block);
    const sections = [...block.matchAll(/LegalSection\(heading: "((?:[^"\\]|\\.)*)", paragraphs: \[([\s\S]*?)\]\)/g)].map((s) => ({
      heading: unescape(s[1]),
      paragraphs: [...s[2].matchAll(/"((?:[^"\\]|\\.)*)"/g)].map((p) => unescape(p[1])),
    }));
    docs[m[1]] = { title, intro: intro ? unescape(intro) : null, updated: hasDate ? updated : null, sections };
  });
  return docs;
}

// ---- 3. HTML ------------------------------------------------------------------
const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");

function renderSections(sections) {
  return sections.map((s) => {
    let html = "";
    let list = [];
    const flush = () => { if (list.length) { html += `<ul>${list.map((li) => `<li>${li}</li>`).join("")}</ul>`; list = []; } };
    for (const p of s.paragraphs) {
      if (p.startsWith("• ")) {
        const text = p.slice(2);
        const lead = /^([A-Z][^.]{1,40}\.) (.*)$/s.exec(text);
        list.push(lead ? `<strong>${esc(lead[1])}</strong> ${esc(lead[2])}` : esc(text));
      } else { flush(); html += `<p>${esc(p)}</p>`; }
    }
    flush();
    return `<section id="${slug(s.heading)}"><h2>${esc(s.heading)}</h2>${html}</section>`;
  }).join("\n");
}

const email = esc(config.supportEmail);
const contactBlock = `
<aside class="contact">
  <h2>Who we are and how to reach us</h2>
  <p><strong>${esc(config.controllerName)}</strong> runs Support Slot.</p>
  <p>${esc(config.contactAddress)}</p>
  <p>Email: <a href="mailto:${email}">${email}</a></p>
  ${config.icoNumber ? `<p>ICO registration number: ${esc(config.icoNumber)}</p>` : ""}
</aside>`;

const nav = [["Home", "index.html"], ["Privacy", "privacy.html"], ["Terms", "terms.html"], ["Trust & safety", "trust.html"], ["Support", "support.html"]];

function page(file, title, description, body) {
  return `<!doctype html>
<html lang="en-GB">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} — Support Slot</title>
<meta name="description" content="${esc(description)}">
<link rel="stylesheet" href="style.css">
</head>
<body>
<header>
  <a class="logo" href="index.html">Support<i>/</i>Slot</a>
  <nav>${nav.map(([label, href]) => `<a href="${href}"${href === file ? ' aria-current="page"' : ""}>${esc(label)}</a>`).join("")}</nav>
</header>
<main>
${body}
</main>
<footer>
  <p>${esc(config.controllerName)} · <a href="mailto:${email}">${email}</a></p>
  <p>${nav.slice(1).map(([label, href]) => `<a href="${href}">${esc(label)}</a>`).join(" · ")}</p>
</footer>
</body>
</html>
`;
}

function legalPage(file, doc) {
  const intro = doc.intro ? `<p class="lede">${esc(doc.intro)}</p>` : "";
  const date = doc.updated ? `<p class="meta">${esc(doc.updated)}</p>` : "";
  const contact = file === "trust.html" ? "" : contactBlock;
  return page(file, doc.title, `${doc.title} for the Support Slot app.`,
    `<article><p class="eyebrow">${file === "trust.html" ? "Trust &amp; safety" : "Legal"}</p><h1>${esc(doc.title)}</h1>${date}${intro}
${renderSections(doc.sections)}
${contact}</article>`);
}

const supportBody = `<article>
<p class="eyebrow">Support</p>
<h1>Get help</h1>
<p class="lede">Something not working, or a question about your account? Here is the quickest way to get help.</p>
<section><h2>Contact us</h2>
<p><strong>In the app:</strong> open the Me tab, then <em>Help &amp; support</em>. Tell us what is wrong and we will reply by email.</p>
<p><strong>By email:</strong> <a href="mailto:${email}">${email}</a></p>
<p>For a problem with one listing, message or person, use <em>Report</em> on it instead, so our team can see exactly what you mean.</p></section>
<section id="questions"><h2>Common questions</h2>
<h3>Is Support Slot free?</h3>
<p>Yes. Artists never pay to apply, be booked or be seen. Posting gigs is free for promoters too, with no limit on listings. An optional Team plan for promoters, bought through Apple, adds private promoter tools and building a team.</p>
<h3>I did not get my sign-up code</h3>
<p>Check your spam folder, then go back and ask for a new code. It is an 8-digit code typed into the app.</p>
<h3>I forgot my password</h3>
<p>On the log-in screen choose <em>Forgot password?</em>. We email you a link that opens the app so you can choose a new one.</p>
<h3>How do I download my data?</h3>
<p>Me tab, then <em>Settings</em>. You can download everything the app holds about you as a file.</p>
<h3>How do I delete my account?</h3>
<p>Me tab, then <em>Settings</em>, then <em>Delete my account</em>. An account cannot be deleted while there is an upcoming confirmed booking, so cancel that first.</p>
<h3>How do I cancel the Team plan or get a refund?</h3>
<p>Subscriptions are managed by Apple: on your iPhone open Settings, tap your name, then Subscriptions. Refunds are handled by Apple at <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>.</p>
<h3>Someone asked me to pay to play a show</h3>
<p>That is against our rules. Artists never pay to perform. Please report it using <em>Report</em> in the app.</p></section>
</article>`;

const indexBody = `<article>
<p class="eyebrow">For UK artists, venues and promoters</p>
<h1>Find your next gig.</h1>
<p class="lede">Support Slot connects independent artists with the venues and promoters who need acts. Browse real gigs near you, apply in a few taps, get an offer, and add it to your calendar. Free for artists, and nobody takes a cut.</p>
<p class="badge">Coming soon to iPhone</p>
<section><h2>How it works</h2>
<ul>
<li><strong>Artists</strong> see real gigs near them and why each one fits their sound, then apply with a track and a short note.</li>
<li><strong>Promoters</strong> review applicants, shortlist, and send an offer. A booking is confirmed when the artist accepts.</li>
<li><strong>Everyone</strong> keeps messages, reviews and booked gigs in one place.</li>
<li>No pay-to-play, ever. The promoter and artist agree terms and arrange payment directly.</li>
</ul></section>
<section><h2>Read more</h2>
<p><a href="privacy.html">Privacy policy</a> · <a href="terms.html">Terms of service</a> · <a href="trust.html">Trust &amp; safety</a> · <a href="support.html">Support</a></p></section>
</article>`;

const css = `:root{--bg:#0a0a0b;--card:#17171a;--line:#2b2b30;--fg:#f4f2ec;--dim:#a9a7a0;--acid:#d6ff3f;--ink:#10140a}
@media (prefers-color-scheme:light){:root{--bg:#f4f2ec;--card:#ffffff;--line:#d9d5ca;--fg:#141414;--dim:#5f5c55;--acid:#4d6b00;--ink:#ffffff}}
*{box-sizing:border-box}html{-webkit-text-size-adjust:100%}
body{margin:0;background:var(--bg);color:var(--fg);font:17px/1.65 -apple-system,"SF Pro Text","Helvetica Neue",Arial,sans-serif}
header,footer{max-width:760px;margin:0 auto;padding:22px 20px}
header{display:flex;flex-wrap:wrap;gap:12px 24px;align-items:center;justify-content:space-between}
.logo{font-weight:800;letter-spacing:-.04em;text-transform:uppercase;font-size:22px;color:var(--fg);text-decoration:none}.logo i{font-style:normal;color:var(--acid)}
nav{display:flex;flex-wrap:wrap;gap:6px 18px}nav a{color:var(--dim);text-decoration:none;font-size:15px}nav a[aria-current],nav a:hover{color:var(--fg)}
main{max-width:760px;margin:0 auto;padding:8px 20px 40px}
h1{font-size:clamp(34px,7vw,52px);line-height:1.05;letter-spacing:-.03em;margin:.2em 0 .4em;text-transform:uppercase}
h2{font-size:22px;margin:2em 0 .5em;letter-spacing:-.01em}h3{font-size:17px;margin:1.4em 0 .2em}
p,li{color:var(--fg)}.lede{font-size:20px;color:var(--dim)}.meta{color:var(--dim);font-size:15px;margin-top:-.2em}
.eyebrow{font:600 13px ui-monospace,"SF Mono",Menlo,monospace;letter-spacing:.18em;text-transform:uppercase;color:var(--acid);margin:1.6em 0 0}
ul{padding-left:1.2em}li{margin:.35em 0}a{color:var(--acid)}
.badge{display:inline-block;background:var(--acid);color:var(--ink);font:700 13px ui-monospace,"SF Mono",Menlo,monospace;letter-spacing:.14em;text-transform:uppercase;padding:8px 12px;margin:.5em 0}
.contact{background:var(--card);border:1px solid var(--line);padding:6px 20px 14px;margin-top:2.4em}.contact h2{margin-top:.9em}
footer{border-top:1px solid var(--line);color:var(--dim);font-size:14px}footer a{color:var(--dim)}
`;

// ---- 4. Write everything ------------------------------------------------------
export function build() {
  const docs = parseLegal(fs.readFileSync(swiftPath, "utf8"));
  for (const k of ["terms", "privacy", "trust"]) if (!docs[k]?.sections.length) throw new Error(`Could not read the ${k} text from LegalContent.swift`);
  fs.rmSync(outDir, { recursive: true, force: true });
  fs.mkdirSync(outDir, { recursive: true });
  const files = {
    "index.html": page("index.html", "Find your next gig", "Support Slot connects independent UK artists with venues and promoters. Free for artists.", indexBody),
    "privacy.html": legalPage("privacy.html", docs.privacy),
    "terms.html": legalPage("terms.html", docs.terms),
    "trust.html": legalPage("trust.html", docs.trust),
    "support.html": page("support.html", "Support", "Get help with Support Slot.", supportBody),
    "style.css": css,
    ".nojekyll": "",
  };
  for (const [name, content] of Object.entries(files)) fs.writeFileSync(path.join(outDir, name), content);
  return { docs, files: Object.keys(files) };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { docs, files } = build();
  console.log(`Built ${files.filter((f) => f.endsWith(".html")).length} pages into ${path.relative(root, outDir)}`);
  console.log(`  terms: ${docs.terms.sections.length} sections, privacy: ${docs.privacy.sections.length}, trust: ${docs.trust.sections.length}`);
  if (missing.length) console.log(`  Still to fill in site/site.config.json: ${missing.join(", ")}`);
}
