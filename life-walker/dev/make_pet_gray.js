// make_pet_gray.js — 生成未解锁宠物的灰度图（assets/art/pets_gray/NN.png）
// 图鉴里未解锁的条目显示灰色图，解锁后换成 assets/art/pets 的彩色图。
// 用法：node dev/make_pet_gray.js
const fs = require("fs");
const path = require("path");
const png = require("./png_min.js");

const SRC = path.join(__dirname, "..", "assets", "art", "pets");
const DST = path.join(__dirname, "..", "assets", "art", "pets_gray");
fs.mkdirSync(DST, { recursive: true });

const files = fs.readdirSync(SRC).filter((f) => /^\d+\.png$/.test(f));
for (const f of files) {
    const img = png.decode(fs.readFileSync(path.join(SRC, f)));
    const out = Buffer.alloc(img.data.length);
    for (let i = 0; i < img.data.length; i += 4) {
        const r = img.data[i], g = img.data[i + 1], b = img.data[i + 2], a = img.data[i + 3];
        const lum = 0.3 * r + 0.59 * g + 0.11 * b;
        const v = Math.max(0, Math.min(220, Math.round(48 + lum * 0.8)));
        out[i] = v; out[i + 1] = v; out[i + 2] = v; out[i + 3] = a;
    }
    fs.writeFileSync(path.join(DST, f), png.encode(img.w, img.h, out));
}
console.log("pets_gray generated:", files.length);
