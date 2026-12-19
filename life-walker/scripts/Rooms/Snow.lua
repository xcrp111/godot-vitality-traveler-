-- Rooms/snow.lua — M02 冰雪雪原房间数据（由 dev/bake_biomes.js 生成，勿手改）
return {
    dir = "image/map/snow",
    props = {
        banner = { w = 72, h = 128, ax = 36, ay = 124, dx = -27, dy = -17, bw = 24, bh = 15 },
        bloom = { w = 72, h = 64, ax = 36, ay = 60, dx = -26, dy = -24, bw = 51, bh = 22 },
        bush_pair = { w = 96, h = 64, ax = 48, ay = 60, dx = -35, dy = -26, bw = 70, bh = 24 },
        crate = { w = 56, h = 56, ax = 28, ay = 52, dx = -19, dy = -24, bw = 37, bh = 22 },
        log = { w = 112, h = 56, ax = 56, ay = 52, dx = -35, dy = -24, bw = 70, bh = 22 },
        log_long = { w = 128, h = 56, ax = 64, ay = 52, dx = -32, dy = -24, bw = 63, bh = 22 },
        moss_l = { w = 112, h = 88, ax = 56, ay = 84, dx = -42, dy = -32, bw = 83, bh = 30 },
        moss_s = { w = 48, h = 48, ax = 24, ay = 44, dx = -16, dy = -13, bw = 32, bh = 11 },
        oak = { w = 128, h = 144, ax = 64, ay = 140, dx = -22, dy = -23, bw = 43, bh = 21 },
        pillar = { w = 64, h = 88, ax = 32, ay = 84, dx = -21, dy = -28, bw = 42, bh = 26 },
        pine_short = { w = 96, h = 128, ax = 48, ay = 124, dx = -16, dy = -18, bw = 32, bh = 16 },
        ridge = { w = 112, h = 64, ax = 56, ay = 60, dx = -42, dy = -20, bw = 83, bh = 18 },
        rock = { w = 80, h = 72, ax = 40, ay = 68, dx = -29, dy = -28, bw = 58, bh = 26 },
        ruin = { w = 112, h = 72, ax = 56, ay = 68, dx = -42, dy = -31, bw = 83, bh = 29 },
        rune = { w = 88, h = 128, ax = 44, ay = 124, dx = -27, dy = -34, bw = 54, bh = 32 },
        sapling = { w = 80, h = 96, ax = 40, ay = 92, dx = -13, dy = -17, bw = 25, bh = 15 },
        split = { w = 72, h = 88, ax = 36, ay = 84, dx = -26, dy = -22, bw = 52, bh = 20 },
        stump = { w = 88, h = 72, ax = 44, ay = 68, dx = -32, dy = -27, bw = 64, bh = 25 },
        wall = { w = 128, h = 64, ax = 64, ay = 60, dx = -45, dy = -28, bw = 90, bh = 26 },
    },
    normal = {
        bg = "image/map/snow/bg_normal.png",
        spawn = { 640, 616 },
        exit = { 640, 32 },
        walls = {
        },
        pool = { "split", "log", "stump", "moss_s", "sapling", "moss_l", "bloom", "log_long" },
        enemies = {
        },
    },
    elite = {
        bg = "image/map/snow/bg_elite.png",
        spawn = { 640, 616 },
        exit = { 640, 32 },
        walls = {
        },
        pool = { "ruin", "rune", "wall", "split" },
        enemies = {
        },
    },
    boss = {
        bg = "image/map/snow/bg_boss.png",
        spawn = { 640, 616 },
        exit = { 640, 32 },
        walls = {
        },
        pool = { "rune", "banner", "ridge" },
        enemies = {
        },
    },
    event = {
        bg = "image/map/snow/bg_event.png",
        spawn = { 640, 616 },
        exit = { 640, 32 },
        walls = {
        },
        pool = { "pillar", "split", "pine_short", "rock" },
        enemies = {
        },
    },
    shop = {
        bg = "image/map/snow/bg_shop.png",
        spawn = { 640, 616 },
        exit = { 640, 32 },
        walls = {
        },
        pool = { "crate", "log", "bush_pair", "oak", "bloom" },
        enemies = {
        },
    },
}
