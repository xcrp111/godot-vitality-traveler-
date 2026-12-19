#!/usr/bin/env node
/**
 * dev/bake_biomes.js — 把 M02~M06 素材包烘焙成项目里的「环境章节」
 *
 * 用法：node dev/bake_biomes.js [key]
 *   key 省略 = 全部；可选 snow / ash / desert / swamp / coast
 *
 * 输出：
 *   assets/image/map/<key>/bg_<room>.png      地面 + 边界（烘焙成一张）
 *   assets/image/map/<key>/props/<id>.png     场内随机障碍
 *   scripts/Rooms/<Key>.lua                   房间数据（props 定义 + 各房间碰撞/出生/刷怪/障碍池）
 *
 * 各包结构不同，这里按包分别适配；只做离线烘焙，不改游戏代码。
 */
const fs = require("fs");
const path = require("path");
const { decode, encode } = require("./png_min.js");

const ROOT = path.resolve(__dirname, "..");
const BIOME_DIR = path.join(ROOT, ".tmp", "biome");
const MAP_ROOT = path.join(ROOT, "assets", "image", "map");
const LUA_ROOT = path.join(ROOT, "scripts", "Rooms");
const ROOMS = ["normal", "elite", "boss", "event", "shop"];
// 功能物件（宝箱/祭坛/火盆/摊位/桌子）不能随机撒
const NO_RANDOM = new Set(["altar", "chest", "fire", "vendor", "stall", "table"]);

/** 极简 Lua 字面量解析（只支持 return {...} 纯数据） */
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
const loadLua = (f) => parseLua(fs.readFileSync(f, "utf8"), path.basename(f));
const loadJson = (f) => JSON.parse(fs.readFileSync(f, "utf8"));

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

const cache = new Map();
function img(file) {
    if (!cache.has(file)) {
        if (!fs.existsSync(file)) { cache.set(file, null); return null; }
        cache.set(file, decode(fs.readFileSync(file)));
    }
    return cache.get(file);
}
function blank(w, h, r = 0, g = 0, b = 0) {
    const data = Buffer.alloc(w * h * 4);
    for (let i = 0; i < w * h; i++) { data[i * 4] = r; data[i * 4 + 1] = g; data[i * 4 + 2] = b; data[i * 4 + 3] = 255; }
    return { w, h, data };
}

const out = {}; // key -> {dir, props, rooms}

function emit() {
    const fmt = (v) => (typeof v === "number" ? (Number.isInteger(v) ? String(v) : String(+v.toFixed(4))) : JSON.stringify(v));
    fs.mkdirSync(LUA_ROOT, { recursive: true });
    for (const [key, b] of Object.entries(out)) {
        const title = { snow: "M02 冰雪雪原", ash: "M03 岩浆火山", desert: "M04 荒芜沙漠", swamp: "M05 剧毒沼泽", coast: "M06 海岸浅滩" }[key] || key;
        const L = [];
        L.push(`-- Rooms/${key}.lua — ${title}房间数据（由 dev/bake_biomes.js 生成，勿手改）`);
        L.push(`return {`);
        L.push(`    dir = "image/map/${key}",`);
        L.push(`    props = {`);
        for (const id of Object.keys(b.props).sort()) {
            const a = b.props[id];
            L.push(`        ${id} = { w = ${a.w}, h = ${a.h}, ax = ${a.ax}, ay = ${a.ay}, dx = ${a.dx}, dy = ${a.dy}, bw = ${a.bw}, bh = ${a.bh} },`);
        }
        L.push(`    },`);
        for (const roomKey of ROOMS) {
            const r = b.rooms[roomKey];
            if (!r) continue;
            L.push(`    ${roomKey} = {`);
            L.push(`        bg = "image/map/${key}/bg_${roomKey}.png",`);
            if (r.spawn) L.push(`        spawn = { ${r.spawn.map(fmt).join(", ")} },`);
            if (r.exit) L.push(`        exit = { ${r.exit.map(fmt).join(", ")} },`);
            if (r.entry) L.push(`        entry = { ${r.entry.map(fmt).join(", ")} },`);
            L.push(`        walls = {`);
            for (const w of r.walls || []) L.push(`            { ${w.map(fmt).join(", ")} },`);
            L.push(`        },`);
            L.push(`        pool = { ${(r.pool || []).map((x) => JSON.stringify(x)).join(", ")} },`);
            L.push(`        enemies = {`);
            for (const e of r.enemies || []) L.push(`            { ${e.map(fmt).join(", ")} },`);
            L.push(`        },`);
            L.push(`    },`);
        }
        L.push(`}`);
        fs.writeFileSync(path.join(LUA_ROOT, key.charAt(0).toUpperCase() + key.slice(1) + ".lua"), L.join("\n") + "\n");
        console.log(`写出 scripts/Rooms/${key}.lua`);
    }
}

function outDirs(key) {
    const bg = path.join(MAP_ROOT, key);
    const props = path.join(bg, "props");
    fs.mkdirSync(props, { recursive: true });
    return { bg, props };
}

function saveBg(key, roomKey, im) {
    const { bg } = outDirs(key);
    fs.writeFileSync(path.join(bg, `bg_${roomKey}.png`), encode(im.w, im.h, im.data));
}

// ---------------- M02 冰雪雪原：和 M01 一样的边缘物件烘焙 ----------------
function bakeSnow() {
    const BASE = path.join(BIOME_DIR, "M02_冰雪雪原", "M02");
    const assets = loadLua(path.join(BASE, "Snow", "assets.lua"));
    out.snow = { dir: "image/map/snow", props: {}, rooms: {} };
    const used = new Set();

    for (const roomKey of ROOMS) {
        const roomFile = path.join(BASE, "Snow", "rooms", roomKey + ".lua");
        const groundFile = path.join(BASE, "ground", roomKey + ".png");
        if (!fs.existsSync(roomFile) || !fs.existsSync(groundFile)) { console.warn("snow 跳过", roomKey); continue; }
        const room = loadLua(roomFile);
        const bg = decode(fs.readFileSync(groundFile));
        const pool = new Set();

        const items = (room.items && room.items.__array) || room.items || [];
        const sorted = items.slice().sort((a, b) => (a.y || 0) - (b.y || 0));
        for (const it of sorted) {
            const a = assets[it.id];
            if (!a) { console.warn(`[snow/${roomKey}] 未定义物件 ${it.id}`); continue; }
            if (it.layer === "rim" || it.layer === "edge") {
                const im = img(path.join(BASE, "Snow", "1x", it.id + ".png"));
                if (im) blit(bg, im, Math.round(it.x - a.ax), Math.round(it.y - a.ay));
            } else if (it.layer === "play" && !NO_RANDOM.has(it.id)) {
                pool.add(it.id);
            }
        }

        for (const id of pool) {
            used.add(id);
            if (!out.snow.props[id]) {
                const a = assets[id];
                if (a) out.snow.props[id] = { w: a.w, h: a.h, ax: a.ax, ay: a.ay, dx: a.dx, dy: a.dy, bw: a.bw, bh: a.bh };
            }
        }

        saveBg("snow", roomKey, bg);
        const walls = (room.walls && room.walls.__array) || [];
        out.snow.rooms[roomKey] = {
            spawn: room.spawn ? [room.spawn.x ?? room.spawn[1], room.spawn.y ?? room.spawn[2]] : null,
            exit: room.exit ? [room.exit.x ?? room.exit[1], room.exit.y ?? room.exit[2]] : null,
            walls: walls.map((w) => (w.__array ? w.__array : [w.x, w.y, w.w, w.h])),
            pool: [...pool],
            enemies: ((room.enemies && room.enemies.__array) || []).map((e) => (Array.isArray(e) ? e : [e.x, e.y])),
        };
    }
    const { props } = outDirs("snow");
    for (const id of used) {
        const f = path.join(BASE, "Snow", "1x", id + ".png");
        if (fs.existsSync(f)) fs.copyFileSync(f, path.join(props, id + ".png"));
    }
    console.log(`snow: ${Object.keys(out.snow.rooms).length} 个房间，${used.size} 种障碍`);
}

// ---------------- M03 岩浆火山：地形瓦片 + 边界整图 ----------------
function bakeAsh() {
    const BASE = path.join(BIOME_DIR, "M03_岩浆火山", "M03");
    const bsrc = fs.readFileSync(path.join(BASE, "Boundary", "boundary.lua"), "utf8");
    const boundary = {
        spawn: (m => m ? { x: +m[1], y: +m[2] } : { x: 640, y: 616 })(/spawn=\{x=(-?\d+),y=(-?\d+)\}/.exec(bsrc)),
        exit: (m => m ? { x: +m[1], y: +m[2] } : { x: 640, y: 32 })(/exit=\{x=(-?\d+),y=(-?\d+)\}/.exec(bsrc)),
        walls: (() => {
            // 只取 walls 段（gates 是出口/入口，不能当墙）
            const head = bsrc.split("gates=")[0];
            const seg = head.slice(head.indexOf("walls="));
            return [...seg.matchAll(/\{(-?\d+),(-?\d+),(\d+),(\d+)\}/g)].map(x => [+x[1], +x[2], +x[3], +x[4]]);
        })(),
    };
    const objects = (() => {
        const src = fs.readFileSync(path.join(BASE, "Obstacles", "objects.lua"), "utf8");
        const rows = [];
        for (const m of src.matchAll(/\{"([a-z_]+)","[^"]*",(\d+),(\d+),(\d+),(\d+)/g)) {
            rows.push({ id: m[1], w: +m[2], h: +m[3], fw: +m[4], depth: +m[5] });
        }
        return rows;
    })();
    const objDefs = {};
    for (const o of objects) {
        objDefs[o.id] = { w: o.w, h: o.h, ax: Math.round(o.w / 2), ay: o.h, dx: -Math.round(o.fw / 2), dy: -o.depth, bw: o.fw, bh: o.depth };
    }
    // 地形：所有房间共用 example.lua 的 corners
    const ex = loadLua(path.join(BASE, "Terrain", "example.lua"));
    const corners = (ex.corners && ex.corners.__array) || [];
    const tilePath = (tl, tr, br, bl, variant) => {
        const mask = tl + 2 * tr + 4 * br + 8 * bl;
        if (mask === 0 || mask === 15) {
            return path.join(BASE, "Terrain", "1x", "base", `${mask === 0 ? "ash" : "path"}_${variant % 4}.png`);
        }
        return path.join(BASE, "Terrain", "1x", "wang", String(mask).padStart(2, "0") + ".png");
    };
    const border = img(path.join(BASE, "Boundary", "1x", "border.png"));

    out.ash = { dir: "image/map/ash", props: {}, rooms: {} };
    const used = new Set();

    for (const roomKey of ROOMS) {
        const f = path.join(BASE, "rooms", roomKey + ".lua");
        if (!fs.existsSync(f)) { console.warn("ash 跳过", roomKey); continue; }
        const rsrc = fs.readFileSync(f, "utf8");
        const pm = /props=\{([\s\S]*?)\}\s*,\s*enemies=/.exec(rsrc);
        const em = /enemies=\{([\s\S]*?)\}\s*\}\s*$/.exec(rsrc);
        const room = {
            seed: (m => m ? +m[1] : 51)(/seed=(\d+)/.exec(rsrc)),
            props: { __array: pm ? [...pm[1].matchAll(/\{"([a-z_]+)",(\d+),(\d+)\}/g)].map(x => [x[1], +x[2], +x[3]]) : [] },
            enemies: { __array: em ? [...em[1].matchAll(/\{(\d+),(\d+)\}/g)].map(x => [+x[1], +x[2]]) : [] },
        };
        const bg = blank(1280, 720, 40, 30, 32);
        for (let y = 1; y < corners.length; y++) {
            const a = corners[y - 1], b = corners[y];
            const row = a.__array || a;
            const row2 = b.__array || b;
            for (let x = 1; x < row.length; x++) {
                const v = ((y * 31 + x * 17 + (room.seed || 51)) % 4 + 4) % 4;
                const t = img(tilePath(row[x - 1], row[x], row2[x], row2[x - 1], v));
                if (t) blit(bg, t, (x - 1) * 32, (y - 1) * 32);
            }
        }
        if (border) blit(bg, border, 0, 0);
        saveBg("ash", roomKey, bg);

        const pool = new Set();
        for (const p of (room.props && room.props.__array) || []) {
            const id = p[0];
            if (objDefs[id]) pool.add(id);
        }
        for (const id of pool) {
            used.add(id);
            out.ash.props[id] = objDefs[id];
        }
        out.ash.rooms[roomKey] = {
            spawn: boundary.spawn ? [boundary.spawn.x, boundary.spawn.y] : [640, 616],
            exit: boundary.exit ? [boundary.exit.x, boundary.exit.y] : [640, 32],
            walls: (boundary.walls || []).map((w) => (Array.isArray(w) ? w : (w.__array || [w.x, w.y, w.w, w.h]))),
            pool: [...pool],
            enemies: ((room.enemies && room.enemies.__array) || []).map((e) => (Array.isArray(e) ? e : [e.x, e.y])),
        };
    }
    const { props } = outDirs("ash");
    for (const id of used) {
        const f = path.join(BASE, "Obstacles", "1x", id + ".png");
        if (fs.existsSync(f)) fs.copyFileSync(f, path.join(props, id + ".png"));
    }
    console.log(`ash: ${Object.keys(out.ash.rooms).length} 个房间，${used.size} 种障碍`);
}

// ---------------- M04/M05/M06：ground.png + border.png + rooms 对象表 ----------------
function bakeGeneric(key, base, opts) {
    const boundaryFile = opts.boundaryJson ? path.join(base, "Boundary", "boundary.json") : path.join(base, "Boundary", "boundary.lua");
    const boundary = opts.boundaryJson ? loadJson(boundaryFile) : loadLua(boundaryFile);
    const obstacleFile = opts.obstaclesJson ? path.join(base, "Obstacles", "obstacles.json") : path.join(base, "Obstacles", "obstacles.lua");
    const defs = opts.obstaclesJson ? loadJson(obstacleFile) : loadLua(obstacleFile);
    const ground = decode(fs.readFileSync(path.join(base, "Rooms", "ground.png")));
    const border = img(path.join(base, "Boundary", "1x", "border.png"));

    out[key] = { dir: "image/map/" + key, props: {}, rooms: {} };
    const used = new Set();

    const rooms = opts.roomsJson
        ? loadJson(path.join(base, "Rooms", "rooms.json"))
        : parseRoomsLua(path.join(base, "Rooms", "rooms.lua"));

    const walls = ((boundary.walls && boundary.walls.__array) || boundary.walls || []).map((w) => (w.__array ? w.__array : [w.x, w.y, w.w, w.h]));
    const spawn = boundary.spawn ? [boundary.spawn.x, boundary.spawn.y] : [640, 648];
    const north = boundary.north, south = boundary.south;
    const exit = north ? [north.x + north.w / 2, north.y + 8] : [640, 32];
    const entry = south ? [south.x + south.w / 2, south.y + 8] : [640, 688];

    for (const mapKey of Object.keys(rooms)) {
        const roomKey = mapKey === "chance" ? "event" : mapKey;
        if (!ROOMS.includes(roomKey)) continue;
        if (out[key].rooms[roomKey]) continue;
        const room = rooms[mapKey];
        const bg = { w: ground.w, h: ground.h, data: Buffer.from(ground.data) };
        if (border) blit(bg, border, 0, 0);
        saveBg(key, roomKey, bg);

        const pool = new Set();
        for (const o of room.objects || []) {
            if (o.kind === "interact") continue;
            const d = defs[o.id];
            if (!d) continue;
            pool.add(o.id);
            if (!out[key].props[o.id]) {
                const box = d.box || { x: -10, y: -20, w: 20, h: 20 };
                out[key].props[o.id] = { w: d.w, h: d.h, ax: d.ax, ay: d.ay, dx: box.x, dy: box.y, bw: box.w, bh: box.h };
            }
        }
        for (const id of pool) used.add(id);
        out[key].rooms[roomKey] = {
            spawn, exit, entry, walls,
            pool: [...pool],
            enemies: (room.enemies || []).map((e) => [e.x, e.y]),
        };
    }
    const { props } = outDirs(key);
    for (const id of used) {
        const f = path.join(base, "Obstacles", "1x", id + ".png");
        if (fs.existsSync(f)) fs.copyFileSync(f, path.join(props, id + ".png"));
        else console.warn(`${key} 缺障碍图 ${id}`);
    }
    console.log(`${key}: ${Object.keys(out[key].rooms).length} 个房间，${used.size} 种障碍`);
}

/** 解析 M04/M05 的 rooms.lua：room('key','标题',[[ id x y ... ]],'x y r ...') */
function parseRoomsLua(file) {
    const src = fs.readFileSync(file, "utf8");
    const rooms = {};
    const re = /room\(\s*'([a-z]+)'\s*,\s*'[^']*'\s*,\s*\[\[([\s\S]*?)\]\]\s*,\s*'([^']*)'\s*\)/g;
    let m;
    while ((m = re.exec(src))) {
        const key = m[1];
        const objects = [];
        for (const line of m[2].split("\n")) {
            const toks = line.trim().split(/\s+/).filter(Boolean);
            for (let i = 0; i + 2 < toks.length; i += 3) {
                const rawId = toks[i];
                const x = Number(toks[i + 1]), y = Number(toks[i + 2]);
                if (!rawId || Number.isNaN(x) || Number.isNaN(y)) continue;
                const isInteract = rawId[0] === "I";
                objects.push({ id: isInteract ? rawId.slice(1) : rawId, kind: isInteract ? "interact" : "obstacle", x, y });
            }
        }
        const enemies = [];
        const etoks = (m[3] || "").trim().split(/\s+/).filter(Boolean);
        for (let i = 0; i + 2 < etoks.length; i += 3) {
            const x = Number(etoks[i]), y = Number(etoks[i + 1]);
            if (!Number.isNaN(x) && !Number.isNaN(y)) enemies.push({ x, y });
        }
        rooms[key] = { objects, enemies };
    }
    return rooms;
}

// ---------------- 入口 ----------------
const only = process.argv[2];
const jobs = {
    snow: bakeSnow,
    ash: bakeAsh,
    desert: () => bakeGeneric("desert", path.join(BIOME_DIR, "M04_荒芜沙漠"), {}),
    swamp: () => bakeGeneric("swamp", path.join(BIOME_DIR, "M05_剧毒沼泽"), {}),
    coast: () => bakeGeneric("coast", path.join(BIOME_DIR, "M06_海岸浅滩"), { boundaryJson: true, obstaclesJson: true, roomsJson: true }),
};
for (const [k, fn] of Object.entries(jobs)) {
    if (only && only !== k) continue;
    try { fn(); } catch (e) { console.error(`[${k}] 失败:`, e.stack || e.message); process.exitCode = 1; }
}
emit();
