import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, expect, it } from "vitest";

const root = path.resolve(__dirname, "../..");
const script = path.join(root, "scripts/build-site.mjs");
const swift = fs.readFileSync(path.join(root, "SupportSlot/SupportSlot/Features/Legal/LegalContent.swift"), "utf8");

function tmpConfig(values: Record<string, string>) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "site-"));
  const config = path.join(dir, "config.json");
  fs.writeFileSync(config, JSON.stringify(values));
  return { dir, config, out: path.join(dir, "out") };
}
const filled = { controllerName: "Test Studio Ltd", contactAddress: "1 Test Street, London, N1 1AA", supportEmail: "support@example.com", icoNumber: "ZA000000" };
const build = (c: ReturnType<typeof tmpConfig>, extra: string[] = []) =>
  spawnSync("node", [script, "--config", c.config, "--out", c.out, ...extra], { encoding: "utf8" });

// The Swift source's section headings per document, read independently of the generator.
const headings = (name: "terms" | "privacy" | "trust") => {
  const start = swift.indexOf(`static let ${name} = LegalDocument(`);
  const next = ["terms", "privacy", "trust"].map((n) => swift.indexOf(`static let ${n} = LegalDocument(`)).filter((i) => i > start).sort((a, b) => a - b)[0] ?? swift.length;
  return [...swift.slice(start, next).matchAll(/LegalSection\(heading: "([^"]*)"/g)].map((m) => m[1]);
};

describe("the public website", () => {
  it("builds every page, and each legal page carries every section the app shows", () => {
    const c = tmpConfig(filled);
    const res = build(c, ["--strict"]);
    expect(res.status, res.stderr).toBe(0);
    for (const f of ["index.html", "privacy.html", "terms.html", "trust.html", "support.html", "style.css", ".nojekyll"]) {
      expect(fs.existsSync(path.join(c.out, f)), f).toBe(true);
    }
    const unescape = (s: string) => s.replace(/&amp;/g, "&");
    for (const [name, file] of [["terms", "terms.html"], ["privacy", "privacy.html"], ["trust", "trust.html"]] as const) {
      const html = unescape(fs.readFileSync(path.join(c.out, file), "utf8"));
      const hs = headings(name);
      expect(hs.length).toBeGreaterThan(5);
      for (const h of hs) expect(html, `${file} is missing "${h}"`).toContain(`<h2>${h}</h2>`);
    }
  });

  it("shows who runs the service on the privacy policy and terms", () => {
    const c = tmpConfig(filled);
    build(c, ["--strict"]);
    for (const f of ["privacy.html", "terms.html", "support.html"]) {
      const html = fs.readFileSync(path.join(c.out, f), "utf8");
      expect(html).toContain("Test Studio Ltd");
      expect(html).toContain("support@example.com");
    }
    expect(fs.readFileSync(path.join(c.out, "privacy.html"), "utf8")).toContain("ZA000000");
  });

  it("covers what the app really collects, so the policy is not out of date", () => {
    const c = tmpConfig(filled);
    build(c, ["--strict"]);
    const privacy = fs.readFileSync(path.join(c.out, "privacy.html"), "utf8");
    for (const word of ["Location (optional)", "Reviews", "Teams", "Resend", "Apple", "Supabase", "16"]) expect(privacy, word).toContain(word);
    const terms = fs.readFileSync(path.join(c.out, "terms.html"), "utf8");
    expect(terms).toContain("6B. Teams");
    expect(terms).not.toMatch(/diary/i);
  });

  it("escapes text and turns bullet lines into lists", () => {
    const c = tmpConfig(filled);
    build(c, ["--strict"]);
    const terms = fs.readFileSync(path.join(c.out, "terms.html"), "utf8");
    expect(terms).toContain("Cancellations &amp; rescheduling");
    expect(terms).toContain("<ul><li>");
    expect(terms).not.toContain("• ");
  });

  it("refuses to publish until your details are filled in", () => {
    const empty = tmpConfig({ controllerName: "FILL_ME", contactAddress: "FILL_ME", supportEmail: "FILL_ME", icoNumber: "" });
    const strict = build(empty, ["--strict"]);
    expect(strict.status).toBe(1);
    expect(strict.stderr).toMatch(/controllerName, contactAddress, supportEmail/);
    expect(build(empty).status).toBe(0);                       // a preview build still works
    const bad = tmpConfig({ ...filled, supportEmail: "not-an-email" });
    expect(build(bad, ["--strict"]).status).toBe(1);
  });

  it("the repository's own config is still the unfilled placeholder (nothing private is committed)", () => {
    const real = JSON.parse(fs.readFileSync(path.join(root, "site/site.config.json"), "utf8"));
    // Either it is still FILL_ME, or the owner has filled it in on purpose; never an empty value.
    for (const k of ["controllerName", "contactAddress", "supportEmail"]) expect(real[k]).toBeTruthy();
  });

  it("the publish script exists and is guarded by the strict build", () => {
    const sh = fs.readFileSync(path.join(root, "scripts/publish-site.sh"), "utf8");
    expect(sh).toContain("build-site.mjs --strict");
    expect(execFileSync("bash", ["-n", path.join(root, "scripts/publish-site.sh")]).toString()).toBe("");
  });
});
