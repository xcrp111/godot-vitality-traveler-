// dev/check_deps.js — 校验每个拆分模块的 Attach 依赖都在 Combat.lua 的 BuildDeps 里提供了
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
const combat = fs.readFileSync(path.join(ROOT, 'scripts/Combat.lua'), 'utf8');
const block = combat.slice(combat.indexOf('-- @deps-begin'), combat.indexOf('-- @deps-end'));
const provided = new Set([...block.matchAll(/(\w+)\s*=/g)].map(m => m[1]));

let bad = 0;
for (const f of fs.readdirSync(path.join(ROOT, 'scripts/Combat'))) {
    if (!f.endsWith('.lua')) continue;
    const src = fs.readFileSync(path.join(ROOT, 'scripts/Combat', f), 'utf8');
    const decl = src.split('\n').find(l => l.startsWith('local ') && l.includes(','));
    if (!decl) continue;
    const names = decl.replace(/^local /, '').split(',').map(s => s.trim()).filter(Boolean);
    const missing = names.filter(n => !provided.has(n));
    if (missing.length) { console.log(f, 'deps 表缺少:', missing.join(', ')); bad++; }
}
console.log(bad ? '有缺失' : '全部依赖已提供');
