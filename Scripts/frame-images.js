// Draws each README picture or animation inside a rounded box together with its caption, so it
// is clear which caption goes with which picture (GitHub strips CSS from READMEs, so the box is
// part of the image). Run from the repo root: node Scripts/frame-images.js
// Needs Node with Playwright, and Python 3 with Pillow for the animations.
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const path = require('path');
const fs = require('fs');

const IMG = path.resolve('docs/images');
const OUT = path.join(IMG, 'framed');
const ITEMS = [
  { out: 'demo.gif', gif: 'demo.gif',
    cap: '<b>One click per window:</b> left half, right half, thirds with Option or a right-click, and on to a second display.' },
  { out: 'buttons.png', row: ['buttons-halves.png', 'buttons-thirds.png', 'buttons-quarters.png'], rowWidths: [252, 236, 236],
    cap: 'Two buttons for halves, three for thirds while you hold Option or after you right-click a button, and four for quarters after a second right-click on a 4K display.' },
  { out: 'how-halves.png', still: 'how-halves.png',
    cap: '<b>Click the button under the red light, and the window fills the left half.</b> The one under the green light does the right half.' },
  { out: 'how-thirds.png', still: 'how-thirds.png',
    cap: '<b>Hold Option, or right-click any button, and every window gets three buttons</b>, for the left, center and right thirds. Option shows them while you hold it; a right-click makes thirds the default.' },
  { out: 'how-quarters.png', still: 'how-quarters.png',
    cap: '<b>On a display 4K wide or more, right-click again and every window gets four buttons</b>, for the left, center-left, center-right and right quarters. A third right-click goes back to halves.' },
  { out: 'two-displays.gif', gif: 'two-displays.gif',
    cap: '<b>Two displays:</b> a › beside the buttons sends the window to the display on the right, still a left half. A ‹ on its left brings it back.' },
  { out: 'linked-resize.gif', gif: 'linked-resize.gif',
    cap: '<b>Hold ⌘ and drag the edge two side-by-side windows share</b>, and both resize together: one gets wider, the other narrower, with no gap.' },
  { out: 'green-corners.gif', gif: 'green-corners.gif',
    cap: '<b>Green corners:</b> click a triangle to stretch that side, to the next window or the screen edge.' },
  { out: 'stage-manager-drop.gif', gif: 'stage-manager-drop.gif',
    cap: '<b>Drag a half in from Stage Manager and let it go roughly where it belongs</b>: GreenTile snaps it onto the half, and its icon says so.' },
];

const CSS = `
  html,body{margin:0;background:transparent}
  .box{display:inline-block;box-sizing:border-box;background:#fff;border:1.5px solid #d0d7de;border-radius:16px;
       padding:14px 14px 12px;font:15px/1.45 Inter,"Helvetica Neue",Arial,sans-serif;color:#1f2328}
  .media{display:block;border-radius:8px;overflow:hidden}
  .media img{display:block}
  .row{display:flex;justify-content:center;gap:18px;align-items:flex-end}
  .row img{display:block}
  .cap{margin:10px 6px 0;text-align:center}
  .cap b{font-weight:650}`;

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const browser = await chromium.launch();
  for (const item of ITEMS) {
    const isGif = !!item.gif;
    const page = await browser.newPage({ viewport: { width: 1200, height: 900 }, deviceScaleFactor: isGif ? 1 : 2 });
    let media;
    if (isGif) {
      const [w, h] = JSON.parse(execFileSync('python3', ['-c',
        `from PIL import Image; im=Image.open(${JSON.stringify(path.join(IMG, item.gif))}); print([im.width, im.height])`]).toString());
      media = `<div class="media" id="hole" style="width:${w}px;height:${h}px;background:#fff"></div>`;
    } else if (item.row) {
      media = `<div class="row">${item.row.map((f, i) => `<img src="file://${path.join(IMG, f)}" width="${item.rowWidths[i]}">`).join('')}</div>`;
    } else {
      media = `<div class="media"><img src="file://${path.join(IMG, item.still)}" width="990"></div>`;
    }
    const width = isGif || item.still ? 990 + 31 : 860;
    // Written to a file and opened from there, so the page may load the pictures beside it.
    const html = path.join(OUT, '.page.html');
    fs.writeFileSync(html, `<meta charset="utf-8"><style>${CSS}</style><div class="box" id="box" style="width:${width}px">${media}<div class="cap">${item.cap}</div></div>`);
    await page.goto('file://' + html);
    await page.evaluate(() => document.fonts.ready);
    await page.waitForLoadState('networkidle');
    const box = await page.$('#box');
    if (!isGif) {
      await box.screenshot({ path: path.join(OUT, item.out), omitBackground: true });
      continue;
    }
    const chrome = path.join(OUT, '.chrome.png');
    await box.screenshot({ path: chrome, omitBackground: true });
    const bb = await box.boundingBox(), hb = await (await page.$('#hole')).boundingBox();
    execFileSync('python3', [path.join(__dirname, 'frame-gif.py'), chrome, path.join(IMG, item.gif), path.join(OUT, item.out),
      String(Math.round(hb.x - bb.x)), String(Math.round(hb.y - bb.y))], { stdio: 'inherit' });
    fs.unlinkSync(chrome);
  }
  fs.rmSync(path.join(OUT, '.page.html'), { force: true });
  await browser.close();
})();
