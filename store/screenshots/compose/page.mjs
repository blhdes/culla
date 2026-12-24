// Writes the page HyperFrames takes the pictures from: every screen of one
// device in the languages asked for, one per second.
//   node page.mjs <folder> <iphone|ipad> '<style as JSON>' es-ES ja …
import { readFileSync, writeFileSync } from "node:fs";
import { CANVAS, CAPTIONS, DEFAULTS, LANGS, SHOTS, shot } from "./shots.js";

const [folder, device, json, ...wanted] = process.argv.slice(2);
const style = { ...DEFAULTS, ...JSON.parse(json || "{}") };
const langs = wanted.length ? wanted : LANGS;
const { w, h } = CANVAS[device];
const css = readFileSync(new URL("shots.css", import.meta.url), "utf8");
const chinese = readFileSync(new URL("fonts/noto-sans-sc-600.txt", import.meta.url), "utf8");
const missing = [...CAPTIONS["zh-Hans"].join("")].filter((character) => !chinese.includes(character));
if (missing.length) throw new Error(`The Chinese typeface has no ${missing.join(" ")}: run fonts/chinese.sh`);
const all = langs.flatMap((lang) => SHOTS.map((_, index) => ({ lang, index })));
const clips = all.map(({ lang, index }, second) =>
  `<div id="clip-${second}" class="clip" data-start="${second}" data-duration="1" data-track-index="0">` +
  shot(index, lang, style, device, { screens: "raw", photos: "photos" }) + "</div>").join("\n");
writeFileSync(`${folder}/index.html`, `<!doctype html><html lang="en"><head><meta charset="utf-8"><style>
@font-face{font-family:"Noto Sans SC";font-weight:400 800;src:url("fonts/noto-sans-sc-600.woff2") format("woff2")}
*{margin:0;box-sizing:border-box} body{width:${w}px;height:${h}px;overflow:hidden}
#root{position:relative;width:${w}px;height:${h}px;overflow:hidden} .clip{position:absolute;inset:0}
${css}</style></head><body>
<div id="root" data-composition-id="main" data-no-timeline data-start="0" data-duration="${all.length}" data-width="${w}" data-height="${h}">
${clips}
</div></body></html>`);
console.log(all.map((_, second) => second + 0.5).join(","));
