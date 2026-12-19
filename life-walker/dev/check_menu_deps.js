// dev/check_menu_deps.js — 校验 Menu/*.lua 模块的 Attach 依赖都在 Menu.lua 的 BuildDeps 里
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
const menu = fs.readFileSync(path.join(ROOT, 'scripts/Menu.lua'), 'utf8');
const block = menu.slice(menu.indexOf('-- @deps-begin'), menu.indexOf('-- @deps-end'));
const provided = new Set([...block.matchAll(/(\w+)\s*=/g)].map(m => m[1]));
let bad = 0;
for (const f of fs.readdirSync(path.join(ROOT, 'scripts/Menu'))) {
    if (!f.endsWith('.lua')) continue;
    const src = fs.readFileSync(path.join(ROOT, 'scripts/Menu', f), 'utf8');
    const decl = src.split(/\r?\n/).find(l => l.startsWith('local ') && l.includes(','));
    if (!decl) continue;
    const names = decl.replace(/^local /, '').split(',').map(s => s.trim()).filter(Boolean);
    const missing = names.filter(n => !provided.has(n));
    if (missing.length) { console.log(f, 'deps 缺:', missing.join(', ')); bad++; }
}
console.log(bad ? '有缺失' : 'Menu 模块依赖齐全');
