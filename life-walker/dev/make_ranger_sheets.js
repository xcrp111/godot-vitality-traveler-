#!/usr/bin/env node
/**
 * 把「游侠素材包（Ranger）」合成游戏图集。
 *
 * 用法（项目根目录）：
 *   node dev/make_ranger_sheets.js [素材包目录]   默认 .tmp/ranger_in/Ranger
 *
 * 输入：<包>/assets/<组>/<组>.png （128×128 一格，脚点 (64,90)，朝右）
 * 输出：assets/image/char/ranger.png —— 12 行 × 8 列，单元 160×200（和剑客/法师同一规格）
 *       游侠动作比较紧凑（最宽 53px），放大到人物高 144 也只要 160 宽，不用像枪客那样加宽格子。
 *
 * 同步要求：改行顺序要同步 CharArt.ROWS.ranger
 */
const fs = require("fs");
const path = require("path");
const { decode, encode } = require("./png_min.js");

const ROOT = path.resolve(__dirname, "..");
const SRC = process.argv[2] || path.join(ROOT, ".tmp", "ranger_in", "Ranger");
const OUT = path.join(ROOT, "assets", "image", "char", "ranger.png");

const COLS = 8;
const CELL_W = 160, CELL_H = 200;
const BASE_Y = 190;
const CHAR_H = 144;
const ANCHOR_X = 80;      // 160 宽格子的正中
const SRC_AX = 64, SRC_AY = 90;

// 图集行（1 开始）→ 素材包里的编号
const ROWS = [
    ["A03", "idle", true],      // 战斗待机
    ["A04", "walk", true],
    ["A09", "hurt"],      // 重受击
    ["A13", "death"],
    ["S00", "attack"],
    ["S01", "skill1"],    // 精准速射
    ["S02", "skill2"],    // 疾退腾挪
    ["S03", "skill3"],    // 穿魂狙击
    ["S04", "skill4"],    // 猎影诱捕
    ["S05", "skill5"],    // 箭影连射
    ["S06", "skill6"],    // 掠袭换位
    ["A14", "victory"],   // 暂无胜利动作，先用复活顶替
];

/** 找一组的单帧：优先 frames/ 子目录，其次组目录里的 f0..fN */
function framesOf(groupDir) {
    const sub = path.join(groupDir, "frames");
    if (fs.existsSync(sub)) {
        const all = fs.readdirSync(sub).filter((f) => f.endsWith(".png"));
        // frames/ 里混了 body / flight / hit / light 等多层，只取 body 层，
        // 否则会把特效层的帧当人物帧拼进去（人物会凭空飘起来）
        const body = all.filter((f) => /^body\d+\.png$/.test(f));
        const use = body.length > 0 ? body : all;
        return use
            .sort((a, b) => parseInt(a.replace(/\D/g, ""), 10) - parseInt(b.replace(/\D/g, ""), 10))
            .map((f) => path.join(sub, f));
    }
    return fs.readdirSync(groupDir)
        .filter((f) => /^f\d+\.png$/.test(f))
        .sort((a, b) => parseInt(a.slice(1), 10) - parseInt(b.slice(1), 10))
        .map((f) => path.join(groupDir, f));
}

function pickFrames(files, loop) {
    const n = files.length;
    if (n === 0) return [];
    if (n === COLS && !loop) return files;
    const out = [];
    for (let i = 0; i < COLS; i++) {
        let src;
        if (loop) src = Math.round((i * n) / COLS) % n;              // 均匀铺满并首尾相接
        else if (n >= COLS) src = Math.round((i * (n - 1)) / (COLS - 1));
        else src = Math.min(n - 1, i);
        out.push(files[src]);
    }
    return out;
}

/** 主图路径：<组>/<组>.png */
function atlasOf(group) {
    return path.join(SRC, "assets", group, group + ".png");
}

function main() {
    if (!fs.existsSync(SRC)) {
        console.error("找不到素材包目录：" + SRC);
        process.exit(1);
    }

    let topMost = 1e9, bottomMost = -1, leftMost = 1e9, rightMost = -1;
    let idleTop = 1e9;
    const cache = new Map();
    for (const [group] of ROWS) {
        const f = atlasOf(group);
        if (!fs.existsSync(f)) { console.warn("缺主图：" + group); continue; }
        const img = decode(fs.readFileSync(f));
        cache.set(group, img);
        const cells = Math.floor(img.w / 128);
        for (let c = 0; c < cells; c++) {
            // 逐格统计包围盒（图集是横条，行跨距是整图宽度）
            let x0 = 1e9, y0 = 1e9, x1 = -1, y1 = -1;
            for (let y = 0; y < 128; y++) {
                for (let x = 0; x < 128; x++) {
                    const px = c * 128 + x;
                    if (img.data[(y * img.w + px) * 4 + 3] > 8) {
                        if (x < x0) x0 = x;
                        if (x > x1) x1 = x;
                        if (y < y0) y0 = y;
                        if (y > y1) y1 = y;
                    }
                }
            }
            const bb = x1 < 0 ? null : { x0, y0, x1, y1 };
            if (!bb) continue;
            topMost = Math.min(topMost, bb.y0);
            bottomMost = Math.max(bottomMost, bb.y1);
            leftMost = Math.min(leftMost, bb.x0);
            rightMost = Math.max(rightMost, bb.x1);
            if (group === "A03") idleTop = Math.min(idleTop, bb.y0);
        }
    }
    if (rightMost < 0) { console.error("素材里没有像素内容"); process.exit(1); }
    if (idleTop > 1e8) idleTop = topMost;

    const standH = SRC_AY - idleTop;
    const pad = 4;
    let scale = CHAR_H / standH;
    const fit = Math.min(
        (BASE_Y - pad) / Math.max(1, SRC_AY - topMost),
        (CELL_H - BASE_Y - pad) / Math.max(1, bottomMost - SRC_AY),
        (ANCHOR_X - pad) / Math.max(1, SRC_AX - leftMost),
        (CELL_W - ANCHOR_X - pad) / Math.max(1, rightMost - SRC_AX)
    );
    if (scale > fit) {
        console.log(`目标缩放 ${scale.toFixed(2)} 超出格子，压到 ${fit.toFixed(2)}`);
        scale = fit;
    }
    console.log(`包围盒 x ${leftMost}..${rightMost} y ${topMost}..${bottomMost}`);
    console.log(`站立高度 ${standH}px → 缩放 ${scale.toFixed(3)}，人物约 ${Math.round(standH * scale)}px`);

    const atlasW = CELL_W * COLS;
    const atlas = Buffer.alloc(atlasW * CELL_H * ROWS.length * 4);

    ROWS.forEach(([group, name, loop], rowIndex) => {
        const files = pickFrames(framesOf(path.join(SRC, "assets", group)), loop);
        if (files.length === 0) { console.warn(`跳过 ${group}（没有单帧）`); return; }
        for (let col = 0; col < COLS; col++) {
            const img = decode(fs.readFileSync(files[Math.min(col, files.length - 1)]));
            for (let sy = 0; sy < img.h; sy++) {
                const ty0 = BASE_Y + Math.round((sy - SRC_AY) * scale);
                const ty1 = BASE_Y + Math.round((sy + 1 - SRC_AY) * scale);
                for (let sx = 0; sx < img.w; sx++) {
                    const si = (sy * img.w + sx) * 4;
                    if (img.data[si + 3] === 0) continue;
                    const tx0 = ANCHOR_X + Math.round((sx - SRC_AX) * scale);
                    const tx1 = ANCHOR_X + Math.round((sx + 1 - SRC_AX) * scale);
                    for (let ty = Math.max(0, ty0); ty < Math.min(CELL_H, ty1); ty++) {
                        const row = rowIndex * CELL_H + ty;
                        for (let tx = Math.max(0, tx0); tx < Math.min(CELL_W, tx1); tx++) {
                            const o = (row * atlasW + col * CELL_W + tx) * 4;
                            atlas[o] = img.data[si];
                            atlas[o + 1] = img.data[si + 1];
                            atlas[o + 2] = img.data[si + 2];
                            atlas[o + 3] = img.data[si + 3];
                        }
                    }
                }
            }
        }
        console.log(`第 ${rowIndex + 1} 行 ${name.padEnd(8)} ← ${group}  ${files.length} 帧`);
    });

    fs.mkdirSync(path.dirname(OUT), { recursive: true });
    fs.writeFileSync(OUT, encode(atlasW, CELL_H * ROWS.length, atlas));
    console.log(`\n已写出 ${path.relative(ROOT, OUT)}  ${atlasW}×${CELL_H * ROWS.length}`);
}

main();
