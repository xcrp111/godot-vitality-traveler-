#!/usr/bin/env node
/**
 * 把「枪客素材包（Spear_complete）」的角色动作合成游戏图集。
 *
 * 用法（项目根目录）：
 *   node dev/make_spear_sheets.js [素材包目录]     默认 .tmp/spear_in/Spear
 *
 * 输入：<包>/<动作>/frames/1.png ... （每帧 128×128，脚底锚点 (64,90)，朝右）
 * 输出：assets/image/char/spearman.png
 *       12 行（动作）× 8 列（帧），单元 288×216 —— 比其他职业（160×200）宽，
 *       因为这套素材的长枪会横向伸出很远，160 宽会把枪尖裁掉。
 *       人物站立高度统一到 144px（和另外三个职业同一套尺度），脚底 y=190。
 *
 * 同步要求：改这里的行顺序要同步 CharArt.ROWS.spearman 和 CharArt.CELL_OF.spearman
 */
const fs = require("fs");
const path = require("path");
const { decode, encode, bbox } = require("./png_min.js");

const ROOT = path.resolve(__dirname, "..");
const SRC = process.argv[2] || path.join(ROOT, ".tmp", "spear_in", "Spear");
const OUT = path.join(ROOT, "assets", "image", "char", "spearman.png");

const COLS = 8;
const CELL_W = 320, CELL_H = 224;
const BASE_Y = 190;        // 脚底在单元里的位置
const CHAR_H = 144;        // 目标人物站立高度
const ANCHOR_X = 160;   // 放正中，本体不会偏离脚下位置      // 素材锚点(64)落在单元里的横坐标
const ANCHOR_Y = BASE_Y;   // 素材锚点(90)落在单元里的纵坐标

// 图集行（1 开始）→ 素材包里的动作目录
const ROWS = [
    ["A02", "idle", true],
    ["A03", "walk", true],
    ["A06", "hurt"],
    ["A07", "death"],
    ["S00_3", "attack"],
    ["S01_1", "skill1"],
    ["S02", "skill2"],
    ["S03", "skill3"],
    ["S04", "skill4"],
    ["S05", "skill5"],
    ["S06", "skill6"],
    ["A08", "victory"],   // 暂无胜利动作，先用复活的姿势顶替
];

const SRC_ANCHOR_X = 64, SRC_ANCHOR_Y = 90;

function framesOf(dir) {
    const d = path.join(dir, "frames");
    if (!fs.existsSync(d)) return [];
    return fs.readdirSync(d)
        .filter((f) => f.endsWith(".png"))
        .sort((a, b) => parseInt(a, 10) - parseInt(b, 10))
        .map((f) => path.join(d, f));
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

function mathMax(a, b) { return Math.max(a, b); }

function main() {
    if (!fs.existsSync(SRC)) {
        console.error("找不到素材包目录：" + SRC);
        process.exit(1);
    }

    // 先用全局包围盒算缩放：人物站立高度 -> CHAR_H
    let topMost = 1e9, bottomMost = -1, leftMost = 1e9, rightMost = -1;
    let idleTop = 1e9;
    const cache = new Map();
    for (const [dir] of ROWS) {
        for (const f of framesOf(path.join(SRC, dir))) {
            const img = decode(fs.readFileSync(f));
            cache.set(f, img);
            const bb = bbox(img);
            if (!bb) continue;
            if (dir === "A02") idleTop = Math.min(idleTop, bb.y0);
            // 只统计站立帧的「人物高度」，躺下的帧（y 超过脚底）不算高度
            topMost = Math.min(topMost, bb.y0);
            bottomMost = Math.max(bottomMost, bb.y1);
            leftMost = Math.min(leftMost, bb.x0);
            rightMost = Math.max(rightMost, bb.x1);
        }
    }
    if (rightMost < 0) {
        console.error("素材里没有任何像素内容");
        process.exit(1);
    }

    if (idleTop > 1e8) idleTop = topMost;
    const standH = SRC_ANCHOR_Y - idleTop;               // 站立高度（用待机帧的头顶）
    // 按目标高度算缩放，再用格子四边兜底（长枪上挙/横伸会撑大包围盒）
    const pad = 4;
    let scale = CHAR_H / standH;
    const fit = Math.min(
        (ANCHOR_Y - pad) / mathMax(1, SRC_ANCHOR_Y - topMost),
        (CELL_H - ANCHOR_Y - pad) / mathMax(1, bottomMost - SRC_ANCHOR_Y),
        (ANCHOR_X - pad) / mathMax(1, SRC_ANCHOR_X - leftMost),
        (CELL_W - ANCHOR_X - pad) / mathMax(1, rightMost - SRC_ANCHOR_X)
    );
    if (scale > fit) {
        console.log(`目标缩放 ${scale.toFixed(2)} 超出格子，压到 ${fit.toFixed(2)}`);
        scale = fit;
    }
    const spanTop = Math.round((SRC_ANCHOR_Y - topMost) * scale);
    const spanBottom = Math.round((bottomMost - SRC_ANCHOR_Y) * scale);
    const spanLeft = Math.round((SRC_ANCHOR_X - leftMost) * scale);
    const spanRight = Math.round((rightMost - SRC_ANCHOR_X) * scale);

    console.log(`素材包围盒 x ${leftMost}..${rightMost}  y ${topMost}..${bottomMost}`);
    console.log(`站立高度 ${standH}px → 缩放 ${scale.toFixed(3)} 倍`);
    console.log(`放大后 上${spanTop} 下${spanBottom} 左${spanLeft} 右${spanRight}`);
    if (ANCHOR_X - spanLeft < 0 || ANCHOR_X + spanRight > CELL_W) {
        console.error(`⚠ 横向放不下：需要 ${ANCHOR_X - spanLeft}..${ANCHOR_X + spanRight}，格子只有 0..${CELL_W}`);
    }
    if (ANCHOR_Y - spanTop < 0 || ANCHOR_Y + spanBottom > CELL_H) {
        console.error(`⚠ 纵向放不下：需要 ${ANCHOR_Y - spanTop}..${ANCHOR_Y + spanBottom}，格子只有 0..${CELL_H}`);
    }

    const atlas = Buffer.alloc(CELL_W * COLS * CELL_H * ROWS.length * 4);
    const atlasW = CELL_W * COLS;

    ROWS.forEach(([dir, name, loop], rowIndex) => {
        const files = pickFrames(framesOf(path.join(SRC, dir)), loop);
        if (files.length === 0) {
            console.warn(`跳过 ${dir}（没有帧）`);
            return;
        }
        for (let col = 0; col < COLS; col++) {
            const file = files[Math.min(col, files.length - 1)];
            const img = cache.get(file) || decode(fs.readFileSync(file));
            // 最近邻放大：按源像素块铺开，锚点(64,90)对齐到 (ANCHOR_X, ANCHOR_Y)
            for (let sy = 0; sy < img.h; sy++) {
                const ty0 = ANCHOR_Y + Math.round((sy - SRC_ANCHOR_Y) * scale);
                const ty1 = ANCHOR_Y + Math.round((sy + 1 - SRC_ANCHOR_Y) * scale);
                for (let sx = 0; sx < img.w; sx++) {
                    const si = (sy * img.w + sx) * 4;
                    if (img.data[si + 3] === 0) continue;
                    const tx0 = ANCHOR_X + Math.round((sx - SRC_ANCHOR_X) * scale);
                    const tx1 = ANCHOR_X + Math.round((sx + 1 - SRC_ANCHOR_X) * scale);
                    for (let ty = Math.max(0, ty0); ty < Math.min(CELL_H, ty1); ty++) {
                        const cellY = rowIndex * CELL_H + ty;
                        for (let tx = Math.max(0, tx0); tx < Math.min(CELL_W, tx1); tx++) {
                            const o = (cellY * atlasW + col * CELL_W + tx) * 4;
                            atlas[o] = img.data[si];
                            atlas[o + 1] = img.data[si + 1];
                            atlas[o + 2] = img.data[si + 2];
                            atlas[o + 3] = img.data[si + 3];
                        }
                    }
                }
            }
        }
        console.log(`第 ${rowIndex + 1} 行 ${name.padEnd(8)} ← ${dir}  ${files.length} 帧`);
    });

    fs.mkdirSync(path.dirname(OUT), { recursive: true });
    fs.writeFileSync(OUT, encode(atlasW, CELL_H * ROWS.length, atlas));
    console.log(`\n已写出 ${path.relative(ROOT, OUT)}  ${atlasW}×${CELL_H * ROWS.length}  单元 ${CELL_W}×${CELL_H}`);
}

main();
