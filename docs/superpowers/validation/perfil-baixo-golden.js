/* Golden master do portfólio estático. Captura estrutura + estilo computado,
   nunca pixels: a página tem animação CSS e screenshot não é determinístico.
   Uso: node golden.js <url> <arquivo-de-saida> */
const { chromium } = require('playwright');

const [url, out] = process.argv.slice(2);

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  await page.goto(url, { waitUntil: 'load' });
  // animação de entrada é infinita em partes da página: congela tudo antes de medir
  await page.addStyleTag({ content: '*,*::before,*::after{animation:none!important;transition:none!important}' });
  // sem isso a largura sai medida na fonte de fallback em ~1 execução a cada 3
  await page.evaluate(() => document.fonts.ready);

  const snapshot = await page.evaluate(() => {
    const props = ['display', 'position', 'color', 'background-color', 'font-family',
                   'font-size', 'font-weight', 'margin', 'padding', 'width', 'height'];
    return [...document.querySelectorAll('body *')].map(el => {
      const cs = getComputedStyle(el);
      const style = {};
      for (const p of props) style[p] = cs.getPropertyValue(p);
      return {
        tag: el.tagName,
        id: el.id || null,
        cls: el.className && typeof el.className === 'string' ? el.className : null,
        text: (el.childElementCount === 0 ? el.textContent : '').trim().slice(0, 80) || null,
        href: el.getAttribute('href') || null,
        src: el.getAttribute('src') || null,
        style,
      };
    });
  });

  await browser.close();
  require('fs').writeFileSync(out, JSON.stringify(snapshot, null, 1));
  console.log(`${snapshot.length} elementos -> ${out}`);
})();
