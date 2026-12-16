// Draws the GUI trees from build_preview.py as HTML and screenshots them.
//   node tools/preview/render.js [screen ...]   ->  docs/mockups/shop_<screen>.png
// A preview renderer, not Roblox: layout rules follow Roblox's (scale + offset,
// anchor points, Sibling z-order, UIListLayout/UIGridLayout, UICorner, UIStroke,
// UIGradient, UIScale), and fonts are close stand-ins (Montserrat for Gotham).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const HERE = __dirname;
const OUT = path.join(HERE, '..', '..', 'docs', 'mockups');
const screens = JSON.parse(fs.readFileSync(path.join(HERE, 'out', 'screens.json'), 'utf8'));
const NAMES = { featured: '10_shop_featured', pass: '11_shop_ascent_pass', vip: '12_shop_vip', chests: '13_shop_chests', shards: '14_shop_shards', bag: '15_shop_bag', reveal: '16_shop_chest_reveal' };

const GUI = new Set(['Frame', 'TextLabel', 'TextButton', 'ImageLabel', 'ScrollingFrame', 'CanvasGroup']);
const ud = (u, size) => (u ? u.Scale * size + u.Offset : 0);
const clamp01 = (x) => Math.max(0, Math.min(1, x));
const rgb = (c, a = 1) => `rgba(${Math.round(c.R * 255)},${Math.round(c.G * 255)},${Math.round(c.B * 255)},${clamp01(a).toFixed(3)})`;
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

function seqAt(kps, t, isColour) {
  for (let i = 0; i < kps.length - 1; i++) {
    const a = kps[i], b = kps[i + 1];
    if (t >= a.Time && t <= b.Time) {
      const k = b.Time === a.Time ? 0 : (t - a.Time) / (b.Time - a.Time);
      if (isColour) return { R: a.Value.R + (b.Value.R - a.Value.R) * k, G: a.Value.G + (b.Value.G - a.Value.G) * k, B: a.Value.B + (b.Value.B - a.Value.B) * k };
      return a.Value + (b.Value - a.Value) * k;
    }
  }
  return kps[kps.length - 1].Value;
}

// Roblox UIGradient -> CSS linear-gradient. Colour multiplies `base`, transparency multiplies alpha.
function gradientCss(g, base, baseAlpha) {
  const cks = (g.Color && g.Color.Keypoints) || [{ Time: 0, Value: { R: 1, G: 1, B: 1 } }, { Time: 1, Value: { R: 1, G: 1, B: 1 } }];
  const tks = (g.Transparency && g.Transparency.Keypoints) || [{ Time: 0, Value: 0 }, { Time: 1, Value: 0 }];
  const times = [...new Set([...cks.map((k) => k.Time), ...tks.map((k) => k.Time)])].sort((a, b) => a - b);
  const stops = times.map((t) => {
    const c = seqAt(cks, t, true);
    const a = baseAlpha * (1 - seqAt(tks, t, false));
    return `${rgb({ R: c.R * base.R, G: c.G * base.G, B: c.B * base.B }, a)} ${(t * 100).toFixed(1)}%`;
  });
  return `linear-gradient(${90 + (g.Rotation || 0)}deg, ${stops.join(', ')})`;
}

function fontCss(p) {
  if (p.FontFace) {
    const w = { Heavy: 900, Bold: 700, Medium: 500, Regular: 400 }[p.FontFace.Weight] || 400;
    return `font-family:Montserrat;font-weight:${w};font-style:${p.FontFace.Style === 'Italic' ? 'italic' : 'normal'};`;
  }
  switch (p.Font) {
    case 'Bodoni': return "font-family:'Bodoni Moda',serif;font-weight:700;";
    case 'GothamBlack': return 'font-family:Montserrat;font-weight:900;';
    case 'GothamBold': return 'font-family:Montserrat;font-weight:700;';
    case 'GothamMedium': return 'font-family:Montserrat;font-weight:500;';
    default: return 'font-family:Montserrat;font-weight:600;';
  }
}

function render(node, pw, ph, flow, cell) {
  const p = node.props;
  if (!GUI.has(node.class) || p.Visible === false) return '';
  const mods = {};
  const strokes = [];
  for (const c of node.children) {
    if (c.class === 'UIStroke') strokes.push(c.props);
    else if (!GUI.has(c.class)) mods[c.class] = c.props;
  }
  let w = cell ? cell.w : ud(p.Size.X, pw);
  let h = cell ? cell.h : ud(p.Size.Y, ph);
  const isText = (node.class === 'TextLabel' || node.class === 'TextButton') && p.Text;
  const autoX = p.AutomaticSize === 'X';
  let st = `position:${flow ? 'relative' : 'absolute'};z-index:${p.ZIndex || 1};flex:none;box-sizing:border-box;`;
  // Scale parts stay as CSS percentages so they follow a parent that AutomaticSize grows.
  const ax = p.AnchorPoint ? p.AnchorPoint.X : 0, ay = p.AnchorPoint ? p.AnchorPoint.Y : 0;
  const calc = (pct, px) => `calc(${(pct * 100).toFixed(4)}% + ${px.toFixed(2)}px)`;
  if (!flow) {
    const S = p.Size, P = p.Position;
    const wx = cell ? [0, cell.w] : [S.X.Scale, S.X.Offset];
    const hy = cell ? [0, cell.h] : [S.Y.Scale, S.Y.Offset];
    st += `left:${calc(P.X.Scale - ax * wx[0], P.X.Offset - ax * wx[1])};top:${calc(P.Y.Scale - ay * hy[0], P.Y.Offset - ay * hy[1])};`;
    st += autoX ? `min-width:${w}px;width:max-content;` : `width:${calc(wx[0], wx[1])};`;
    st += `height:${calc(hy[0], hy[1])};`;
  } else {
    st += autoX ? `min-width:${w}px;width:max-content;height:${h}px;` : `width:${w}px;height:${h}px;`;
  }
  const tf = [];
  if (p.Rotation) tf.push(`rotate(${p.Rotation}deg)`);
  if (mods.UIScale && mods.UIScale.Scale !== 1) tf.push(`scale(${mods.UIScale.Scale})`);
  if (tf.length) st += `transform:${tf.join(' ')};transform-origin:50% 50%;`;
  const bgA = 1 - (p.BackgroundTransparency ?? 0);
  if (bgA > 0 && p.BackgroundColor3) {
    st += mods.UIGradient && !isText ? `background:${gradientCss(mods.UIGradient, p.BackgroundColor3, bgA)};` : `background:${rgb(p.BackgroundColor3, bgA)};`;
  }
  if (mods.UICorner) {
    const r = Math.min(ud(mods.UICorner.CornerRadius, Math.min(w, h)), Math.min(w, h) / 2);
    st += `border-radius:${r}px;`;
  }
  const shadows = strokes.filter((s) => !(isText && s.ApplyStrokeMode === 'Contextual')).map((s) => `0 0 0 ${s.Thickness}px ${rgb(s.Color, 1 - s.Transparency)}`);
  if (shadows.length) st += `box-shadow:${shadows.join(',')};`;
  if (node.class === 'ScrollingFrame' || node.class === 'CanvasGroup' || p.ClipsDescendants) st += 'overflow:hidden;';

  // Padding
  const pad = mods.UIPadding || {};
  const pl = ud(pad.PaddingLeft, w), pr = ud(pad.PaddingRight, w), pt = ud(pad.PaddingTop, h), pb = ud(pad.PaddingBottom, h);
  const cw = w - pl - pr, ch = h - pt - pb;

  // Children
  const kids = node.children.filter((c) => GUI.has(c.class));
  let inner = '';
  if (mods.UIListLayout || mods.UIGridLayout) {
    const sorted = kids.map((k, i) => [k, i]).sort((a, b) => (a[0].props.LayoutOrder || 0) - (b[0].props.LayoutOrder || 0) || a[1] - b[1]).map((x) => x[0]);
    let fl = `position:absolute;left:${pl}px;top:${pt}px;right:${pr}px;bottom:${pb}px;display:flex;`;
    let cellSize = null;
    if (mods.UIGridLayout) {
      const g = mods.UIGridLayout;
      cellSize = { w: ud(g.CellSize.X, cw), h: ud(g.CellSize.Y, ch) };
      fl += `flex-wrap:wrap;align-content:flex-start;column-gap:${ud(g.CellPadding.X, cw)}px;row-gap:${ud(g.CellPadding.Y, ch)}px;`;
    } else {
      const l = mods.UIListLayout;
      const horiz = l.FillDirection === 'Horizontal';
      const H = { Left: 'flex-start', Center: 'center', Right: 'flex-end' }[l.HorizontalAlignment] || 'flex-start';
      const V = { Top: 'flex-start', Center: 'center', Bottom: 'flex-end' }[l.VerticalAlignment] || 'flex-start';
      fl += `flex-direction:${horiz ? 'row' : 'column'};gap:${ud(l.Padding, horiz ? cw : ch)}px;justify-content:${horiz ? H : V};align-items:${horiz ? V : H};`;
    }
    inner = `<div style="${fl}">${sorted.map((k) => render(k, cw, ch, true, cellSize)).join('')}</div>`;
  } else {
    inner = `<div style="position:absolute;left:${pl}px;top:${pt}px;right:${pr}px;bottom:${pb}px;">${kids.map((k) => render(k, cw, ch, false)).join('')}</div>`;
  }

  // Text
  let text = '';
  if (isText) {
    const str = esc(p.Text.replace(//g, 'R$'));
    let fs = p.TextSize || 14;
    if (p.TextScaled) {
      const len = Math.max(1, [...p.Text].length);
      fs = Math.min(h * 0.9, (w / (len * 0.66)) * (p.TextWrapped ? 1.6 : 1));
      if (mods.UITextSizeConstraint && mods.UITextSizeConstraint.MaxTextSize) fs = Math.min(fs, mods.UITextSizeConstraint.MaxTextSize);
    }
    const jx = { Left: 'flex-start', Center: 'center', Right: 'flex-end' }[p.TextXAlignment] || 'center';
    const jy = { Top: 'flex-start', Center: 'center', Bottom: 'flex-end' }[p.TextYAlignment] || 'center';
    const ta = { Left: 'left', Center: 'center', Right: 'right' }[p.TextXAlignment] || 'center';
    const ta2 = 1 - (p.TextTransparency || 0);
    const box = `position:absolute;inset:0;display:flex;justify-content:${jx};align-items:${jy};text-align:${ta};${fontCss(p)}font-size:${fs}px;line-height:1.12;white-space:${p.TextWrapped ? 'normal' : 'nowrap'};padding:${pt}px ${pr}px ${pb}px ${pl}px;box-sizing:border-box;`;
    const span = (css) => `<span style="${css}">${str}</span>`;
    const ts = strokes.find((s) => s.ApplyStrokeMode === 'Contextual');
    if (ts && ts.Thickness > 0) text += `<div style="${box}">${span(`color:${rgb(ts.Color, 1 - ts.Transparency)};-webkit-text-stroke:${ts.Thickness * 2}px ${rgb(ts.Color, 1 - ts.Transparency)};`)}</div>`;
    const fill = mods.UIGradient
      ? `background:${gradientCss(mods.UIGradient, p.TextColor3, ta2)};-webkit-background-clip:text;background-clip:text;color:transparent;`
      : `color:${rgb(p.TextColor3, ta2)};`;
    text += `<div style="${box}">${span(fill)}</div>`;
    if (autoX) text = `<div style="visibility:hidden;${fontCss(p)}font-size:${fs}px;white-space:nowrap;">${str}</div>` + text;
  }
  const axAttr = autoX ? ` data-ax="1" data-minw="${w}"` : "";
  return `<div data-c="${node.class}"${axAttr} style="${st}">${text}${inner}</div>`;
}

function page(tree) {
  const body = tree.children.map((c) => render(c, 900, 420, false)).join('');
  return `<!DOCTYPE html><html><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Bodoni+Moda:wght@700&family=Montserrat:ital,wght@0,500;0,600;0,700;0,900;1,900&display=block" rel="stylesheet">
<style>*{margin:0;padding:0}body{width:900px;height:420px;overflow:hidden;background:#000;position:relative}</style></head>
<body>${body}</body></html>`;
}

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const want = process.argv.slice(2);
  const browser = await chromium.launch();
  const pg = await browser.newPage({ viewport: { width: 900, height: 420 }, deviceScaleFactor: Number(process.env.DSF || 2) });
  for (const [key, tree] of Object.entries(screens)) {
    if (want.length && !want.includes(key)) continue;
    const html = page(tree);
    fs.writeFileSync(path.join(HERE, 'out', key + '.html'), html);
    await pg.setContent(html, { waitUntil: 'networkidle' });
    await pg.evaluate(() => document.fonts.ready);
    // AutomaticSize X: grow each element to fit its descendants, innermost first.
    await pg.evaluate(() => {
      for (const el of [...document.querySelectorAll('[data-ax]')].reverse()) {
        const r = el.getBoundingClientRect();
        let right = r.left + parseFloat(el.dataset.minw);
        for (const d of el.querySelectorAll('*')) {
          const dr = d.getBoundingClientRect();
          if (dr.width > 0 && getComputedStyle(d).visibility !== 'hidden') right = Math.max(right, dr.right);
        }
        el.style.width = Math.ceil(right - r.left) + 'px';
      }
    });
    await pg.screenshot({ path: path.join(OUT, NAMES[key] + '.png') });
    console.log('wrote', NAMES[key]);
  }
  await browser.close();
})();
