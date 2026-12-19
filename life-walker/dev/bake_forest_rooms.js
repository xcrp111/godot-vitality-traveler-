#!/usr/bin/env node
/**
 * 把 M01 原始森林素材包烘焙成项目用的房间底图 + 随机障碍池。
 *
 * 用法（项目根目录）：
 *   node dev/bake_forest_rooms.js [素材包 M01_Final 目录]
 *
 * 输入：<包>/Forest/ground/<room>.png          纯地面（草皮 + 沙路 + 小装饰）
 *       <包>/Forest/rooms/<room>.lua           每张房间的物件摆放（含 layer）
 *       <包>/Forest/assets.lua                 物件锚点与碰撞框
 *       <包>/Forest/1x/<id>.png                透明底物件图
 * 输出：assets/image/map/forest/bg_<room>.png 地面 + 边缘树（烘焙成一张，运行时只画这一张）
 *       assets/image/map/forest/props/<id>.png 场内可随机摆放的障碍图
 *       scripts/ForestRooms.lua                房间数据（出生点/边界碰撞/刷怪点/障碍池）
 *
 * 思路：边缘树是固定画面，烘焙进底图；场内障碍交给游戏随机生成，带自己的碰撞盒。
 */
const fs = require("fs");
const path = require("path");
const { decode, encode } = require("./png_min.js");

const ROOT = path.resolve(__dirname, "..");
const SRC = process.argv[2] || path.join(ROOT, ".tmp", "biome", "M01_原始森林", "M01_Final");
const OUT_BG = path.join(ROOT, "assets", "image", "map", "forest");
const OUT_PROPS = path.join(OUT_BG, "props");
const OUT_LUA = path.join(ROOT, "scripts", "ForestRooms.lua");
const ROOMS = ["normal", "elite", "boss", "event", "shop"];

// 这些是功能物件（宝箱/祭坛/火盆/摊位），不能随机撒，排除在随机障碍池外
const NO_RANDOM = new Set(["altar", "chest", "fire", "vendor", "stall", "table"]);

/** 极简 Lua 字面量解析：只支持 return {...} 这种纯数据 */
function parseLua(src, label) {
    let i = 0;
    const n = src.length;
    function ws() {
        for (;;) {
            while (i < n && /\s/.test(src[i])) i++;
            if (src.startsWith("--", i)) { while (i < n && src[i] !== "\n") i++; continue; }
            break;
        }
    }
    function str() {
        const q = src[i++];
        let out = "";
        while (i < n && src[i] !== q) {
            if (src[i] === "\\") { out += src[i + 1]; i += 2; continue; }
            out += src[i++];
        }
        i++;
        return out;
    }
    function value() {
        ws();
        const c = src[i];
        if (c === "{") return table();
        if (c === '"' || c === "'") return str();
        if (src.startsWith("true", i)) { i += 4; return true; }
        if (src.startsWith("false", i)) { i += 5; return false; }
        if (src.startsWith("nil", i)) { i += 3; return null; }
        const m = /^-?\d+(\.\d+)?/.exec(src.slice(i));
        if (m) { i += m[0].length; return Number(m[0]); }
        throw new Error(`[${label}] 无法解析的位置 ${i}: ${JSON.stringify(src.slice(i, i + 30))}`);
    }
    function table() {
        i++;
        const arr = [];
        const map = {};
        for (;;) {
            ws();
            if (src[i] === "}") { i++; break; }
            if (src[i] === ",") { i++; continue; }
            const save = i;
            const key = /^([A-Za-z_]\w*)\s*=/.exec(src.slice(i));
            if (key) { i += key[0].length; map[key[1]] = value(); }
            else { i = save; arr.push(value()); }
        }
        if (arr.length && Object.keys(map).length === 0) return arr;
        if (arr.length) map.__array = arr;
        return map;
    }
    ws();
    if (src.startsWith("return", i)) i += 6;
    return value();
}

const load = (f) => parseLua(fs.readFileSync(f, "utf8"), path.basename(f));

/** 把 src 贴到 dst 的 (dx,dy)，source-over 混合 */
function blit(dst, src, dx, dy) {
    for (let y = 0; y < src.h; y++) {
        const ty = dy + y;
        if (ty < 0 || ty >= dst.h) continue;
        for (let x = 0; x < src.w; x++) {
            const tx = dx + x;
            if (tx < 0 || tx >= dst.w) continue;
            const si = (y * src.w + x) * 4;
            const a = src.data[si + 3];
            if (a === 0) continue;
            const di = (ty * dst.w + tx) * 4;
            if (a === 255) {
                dst.data[di] = src.data[si];
                dst.data[di + 1] = src.data[si + 1];
                dst.data[di + 2] = src.data[si + 2];
                dst.data[di + 3] = 255;
            } else {
                const af = a / 255;
                dst.data[di] = Math.round(src.data[si] * af + dst.data[di] * (1 - af));
                dst.data[di + 1] = Math.round(src.data[si + 1] * af + dst.data[di + 1] * (1 - af));
                dst.data[di + 2] = Math.round(src.data[si + 2] * af + dst.data[di + 2] * (1 - af));
                dst.data[di + 3] = 255;
            }
        }
    }
}

function main() {
    const assets = load(path.join(SRC, "Forest", "assets.lua"));
    fs.mkdirSync(OUT_BG, { recursive: true });
    fs.mkdirSync(OUT_PROPS, { recursive: true });

    const spriteCache = new Map();
    const sprite = (id) => {
        if (!spriteCache.has(id)) {
            const f = path.join(SRC, "Forest", "1x", id + ".png");
            if (!fs.existsSync(f)) { console.warn("缺图：" + id); spriteCache.set(id, null); return null; }
            spriteCache.set(id, decode(fs.readFileSync(f)));
        }
        return spriteCache.get(id);
    };

    const rooms = {};
    for (const key of ROOMS) {
        const roomFile = path.join(SRC, "Forest", "rooms", key + ".lua");
        const groundFile = path.join(SRC, "Forest", "ground", key + ".png");
        if (!fs.existsSync(roomFile) || !fs.existsSync(groundFile)) { console.warn("跳过房间：" + key); continue; }
        const room = load(roomFile);
        const bg = decode(fs.readFileSync(groundFile));

        const items = Array.isArray(room.items) ? room.items : [];
        const playPool = new Set();
        let edgeCount = 0;
        // 按 y 排序后依序叠加，模拟"远到近"的遮挡
        const sorted = items.slice().sort((a, b) => a.y - b.y);
        for (const it of sorted) {
            const a = assets[it.id];
            if (!a) { console.warn(`[${key}] 未定义物件 ${it.id}`); continue; }
            if (it.layer === "edge") {
                const img = sprite(it.id);
                if (!img) continue;
                blit(bg, img, Math.round(it.x - a.ax), Math.round(it.y - a.ay));
                edgeCount++;
            } else if (it.layer === "play") {
                if (!NO_RANDOM.has(it.id)) playPool.add(it.id);
            }
        }

        fs.writeFileSync(path.join(OUT_BG, "bg_" + key + ".png"), encode(bg.w, bg.h, bg.data));
        rooms[key] = {
            ground: room.ground,
            walls: Array.isArray(room.walls) ? room.walls : [],
            spawn: Array.isArray(room.player) ? room.player : [640, 648],
            exit: Array.isArray(room.exit) ? room.exit : null,
            entry: Array.isArray(room.entry) ? room.entry : null,
            enemies: Array.isArray(room.enemies) ? room.enemies : [],
            pool: [...playPool],
        };
        console.log(`[${key}] 边缘物件 ${edgeCount} 个已烘焙；场内障碍池 ${playPool.size} 种：${[...playPool].join(",")}`);
    }

    // 所有用到的场内障碍图拷进项目
    const used = new Set();
    for (const k in rooms) rooms[k].pool.forEach((id) => used.add(id));
    for (const id of used) {
        const f = path.join(SRC, "Forest", "1x", id + ".png");
        if (fs.existsSync(f)) fs.copyFileSync(f, path.join(OUT_PROPS, id + ".png"));
    }
    console.log(`\n已导出 ${used.size} 张场内障碍图 → ${path.relative(ROOT, OUT_PROPS)}`);

    // 生成 Lua 数据
    const fmt = (v) => (typeof v === "number" ? (Number.isInteger(v) ? String(v) : String(+v.toFixed(4))) : JSON.stringify(v));
    const L = [];
    L.push("-- ForestRooms.lua — M01 原始森林房间数据（由 dev/bake_forest_rooms.js 生成，勿手改）");
    L.push("-- bg = 地面 + 边缘树林烘焙图；walls = 外围碰撞；props = 可随机摆放的场内障碍定义。");
    L.push("-- props 定义：w/h 逻辑尺寸，ax/ay 锚点（脚底），dx/dy/bw/bh 碰撞框相对锚点。");
    L.push("return {");
    L.push("    props = {");
    for (const id of [...used].sort()) {
        const a = assets[id];
        L.push(`        ${id} = { w = ${a.w}, h = ${a.h}, ax = ${a.ax}, ay = ${a.ay}, dx = ${a.dx}, dy = ${a.dy}, bw = ${a.bw}, bh = ${a.bh} },`);
    }
    L.push("    },");
    for (const key of ROOMS) {
        const r = rooms[key];
        if (!r) continue;
        L.push(`    ${key} = {`);
        L.push(`        bg = "image/map/forest/bg_${key}.png",`);
        L.push(`        spawn = { ${r.spawn.map(fmt).join(", ")} },`);
        if (r.exit) L.push(`        exit = { ${r.exit.map(fmt).join(", ")} },`);
        if (r.entry) L.push(`        entry = { ${r.entry.map(fmt).join(", ")} },`);
        L.push("        walls = {");
        for (const w of r.walls) L.push(`            { ${w.map(fmt).join(", ")} },`);
        L.push("        },");
        L.push(`        pool = { ${r.pool.map((x) => JSON.stringify(x)).join(", ")} },`);
        L.push("        enemies = {");
        for (const e of r.enemies) L.push(`            { ${e.map(fmt).join(", ")} },`);
        L.push("        },");
        L.push("    },");
    }
    L.push("}");
    fs.writeFileSync(OUT_LUA, L.join("\n") + "\n");
    console.log("已写出 " + path.relative(ROOT, OUT_LUA));
}

main();
