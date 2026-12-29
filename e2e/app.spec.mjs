import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";
import { PlaywrightAgent } from "@midscene/web/playwright";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "..");
const DOCS = path.join(ROOT, "docs");
const ENGINE = path.join(DOCS, "engine", "moondash.js");
const CACHE_DIR = path.join(HERE, "cache");
const ORIGIN = "http://moonstack.local";

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
  ".json": "application/json; charset=utf-8",
  ".txt": "text/plain; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
};

function ensureEngine() {
  if (fs.existsSync(ENGINE) && fs.statSync(ENGINE).size > 0) return;
  execFileSync("moon", ["build", "--target", "js", "--release", "src/examples/browser"], {
    cwd: ROOT,
    stdio: "inherit",
  });
  fs.mkdirSync(path.dirname(ENGINE), { recursive: true });
  fs.copyFileSync(
    path.join(ROOT, "_build", "js", "release", "build", "examples", "browser", "browser.js"),
    ENGINE
  );
}

async function mountStaticDocs(page) {
  await page.route(`${ORIGIN}/**`, async (route) => {
    const u = new URL(route.request().url());
    let rel = decodeURIComponent(u.pathname);
    if (rel === "/") rel = "/index.html";
    const full = path.resolve(DOCS, "." + rel);
    if (!full.startsWith(DOCS) || !fs.existsSync(full) || fs.statSync(full).isDirectory()) {
      await route.fulfill({ status: 404, body: "Not found" });
      return;
    }
    const ext = path.extname(full).toLowerCase();
    await route.fulfill({
      status: 200,
      contentType: MIME[ext] || "application/octet-stream",
      body: fs.readFileSync(full),
    });
  });
}

test("black-box user operates live dashboard, switches themes and visits editions", async ({ page }) => {
  ensureEngine();
  fs.mkdirSync(CACHE_DIR, { recursive: true });
  await mountStaticDocs(page);

  const errors = [];
  page.on("pageerror", (e) => errors.push(`pageerror: ${e.message}`));
  page.on("console", (m) => {
    if (m.type() === "error") errors.push(`console.error: ${m.text()}`);
  });

  await page.emulateMedia({ colorScheme: "light" });
  await page.goto(`${ORIGIN}/index.html`);
  await page.waitForLoadState("networkidle");
  await expect(page.locator("[data-bind='kpi.revenue']")).not.toHaveText("—", { timeout: 10000 });
  const initialRevenue = (await page.locator("[data-bind='kpi.revenue']").textContent())?.trim();

  const hasKey = Boolean(process.env.MIDSCENE_MODEL_API_KEY);
  const agent = new PlaywrightAgent(page, {
    cache: {
      id: "moondash-site",
      cacheDir: CACHE_DIR,
      strategy: hasKey ? "read-write" : "read-only",
    },
    generateReport: false,
    autoPrintReportMsg: false,
  });

  // Toggle Night theme via visible button and verify palette + logo swap
  await agent.aiAct("Click the Night theme button");
  await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
  await expect(page.locator(".brand .logo-night")).toBeVisible();
  await expect(page.locator(".brand .logo-day")).toBeHidden();

  // Switch back to Day theme
  await agent.aiAct("Click the Day theme button");
  await expect(page.locator("html")).toHaveAttribute("data-theme", "light");
  await expect(page.locator(".brand .logo-day")).toBeVisible();

  // Filter live operating desk by clicking North region chip
  await agent.aiAct("Click the North region filter chip in the live operating desk");
  await page.waitForTimeout(200);
  const northRevenue = (await page.locator("[data-bind='kpi.revenue']").textContent())?.trim();
  expect(northRevenue).not.toEqual(initialRevenue);
  await expect(page.locator("[data-desk-scope]")).toContainText("North");

  // Navigate to Signal desk showcase page via visible nav link
  await agent.aiAct("Click the Signal desk navigation link");
  await page.waitForURL("**/showcase.html");
  await page.waitForLoadState("networkidle");
  await expect(page.locator("[data-bind='kpi.revenue']")).not.toHaveText("—", { timeout: 10000 });
  const baseShowcaseRevenue = (await page.locator("[data-bind='kpi.revenue']").textContent())?.trim();

  // Switch scenario to Upside and verify readout updates
  await agent.aiAct("Click the Upside scenario button");
  await page.waitForTimeout(200);
  const upsideRevenue = (await page.locator("[data-bind='kpi.revenue']").textContent())?.trim();
  expect(upsideRevenue).not.toEqual(baseShowcaseRevenue);

  if (hasKey) {
    await agent.aiAssert(
      "The live operating desk displays a scoped revenue readout, a bar or line chart, and a callback graph panel with numbered step tags 01 to 04."
    );
  } else {
    await expect(page.locator(".cb-step")).toHaveCount(4);
    await expect(page.locator(".scope-svg svg")).toBeVisible();
  }

  // Special editions load cleanly with zero errors
  await page.goto(`${ORIGIN}/board-briefing.html`);
  await page.waitForLoadState("networkidle");
  await expect(page.locator("h1")).toContainText("board briefing");

  await page.goto(`${ORIGIN}/annual-edition.html`);
  await page.waitForLoadState("networkidle");
  await expect(page.locator("h1")).toContainText("annual");

  // Mobile 390px horizontal overflow check on index and showcase
  await page.setViewportSize({ width: 390, height: 844 });
  for (const target of ["index.html", "showcase.html"]) {
    await page.goto(`${ORIGIN}/${target}`);
    await page.waitForLoadState("networkidle");
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1);
    expect(overflow, `${target} overflow at 390px`).toBe(false);
  }

  expect(errors).toEqual([]);
});
