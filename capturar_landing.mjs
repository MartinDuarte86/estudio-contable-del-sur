// Uso: node capturar_landing.mjs <URL> <segundos>
import { chromium } from "playwright";

const [, , url, segundosArg] = process.argv;
const segundos = parseInt(segundosArg || "20", 10);

const browser = await chromium.launch();
const context = await browser.newContext({
  viewport: { width: 405, height: 720 }, // proporción 9:16, igual que el reel final
  recordVideo: { dir: "videos_tmp", size: { width: 405, height: 720 } },
});
const page = await context.newPage();
await page.goto(url, { waitUntil: "networkidle" });

const pasos = 40;
const alturaTotal = await page.evaluate(() => document.body.scrollHeight);
for (let i = 0; i <= pasos; i++) {
  await page.evaluate((y) => window.scrollTo(0, y), (alturaTotal * i) / pasos);
  await page.waitForTimeout((segundos * 1000) / pasos);
}

await page.close();
await context.close();
await browser.close();
