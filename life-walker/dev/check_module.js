// dev/check_module.js — 检查某个拆分模块漏掉了哪些来自 Combat.lua 的 local 依赖
// 用法: node dev/check_module.js Room
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
const mod = process.argv[2];
if (!mod) { console.error('usage: node dev/check_module.js <Module>'); process.exit(1); }

const combat = fs.readFileSync(path.join(ROOT, 'scripts/Combat.lua'), 'utf8');
const locals = new Set();
for (const m of combat.matchAll(/^local ([\w, ]+?)\s*=/gm)) m[1].split(',').forEach(s => locals.add(s.trim()));
for (const m of combat.matchAll(/^local function (\w+)/gm)) locals.add(m[1]);

const src = fs.readFileSync(path.join(ROOT, 'scripts/Combat', mod + '.lua'), 'utf8');
const lines = src.split('\n');
const declLine = lines.find(l => /^local [A-Za-z_]/.test(l) && l.includes(','));
const declared = new Set(declLine ? declLine.replace(/^local /, '').split(',').map(s => s.trim()) : []);
const defined = new Set();
for (const m of src.matchAll(/^local ([\w, ]+)$/gm)) m[1].split(',').forEach(s => defined.add(s.trim()));
for (const m of src.matchAll(/^(\w+) = function\s*\(/gm)) defined.add(m[1]);
for (const m of src.matchAll(/^local function (\w+)/gm)) defined.add(m[1]);
for (const m of src.matchAll(/^local (\w+) =/gm)) defined.add(m[1]);

const stripped = src.replace(/--\[\[[\s\S]*?\]\]/g, ' ').replace(/--[^\n]*/g, ' ')
    .replace(/"(?:[^"\\]|\\.)*"/g, '""').replace(/'(?:[^'\\]|\\.)*'/g, "''");
const missing = new Set();
for (const m of stripped.matchAll(/(?<![\w.:])([A-Za-z_]\w*)/g)) {
    const id = m[1];
    if (declared.has(id) || defined.has(id)) continue;
    if (locals.has(id)) missing.add(id);
}
console.log(mod, '缺失依赖:', [...missing].sort().join(', ') || '无');
