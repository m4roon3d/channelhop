// Opens the site in a phone-sized and a desktop-sized browser, goes through the guide, a show,
// show search, topics, multi-view, audio only and kids mode, and saves a picture of each.
// Any error the page throws fails the check. Used by .github/workflows/site-check.yml.
// Usage: node tools/site_check.mjs http://localhost:8000/ out-dir
import { chromium } from 'playwright';
import fs from 'node:fs';

const [base, out] = [process.argv[2] || 'http://localhost:8000/', process.argv[3] || 'shots'];
fs.mkdirSync(out, { recursive: true });
const errors = [], notes = [];
const browser = await chromium.launch();

async function run(name, viewport, mobile) {
  const ctx = await browser.newContext({ viewport, isMobile: mobile, hasTouch: mobile, deviceScaleFactor: 1, timezoneId: 'Asia/Kolkata', locale: 'en-IN' });
  const page = await ctx.newPage();
  page.on('pageerror', e => errors.push(`${name}: ${e.message}`));
  page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|net::|hls|CORS|Mixed Content|youtube|gstatic|googleapis|mediaSession/i.test(m.text())) errors.push(`${name} console: ${m.text()}`); });
  const shot = async n => page.screenshot({ path: `${out}/${name}-${n}.png` });
  const go = async h => { await page.evaluate(x => { location.hash = x; }, h); await page.waitForTimeout(900); };
  await page.goto(base + '#home', { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => document.querySelectorAll('#rails .rail').length > 2, null, { timeout: 30000 });
  await page.evaluate(() => { const b = document.getElementById('tno'); if (b && !b.closest('[hidden]')) b.click(); });
  await shot('home');

  // The guide
  await go('tvguide');
  await page.waitForSelector('#tvrows .tvr, #tvn:not([hidden])', { timeout: 30000, state: 'attached' });
  const rows = await page.locator('#tvrows .tvr').count();
  notes.push(`${name}: first row box ${JSON.stringify(await page.locator('#tvrows .tvr').first().boundingBox().catch(() => null))}, grid ${JSON.stringify(await page.locator('#tvg').boundingBox())}`);
  notes.push(`${name}: guide shows ${rows} rows, ${await page.locator('#tvw').textContent()}`);
  await shot('guide');
  const live = page.locator('#tvrows .sh.on').first();
  if (await live.count()) {
    await live.click();
    await page.waitForTimeout(1500);
    await shot('show');
    notes.push(`${name}: show sheet: ${(await page.locator('#shb').innerText()).slice(0, 160).replace(/\n/g, ' | ')}`);
    await page.click('#shx');
  }
  const later = page.locator('#tvrows .sh:not(.on)').nth(6);
  if (await later.count()) {
    await later.click();
    await page.waitForTimeout(800);
    if (await page.locator('#sir').count()) { await page.click('#sir'); await page.waitForTimeout(300); notes.push(`${name}: reminder button now says ${await page.locator('#sir').innerText()}`); }
    await shot('later-show');
    await page.click('#shx');
  }
  await page.locator('#tvd button').nth(1).click().catch(() => {});
  await page.waitForTimeout(1200);
  await shot('guide-tomorrow');
  await page.fill('#tvq', 'news');
  await page.waitForTimeout(2500);
  notes.push(`${name}: show search 'news': ${(await page.locator('#tvf h2').textContent().catch(() => 'none'))}`);
  await shot('find-show');
  await page.fill('#tvq', '');

  // Topics
  await go('browse');
  await shot('browse');

  // Shows: web series, one series, short films, one film. YouTube fills in the players
  await go('shows');
  await page.waitForSelector('#shows .grid .card', { timeout: 20000 });
  notes.push(`${name}: web series on the shelf: ${await page.locator('#shows .grid .card').count()}`);
  await shot('shows');
  await page.locator('#slangs [data-sl=tam]').click();
  await page.waitForTimeout(300);
  notes.push(`${name}: Tamil web series: ${await page.locator('#shows .grid .card').count()}`);
  await go('series-aspirants');
  await page.waitForSelector('#shows .eps button', { timeout: 20000 });
  await page.waitForTimeout(3000);
  notes.push(`${name}: series page: ${await page.locator('#shows h1').textContent()}, ${await page.locator('#shows .eps button').count()} episodes`);
  await shot('series-one');
  await go('shorts');
  await page.locator('#slangs [data-sl=""]').click();
  await page.waitForSelector('#shows .grid .card', { timeout: 20000 });
  notes.push(`${name}: short films on the shelf: ${await page.locator('#shows .grid .card').count()}`);
  await shot('shorts');
  await go('short-chutney');
  await page.waitForSelector('#shows .shead h1', { timeout: 20000 });
  await page.waitForTimeout(3000);
  await shot('short-one');
  await go('browse');
  const tops = await page.locator('.gen.tops a').count();
  notes.push(`${name}: ${tops} topics in Browse`);
  await page.locator('#shelf h2', { hasText: 'Topics' }).scrollIntoViewIfNeeded().catch(() => {});
  await shot('topics');
  await go('topic-food');
  await shot('topic-food');
  await go('browse');
  await page.fill('#q', 'cricket');
  await page.waitForTimeout(2500);
  await shot('search-cricket');
  await page.fill('#q', '');

  // Player: audio only, then multi-view
  await page.evaluate(() => { location.hash = 'live'; });
  await page.waitForTimeout(3000);
  await page.click('#aud').catch(e => errors.push(`${name}: audio only button: ${e.message}`));
  await page.waitForTimeout(1500);
  await shot('audio-only');
  await page.click('#aud').catch(() => {});
  await page.click('#mvb').catch(e => errors.push(`${name}: multi-view button: ${e.message}`));
  await page.waitForTimeout(1500);
  if (await page.locator('#mva').count()) {
    await page.click('#mva');
    await page.waitForTimeout(500);
    await page.locator('#shb button').first().click().catch(() => {});
    await page.waitForTimeout(6000);
  }
  notes.push(`${name}: multi-view tiles ${await page.locator('#mvg .mvt:not(.add)').count()}, playing ${await page.locator('#mvg .mvt.live').count()}`);
  await shot('multi');
  await page.click('#mvx').catch(() => {});
  await page.waitForTimeout(800);

  // Kids mode on, then off with the PIN
  await go('mine');
  await page.click('#kidb');
  for (const v of ['1234', '1234']) { await page.fill('#pinv', v); await page.click('#pino'); await page.waitForTimeout(400); }
  await page.waitForTimeout(500);
  await go('home');
  await shot('kids-home');
  notes.push(`${name}: kids mode badge shown: ${await page.locator('#kid').isVisible()}`);
  await go('browse');
  await shot('kids-browse');
  await go('mine');
  await page.click('#kidb');
  await page.fill('#pinv', '1234');
  await page.click('#pino');
  await page.waitForTimeout(600);
  notes.push(`${name}: kids mode after PIN: ${await page.locator('#kid').isVisible() ? 'still on' : 'off'}`);
  await ctx.close();
}

for (const [n, v, m] of [['phone', { width: 390, height: 844 }, true], ['wide', { width: 1366, height: 900 }, false]]) {
  try { await run(n, v, m); } catch (e) { errors.push(`${n}: stopped: ${e.message.split('\n')[0]}`); }
}
await browser.close();
fs.writeFileSync(`${out}/notes.txt`, [...notes, '', 'Errors:', ...errors].join('\n') + '\n');
console.log(notes.join('\n'));
if (errors.length) { console.error(errors.join('\n')); process.exit(1); }
