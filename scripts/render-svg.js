// Render SVG ke PNG untuk aset dokumentasi.
// Pakai: npm i @resvg/resvg-js && node scripts/render-svg.js docs/assets/logo.svg docs/assets/logo.png 512
const { Resvg } = require('@resvg/resvg-js');
const fs = require('fs');
const [,, input, output, width] = process.argv;
const svg = fs.readFileSync(input, 'utf8');
const r = new Resvg(svg, { fitTo: { mode: 'width', value: parseInt(width) }, font: { loadSystemFonts: true, defaultFontFamily: 'JetBrains Mono' } });
fs.writeFileSync(output, r.render().asPng());
