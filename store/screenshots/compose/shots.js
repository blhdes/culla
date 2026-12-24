// What goes around each screen in the App Store pictures. The workshop and the
// pictures themselves are drawn with this same file, so what's chosen there is
// what comes out.

export const LANGS = ["es-ES", "en-US", "de-DE", "fr-FR", "it", "ja", "pt-BR", "zh-Hans"];

// The screen's own size, in pixels of an iPhone 13.
export const SCREEN = { w: 1170, h: 2532 };

// The canvases the App Store asks for.
export const CANVAS = {
  iphone: { w: 1206, h: 2622 },
  ipad: { w: 2064, h: 2752 },
};

// `at`: where the caption goes when they alternate.
// `from`: with no frame, the slice of the screen left out at the top, so that it
// starts on a whole row and not halfway through a word.
export const SHOTS = [
  { name: "1-deck", look: "light", at: "bottom", from: 0.1262, photo: "01" },
  { name: "2-home", look: "dark", at: "bottom", from: 0.166, photo: "02" },
  { name: "3-insights", look: "light", at: "top", from: 0.035, photo: "12" },
  { name: "4-duplicates", look: "dark", at: "bottom", from: 0.108, photo: "27" },
  { name: "5-gallery", look: "light", at: "top", from: 0.057, photo: "03" },
  { name: "6-trash", look: "light", at: "bottom", from: 0.179, photo: "32" },
  { name: "7-wall", look: "dark", at: "top", from: 0.166, photo: "44" },
];

export const CAPTIONS = {
  "es-ES": ["Desliza y clasifica", "Empieza donde quieras", "Mira cuánto llevas", "Encuentra los duplicados", "Cada galería es un álbum", "Libera espacio", "Hazla tuya"],
  "en-US": ["Swipe to sort", "Start anywhere", "See how far you’ve come", "Spot the duplicates", "Every gallery is an album", "Free up space", "Make it yours"],
  "de-DE": ["Wischen und sortieren", "Fang an, wo du willst", "Sieh, wie weit du bist", "Finde Duplikate", "Jede Galerie ist ein Album", "Schaff Platz", "Mach sie zu deiner"],
  "fr-FR": ["Balayez pour trier", "Commencez où vous voulez", "Voyez vos progrès", "Repérez les doublons", "Chaque galerie est un album", "Libérez de l’espace", "À votre image"],
  it: ["Scorri per ordinare", "Inizia da dove vuoi", "Guarda i tuoi progressi", "Trova i duplicati", "Ogni galleria è un album", "Libera spazio", "Rendila tua"],
  ja: ["スワイプで整理", "好きなところから", "進み具合がひと目で", "重複を見つける", "ギャラリーがそのままアルバムに", "空き容量を増やす", "自分好みに"],
  "pt-BR": ["Deslize para organizar", "Comece de onde quiser", "Veja seu progresso", "Encontre as duplicatas", "Cada galeria é um álbum", "Libere espaço", "Deixe com a sua cara"],
  "zh-Hans": ["滑动即可整理", "从任意时间开始", "进度一目了然", "找出重复照片", "每个影集都是相册", "释放空间", "随心定制"],
};

// Letter spacing that suits each typeface at this size, in em.
export const FONTS = {
  Inter: -0.035,
  Outfit: -0.02,
  "DM Sans": -0.035,
  Manrope: -0.035,
  "Cormorant Garamond": -0.02,
};

export function caption(index, lang, style) {
  const text = CAPTIONS[lang][index];
  // German nouns keep their capital letter: without it they're misspelt.
  if (!style.lower || lang === "de-DE") return text;
  return text.toLocaleLowerCase(lang);
}

export function place(index, style) {
  return style.caption === "alternate" ? SHOTS[index].at : style.caption;
}

// One picture. `screens` and `photos` are the folders with the images.
export function shot(index, lang, style, device, { screens, photos, ext = "png" }) {
  const { name, look, from, photo } = SHOTS[index];
  const size = CANVAS[device];
  const vars = `--w:${size.w};--h:${size.h};--size:${style.size};--scale:${style.scale};--from:${from};` +
    `--shadow:${style.shadow / 100};--weight:${style.weight};--font:'${style.font}';--spacing:${FONTS[style.font]}em`;
  return `<section class="shot" style="${vars}" data-shot="${name}" data-look="${look}" data-device="${device}"` +
    ` data-ground="${style.ground}" data-screen="${style.screen}" data-at="${place(index, style)}" data-align="${style.align}">` +
    (style.ground === "photo" ? `<img class="ground" src="${photos}/${photo}.jpg" alt="">` : "") +
    `<h1 lang="${lang}"><span>${caption(index, lang, style)}</span></h1>` +
    `<div class="screen"><img src="${screens}/${lang}/${name}.${ext}" alt=""></div></section>`;
}

// The line that's copied from the workshop, and back.
export const DEFAULTS = {
  font: "Inter", weight: 600, size: 4.4, caption: "top", align: "start", lower: false,
  ground: "screen", screen: "bare", scale: 84, shadow: 0,
};
export function line(style) {
  const values = Object.keys(DEFAULTS).map((key) => `${key}: ${JSON.stringify(style[key])}`);
  return `StoreShots(${values.join(", ")})`;
}
