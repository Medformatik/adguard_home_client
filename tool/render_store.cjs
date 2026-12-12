// Uses the local, optional dependencies listed in tool/README.md.
const { chromium } = require('../build/store/node_modules/playwright-core');
const { mkdirSync, writeFileSync } = require('node:fs');
const { join, dirname } = require('node:path');
const { pathToFileURL } = require('node:url');
const assert = require('node:assert/strict');

async function render() {
  const template = pathToFileURL(join(__dirname, 'play_store_screenshots.html'));
  const output = join(__dirname, '../assets/images');
  const browser = await chromium.launch({ channel: 'chrome' });
  try {
    const page = await browser.newPage({ offline: true });
    const files = new Map();
    async function save(file) {
      const png = await page.screenshot();
      assert.equal(png[25], 2, 'Expected RGB PNG without alpha');
      assert.ok(png.length < 8 * 1024 * 1024);
      files.set(file, png);
    }

    for (const slide of ['banner', 'readme', 1, 2, 3, 4, 5, 6, 7, 8]) {
      template.searchParams.set('slide', slide);
      await page.goto(template.href);
      const { name, width, height } = await page.evaluate(async () => {
        const main = document.querySelector('main');
        const title = document.querySelector('h1');
        const fonts = await document.fonts.load('750 100px Outfit');
        if (!fonts.length || title.scrollWidth > title.clientWidth) {
          throw new Error('Check title width and Outfit installation');
        }
        const screen = main.querySelector('img');
        if (screen) {
          await screen.decode();
          if (screen.naturalWidth !== 900 || screen.naturalHeight !== 1530) {
            throw new Error('Unexpected capture dimensions for ' + screen.src);
          }
        }
        return { name: main.dataset.name, width: main.offsetWidth, height: main.offsetHeight };
      });
      const expected = slide === 'banner' ? [1024, 500] : slide === 'readme' ? [1600, 360] : [1080, 1920];
      assert.deepEqual([width, height], expected);
      await page.setViewportSize({ width, height });
      const file = typeof slide === 'number' ? 'screenshots/phone/0' + slide + '-' + name : name;
      await save(slide === 'readme' ? name : 'play-store/' + file);
    }

    // Play asks for unadorned tablet UI. Flatten to RGB at the original size.
    for (const [device, width, height] of [['tablet-7', 1296, 2304], ['tablet-10', 1566, 2784]]) {
      await page.setViewportSize({ width, height });
      for (const name of ['01-dashboard', '02-log', '03-dns', '04-services']) {
        const path = join(__dirname, '../build/store/screens', device + '-' + name + '.png');
        await page.goto(pathToFileURL(path).href);
        const image = page.locator('img');
        assert.deepEqual(await image.evaluate(img => [img.naturalWidth, img.naturalHeight]), [width, height]);
        assert.deepEqual(await image.boundingBox(), { x: 0, y: 0, width, height });
        await save('play-store/screenshots/' + device + '/' + name);
      }
    }
    assert.equal(files.size, 18);
    for (const [file, png] of files) {
      const path = join(output, file + '.png');
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, png);
      console.log(file, png.length);
    }
  } finally {
    await browser.close();
  }
}

render().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
