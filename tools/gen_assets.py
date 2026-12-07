# -*- coding: utf-8 -*-
"""
deviltower 素材生成器（可重复运行）

生成内容：
  sprites/  单帧（兼容旧场景）：knight.png dragon.png slime.png
            fireball.png princess.png heart.png slash.png tower_bg.png
            多帧 sprite sheet（Godot 用 region_rect 切帧）：
              knight_sheet.png    6 帧 16x24  idle/idle2/run1/run2/jump/attack
              dragon_sheet.png    4 帧 64x40  扇翼 + 嘴内火光 + 摆尾
              slime_sheet.png     4 帧 12x10  正常/压扁/拉长/眨眼
              fireball_sheet.png  4 帧 10x10  火焰闪烁
  audio/    两段循环 BGM + 13 个交互音效（全部 22050Hz / 16bit / 单声道 WAV）

所有图形为纯代码绘制的低分辨率像素图，所有声音为方波/三角波/噪声实时合成，
不含任何外部素材。运行： python tools/gen_assets.py
"""
import math
import os
import random
import struct
import wave

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPR = os.path.join(ROOT, "sprites")
AUD = os.path.join(ROOT, "audio")
os.makedirs(SPR, exist_ok=True)
os.makedirs(AUD, exist_ok=True)

INK = (18, 12, 28, 255)
T = (0, 0, 0, 0)


def rows_img(rows, palette):
    w = len(rows[0])
    im = Image.new("RGBA", (w, len(rows)), T)
    px = im.load()
    for y, r in enumerate(rows):
        assert len(r) == w, "row %d width %d != %d" % (y, len(r), w)
        for x, ch in enumerate(r):
            px[x, y] = palette[ch]
    return im


def save(im, name):
    im.save(os.path.join(SPR, name))
    print("  sprite", name, im.size)


# ---------------------------------------------------------------
# 1) 骑士 16x24 —— 替换主角贴图
# ---------------------------------------------------------------
KNIGHT_P = {
    ".": T,
    "K": INK,
    "S": (223, 230, 242, 255),      # 亮钢
    "s": (139, 150, 180, 255),      # 暗钢
    "G": (240, 180, 41, 255),       # 金
    "R": (176, 58, 78, 255),        # 红披风
    "r": (112, 34, 56, 255),
    "E": (58, 48, 84, 255),         # 面甲缝
    "W": (246, 240, 226, 255),      # 羽饰
}

KNIGHT_BASE = [
    "................",
    ".......WW.......",
    "......WRRW......",
    ".....KKGGKK.....",
    "....KSSSSSSK....",
    "....KSSSSSSK....",
    "....KSEKKESK....",
    "....KSSSSSSK....",
    ".....KSSSSK.....",
    "...RRKGGGGKRR...",
    "..RRRSGGGGSRRR..",
    "..RRRSSGGSSRRR..",
    "..RRrSSSSSSrRR..",
    "...r.KSSSSK.r...",
    ".....KSSSSK.....",
    ".....KSSSSK.....",
    "....KGGSSGGK....",
    "....KSSSSSSK....",
    ".....KSssSK.....",
    ".....KS..SK.....",
    ".....KS..SK.....",
    "....KKK..KKK....",
    "....KKK..KKK....",
    "................",
]


def _knight_frame(pose):
    g = [list(r) for r in KNIGHT_BASE]

    def put(x, y, ch):
        if 0 <= x < 16 and 0 <= y < 24:
            g[y][x] = ch

    if pose == "idle2":
        # 待机呼吸：头部整体下沉 1px
        for y in range(8, 0, -1):
            g[y] = list(g[y - 1])
        g[0] = list("................")
    elif pose in ("run1", "run2", "jump"):
        legs = {
            "run1": [".....KSssSK.....", "....KS....SK....",
                     "...KS......KK...", "..KKK.....KKK...", "................"],
            "run2": [".....KSssSK.....", "....KS....SK....",
                     "...KK......SK...", "...KKK....KKK...", "................"],
            "jump": [".....KSssSK.....", ".....KS..SK.....",
                     ".....KK..KK.....", "....KKK.KKK.....", "................"],
        }[pose]
        for i, r in enumerate(legs):
            g[18 + i] = list(r)
    elif pose == "attack":
        # 举剑：剑身亮钢、剑尖白、护手金
        for y in range(4, 15):
            put(14, y, "S")
        put(14, 3, "W")
        for x in (12, 13, 14, 15):
            put(x, 15, "G")
        put(14, 16, "r")
        put(14, 17, "r")
    return rows_img(["".join(r) for r in g], KNIGHT_P)


def make_knight():
    # 6 帧：待机×2 / 跑×2 / 跳 / 挥剑 → knight_sheet.png (96x24)
    poses = ["idle", "idle2", "run1", "run2", "jump", "attack"]
    frames = [_knight_frame(p) for p in poses]
    sheet = Image.new("RGBA", (16 * len(frames), 24), T)
    for i, f in enumerate(frames):
        sheet.paste(f, (i * 16, 0))
    save(sheet, "knight_sheet.png")
    save(frames[0], "knight.png")


# ---------------------------------------------------------------
# 2) 恶龙 64x40 —— 侧面飞行姿态（头朝左）
#    重画：长吻张颚 + 獠牙 + 后弯双角 + 蝠翼骨线 + 背棘
#          + 腹甲横纹 + 分节上翘长尾 + 金色利爪
#    4 帧扇翼：翼上扬 / 平 / 下压 / 平（配合嘴内火光闪烁、尾巴摆动）
# ---------------------------------------------------------------
DRAGON_W, DRAGON_H = 64, 40


def _dragon_frame(pose: int) -> Image.Image:
    im = Image.new("RGBA", (DRAGON_W, DRAGON_H), T)
    d = ImageDraw.Draw(im)

    D = (56, 26, 60, 255)       # 暗身 / 翼阴影
    B = (128, 56, 96, 255)      # 主身（提亮的酒红紫）
    b = (178, 88, 130, 255)     # 亮身
    HC = (222, 128, 160, 255)   # 高光
    M = (98, 32, 72, 255)       # 翼膜
    m = (152, 56, 100, 255)     # 翼膜亮
    G = (248, 196, 70, 255)     # 骨 / 角 / 爪 / 背棘
    g = (182, 128, 44, 255)     # 暗金
    WH = (246, 240, 226, 255)   # 牙白
    EYE = (255, 226, 88, 255)   # 眼
    FIRE = (242, 104, 48, 255)  # 口腔火
    FLARE = (255, 196, 100, 255)  # 火亮

    wing = [0, 1, 2, 1][pose]        # 0 上扬 / 1 平 / 2 下压
    wy = [0, 3, 6, 3][wing]
    tail = [0, 2, 5, 3][pose]
    glow = pose % 2 == 1             # 奇数帧嘴里冒火

    # ---- 上翼：大蝠翼，从背部向【右上方】展开（与头彻底分开） ----
    up = [(34, 19), (36, 6 + wy), (40, 1 + wy), (44, 7 + wy),
          (50, 0 + wy), (54, 8 + wy), (60, 5 + wy), (58, 13 + wy),
          (50, 15 + wy), (46, 19)]
    d.polygon(up, fill=M, outline=INK)
    for px, py in ((40, 1 + wy), (50, 0 + wy), (60, 5 + wy)):
        d.line([(34, 19), (px, py)], fill=G, width=1)   # 三根翼指骨
    d.line([(40, 10 + wy), (50, 4 + wy)], fill=m, width=1)
    d.line([(44, 15 + wy), (56, 9 + wy)], fill=m, width=1)
    for px, py in ((40, 1 + wy), (50, 0 + wy), (60, 5 + wy)):
        d.point((px, py), fill=WH)                       # 翼指白尖

    # ---- 下翼：近侧小翼，向左下展开 ----
    d.polygon([(38, 27), (32, 34), (24, 38), (18, 35),
               (24, 31), (32, 29)], fill=D, outline=INK)
    d.line([(38, 27), (24, 38)], fill=g, width=1)
    d.line([(38, 27), (18, 35)], fill=g, width=1)

    # ---- 分节长尾（向右上翘，末端菱形骨刺） ----
    ty = 24 - tail
    d.polygon([(44, 22), (54, ty), (62, ty - 3),
               (63, ty + 2), (58, ty + 5), (48, 30), (44, 29)],
              fill=D, outline=INK)
    d.line([(46, 26), (58, ty + 1)], fill=B, width=1)
    for tx, yy in ((50, ty + 3), (55, ty + 1)):
        d.line([(tx, yy - 1), (tx, yy + 2)], fill=g, width=1)
    d.polygon([(59, ty - 4), (64, ty - 7), (63, ty + 1), (59, ty + 1)],
              fill=G, outline=INK)

    # ---- 身体 + 腹甲横纹 + 背棘 ----
    d.ellipse([24, 18, 48, 32], fill=B, outline=INK)
    d.rectangle([28, 27, 44, 30], fill=g)
    for bx in range(29, 45, 3):
        d.line([(bx, 27), (bx, 30)], fill=D, width=1)
    d.line([(26, 26), (46, 26)], fill=HC, width=1)
    for sx in range(26, 46, 4):
        d.polygon([(sx, 19), (sx + 2, 15), (sx + 4, 19)], fill=G, outline=INK)

    # ---- 颈 ----
    d.polygon([(18, 17), (27, 19), (28, 27), (18, 25)], fill=b, outline=INK)
    d.line([(20, 19), (26, 21)], fill=HC, width=1)

    # ---- 头：细长楔形吻 + 张开的颚 ----
    d.polygon([(14, 14), (22, 16), (23, 22), (18, 25),
               (12, 24), (12, 17)], fill=B, outline=INK)   # 颅骨
    d.polygon([(0, 19), (12, 17), (16, 18), (16, 21), (2, 22)],
              fill=b, outline=INK)                          # 上颚长吻
    d.polygon([(2, 23), (16, 22), (20, 24), (18, 27), (5, 27), (1, 25)],
              fill=D, outline=INK)                          # 下颚
    d.polygon([(3, 22), (16, 22), (18, 24), (5, 25)], fill=FIRE)
    if glow:
        d.polygon([(4, 23), (15, 23), (16, 24), (5, 24)], fill=FLARE)
    for tx in (4, 9, 14):                                  # 上排獠牙
        d.polygon([(tx, 22), (tx + 2, 22), (tx + 1, 25)], fill=WH)
    for tx in (7, 12):                                    # 下排獠牙
        d.polygon([(tx, 23), (tx + 2, 23), (tx + 1, 25)], fill=WH)
    d.point((2, 19), fill=INK)                             # 鼻孔
    d.line([(3, 18), (12, 18)], fill=HC, width=1)          # 吻部高光

    # ---- 双角：细长后弯尖角（线 + 尖，不再是大色块） ----
    d.line([(18, 14), (22, 8), (26, 4)], fill=G, width=2)
    d.polygon([(24, 6), (27, 2), (28, 6), (26, 8)], fill=G)
    d.line([(21, 15), (26, 10), (30, 8)], fill=g, width=2)
    d.polygon([(28, 9), (32, 6), (32, 10), (30, 11)], fill=g)

    # ---- 眉脊 + 发亮的眼 ----
    d.line([(13, 15), (21, 16)], fill=HC, width=1)
    d.polygon([(15, 17), (20, 17), (19, 20), (15, 20)], fill=INK)
    d.rectangle([16, 18, 18, 19], fill=EYE if glow else (242, 122, 52, 255))
    d.point((16, 18), fill=WH)

    # ---- 前后爪（后画，压在下翼之前） ----
    for cx in (29, 40):
        d.polygon([(cx, 30), (cx + 5, 30), (cx + 4, 35), (cx + 1, 35)],
                  fill=D, outline=INK)
        for kx in (cx, cx + 2, cx + 4):
            d.polygon([(kx, 35), (kx + 2, 35), (kx + 1, 39)], fill=G)

    # ---- 嘴前火星 ----
    if glow:
        d.point((0, 21), fill=FLARE)
        d.point((1, 23), fill=FIRE)

    return im


def make_dragon():
    frames = [_dragon_frame(i) for i in range(4)]
    sheet = Image.new("RGBA", (DRAGON_W * len(frames), DRAGON_H), T)
    for i, f in enumerate(frames):
        sheet.paste(f, (i * DRAGON_W, 0))
    save(sheet, "dragon_sheet.png")
    save(frames[0], "dragon.png")


# ---------------------------------------------------------------
# 3) 水滴兽 / 史莱姆 12x10（运行时随机染色得到不同种类）
#    4 帧：正常 / 压扁 / 拉长跃起 / 眨眼回程 → slime_sheet.png
# ---------------------------------------------------------------
SLIME_P = {
    ".": T,
    "K": INK,
    "G": (46, 150, 82, 255),
    "L": (128, 232, 158, 255),
    "W": (232, 255, 240, 255),
}

SLIME_FRAMES = [
    # 0 正常
    ["............", ".....GG.....", "....GLLG....", "..GGLLLLGG..",
     ".GLLWWWWLLG.", "GLLLLLLLLLLG", "GLKLLKLLKLLG", "GLLLLLLLLLLG",
     ".GGGGGGGGGG.", "............"],
    # 1 压扁（落地瞬间）
    ["............", "............", "............", "....GGGG....",
     "..GGLLLLGG..", ".GLLWWWWLLG.", "GLLKLLKLLLLG", "GGLLLLLLLLGG",
     ".GGGGGGGGGG.", "............"],
    # 2 拉长（跃起）
    [".....GG.....", "....GLLG....", "...GGLLGG...", "..GLLLLLLG..",
     ".GLLWWWWLLG.", ".GLLLLLLLLG.", ".GLKLLKLLLG.", ".GLLLLLLLLG.",
     "..GGGGGGGG..", "............"],
    # 3 眨眼（回程）
    ["............", ".....GG.....", "....GLLG....", "..GGLLLLGG..",
     ".GLLWWWWLLG.", "GLLLLLLLLLLG", "GLLKKLLKKLLG", "GLLLLLLLLLLG",
     ".GGGGGGGGGG.", "............"],
]


def make_slime():
    frames = [rows_img(r, SLIME_P) for r in SLIME_FRAMES]
    sheet = Image.new("RGBA", (12 * len(frames), 10), T)
    for i, f in enumerate(frames):
        sheet.paste(f, (i * 12, 0))
    save(sheet, "slime_sheet.png")
    save(frames[0], "slime.png")


# ---------------------------------------------------------------
# 4) 火球 10x10 —— 4 帧火焰闪烁（外焰明暗 + 内核 + 环绕火星）
# ---------------------------------------------------------------
def _fireball_frame(i: int) -> Image.Image:
    im = Image.new("RGBA", (10, 10), T)
    d = ImageDraw.Draw(im)
    OUT = [(214, 68, 32, 255), (230, 84, 34, 255),
           (206, 58, 28, 255), (230, 84, 34, 255)][i]
    d.ellipse([1, 1, 8, 8], fill=OUT, outline=INK)
    d.ellipse([2, 2, 7, 7], fill=(244, 146, 44, 255))
    d.ellipse([3, 3, 6, 6], fill=(255, 224, 112, 255))
    d.point((4, 4), fill=(255, 248, 200, 255))
    sparks = [((1, 3), (8, 6)), ((2, 1), (7, 8)),
              ((0, 5), (9, 4)), ((3, 0), (6, 9))][i]
    for p in sparks:
        d.point(p, fill=(255, 190, 72, 255))
    return im


def make_fireball():
    frames = [_fireball_frame(i) for i in range(4)]
    sheet = Image.new("RGBA", (10 * len(frames), 10), T)
    for i, f in enumerate(frames):
        sheet.paste(f, (i * 10, 0))
    save(sheet, "fireball_sheet.png")
    save(frames[0], "fireball.png")


# ---------------------------------------------------------------
# 5) 公主 12x20
# ---------------------------------------------------------------
def make_princess():
    P = {
        ".": T,
        "K": INK,
        "H": (246, 214, 96, 255),      # 金发
        "h": (196, 152, 56, 255),
        "F": (250, 222, 198, 255),     # 脸
        "G": (240, 180, 41, 255),      # 皇冠
        "D": (214, 96, 148, 255),      # 裙
        "d": (154, 58, 106, 255),
        "W": (246, 240, 226, 255),
        "E": (58, 48, 84, 255),
    }
    rows = [
        "............",
        "....G.G.G...",
        "....GGGGG...",
        "....HHHHH...",
        "...HHHHHHH..",
        "...HFFFFFH..",
        "...HFEFEFH..",
        "...HFFFFFH..",
        "....hFFFh...",
        ".....FFF....",
        "...WWDDDWW..",
        "..WWDDDDDWW.",
        "..WDDDDDDDW.",
        "...DDDDDDD..",
        "...DDdDdDD..",
        "...DDDDDDD..",
        "..dDDDDDDDd.",
        "..ddDDDDDdd.",
        "...KK..KK...",
        "............",
    ]
    save(rows_img(rows, P), "princess.png")


# ---------------------------------------------------------------
# 6) 心 9x9（空血用 modulate 变灰）
# ---------------------------------------------------------------
def make_heart():
    P = {".": T, "K": (94, 20, 40, 255), "R": (234, 70, 88, 255), "H": (255, 156, 164, 255)}
    rows = [
        ".........",
        ".KK..KK..",
        "KRRRKRRRK",
        "KRHRRRRRK",
        "KRRRRRRRK",
        ".KRRRRRK.",
        "..KRRRK..",
        "...KRK...",
        "....K....",
    ]
    save(rows_img(rows, P), "heart.png")


# ---------------------------------------------------------------
# 7) 挥砍弧光 16x16
# ---------------------------------------------------------------
def make_slash():
    im = Image.new("RGBA", (16, 16), T)
    px = im.load()
    for deg in range(-72, 73, 7):
        a = math.radians(deg)
        for r, col in ((7.0, (246, 240, 226, 255)), (6.0, (240, 180, 41, 255))):
            x = int(9 - r * math.cos(a))
            y = int(8 + r * math.sin(a))
            if 0 <= x < 15 and 0 <= y < 15:
                px[x, y] = col
                px[x + 1, y] = col
    save(im, "slash.png")


# ---------------------------------------------------------------
# 8) 暗黑尖塔背景 320x360（比视口高一倍，向上攀爬时做视差滚动）
# ---------------------------------------------------------------
def make_tower_bg():
    W, H = 320, 360
    im = Image.new("RGB", (W, H), (20, 14, 34))
    d = ImageDraw.Draw(im)
    # 夜空色带
    bands = [(26, 16, 44), (30, 18, 48), (34, 20, 52), (38, 22, 54),
             (44, 24, 56), (50, 26, 56), (54, 26, 52), (58, 24, 46)]
    for i, c in enumerate(bands):
        y0 = i * (H // len(bands))
        y1 = (i + 1) * (H // len(bands))
        d.rectangle([0, y0, W, y1], fill=c)
    rng = random.Random(20261207)
    # 星
    for _ in range(110):
        x, y = rng.randrange(0, W), rng.randrange(0, 230)
        d.point((x, y), fill=rng.choice([(150, 140, 184), (196, 186, 220), (240, 226, 168)]))
    # 月
    d.ellipse([246, 34, 284, 72], fill=(232, 216, 158))
    d.ellipse([250, 38, 280, 68], fill=(248, 236, 190))
    d.ellipse([258, 44, 266, 52], fill=(224, 206, 150))
    # 云带
    for y, x0, x1, c in ((66, 0, 120, (44, 28, 62)), (92, 180, 320, (48, 30, 64)),
                         (128, 20, 150, (52, 32, 66)), (168, 200, 320, (56, 32, 64))):
        d.rectangle([x0, y, x1, y + 3], fill=c)
        d.rectangle([x0 + 12, y - 3, x1 - 20, y], fill=c)
    # 远处细塔剪影
    for bx, top, w in ((18, 120, 22), (74, 150, 14), (268, 108, 20)):
        d.polygon([(bx, H), (bx, top + 12), (bx + w // 2, top),
                   (bx + w, top + 12), (bx + w, H)], fill=(30, 20, 44))
        d.rectangle([bx + w // 2 - 1, top - 8, bx + w // 2 + 1, top], fill=(30, 20, 44))
    # 主塔：右侧一大片塔身，从底部贯到顶部
    tower = [(196, H), (196, 56), (204, 44), (210, 22), (222, 22),
             (228, 44), (236, 56), (236, H)]
    d.polygon(tower, fill=(36, 24, 52), outline=(18, 12, 28))
    d.polygon([(210, 22), (216, 0), (222, 22)], fill=(30, 20, 44), outline=(18, 12, 28))
    # 塔身砖纹
    for y in range(64, H, 9):
        d.line([(196, y), (236, y)], fill=(28, 18, 42), width=1)
    for y in range(64, H, 18):
        for x in (204, 216, 228):
            d.line([(x, y), (x, y + 9)], fill=(28, 18, 42), width=1)
    # 发光窗
    for wy in range(74, H - 10, 26):
        for wx in (204, 218):
            lit = rng.random() < 0.62
            c = (240, 168, 62) if lit else (48, 32, 58)
            d.rectangle([wx, wy, wx + 5, wy + 7], fill=(18, 12, 28))
            d.rectangle([wx + 1, wy + 1, wx + 4, wy + 6], fill=c)
    # 飞檐 / 垛口
    for yy in (120, 208, 296):
        d.rectangle([190, yy, 242, yy + 4], fill=(30, 20, 44), outline=(18, 12, 28))
        for xx in range(192, 242, 8):
            d.rectangle([xx, yy - 4, xx + 4, yy], fill=(36, 24, 52))
    # 底部城墙与拱门
    d.rectangle([0, 330, W, H], fill=(22, 14, 34))
    d.rectangle([0, 326, W, 330], fill=(30, 20, 44))
    for xx in range(0, W, 12):
        d.rectangle([xx, 322, xx + 7, 326], fill=(30, 20, 44))
    d.rectangle([140, 338, 180, H], fill=(14, 9, 24))
    d.ellipse([144, 330, 176, 350], fill=(14, 9, 24))
    im.save(os.path.join(SPR, "tower_bg.png"))
    print("  sprite tower_bg.png", im.size)


# ===============================================================
# 音频合成
# ===============================================================
RATE = 22050


def m2f(m):
    return 440.0 * (2.0 ** ((m - 69) / 12.0))


def sq(t, f):
    return 1.0 if (t * f) % 1.0 < 0.5 else -1.0


def tri(t, f):
    p = (t * f) % 1.0
    return 4.0 * abs(p - 0.5) - 1.0


def saw(t, f):
    return 2.0 * ((t * f) % 1.0) - 1.0


def env(u, a=0.01, rel=0.55):
    # u: 0..1 段内进度
    if u < a:
        return u / a
    if u > rel:
        return max(0.0, (1.0 - u) / (1.0 - rel))
    return 1.0


def nz(rng):
    return rng.uniform(-1.0, 1.0)


def write_wav(name, samples, peak=0.72):
    mx = max(1e-6, max(abs(s) for s in samples))
    scale = peak * 32767.0 / mx
    data = bytearray()
    for s in samples:
        v = int(max(-32768.0, min(32767.0, s * scale)))
        data += struct.pack("<h", v)
    with wave.open(os.path.join(AUD, name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(bytes(data))
    print("  audio ", name, "%.2fs" % (len(samples) / RATE))


def glide(f0, f1, dur, wavefn=sq, vol=0.5, noise=0.0):
    rng = random.Random(int(f0 + f1 + dur * 1000))
    n = int(RATE * dur)
    out = []
    for i in range(n):
        u = i / n
        t = i / RATE
        f = f0 + (f1 - f0) * u
        s = wavefn(t, f) * env(u, 0.02, 0.6) * vol
        if noise:
            s += nz(rng) * noise * env(u, 0.01, 0.7)
        out.append(s)
    return out


def notes_seq(notes, beat, wavefn=sq, vol=0.42):
    """notes: [(midi_or_None, beats), ...]"""
    out = []
    for midi, beats in notes:
        n = int(RATE * beat * beats)
        f = m2f(midi) if midi else 0.0
        for i in range(n):
            u = i / max(1, n - 1)
            out.append(wavefn(i / RATE, f) * env(u, 0.015, 0.82) * vol if f else 0.0)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for t in tracks:
        for i, v in enumerate(t):
            out[i] += v
    return out


def bgm(name, melody, bass, beat, hats=True, lead_vol=0.34):
    lead = notes_seq(melody, beat, sq, lead_vol)
    low = notes_seq(bass, beat, tri, 0.40)
    rng = random.Random(7)
    length = max(len(lead), len(low))
    perc = []
    steps = int(length / (RATE * beat / 2))
    for k in range(steps):
        seg = [0.0] * int(RATE * beat / 2)
        if hats and k % 2 == 0:
            for i in range(int(RATE * 0.02)):
                seg[i] = nz(rng) * 0.14 * (1.0 - i / (RATE * 0.02))
        if k % 4 == 0:
            for i in range(int(RATE * 0.09)):
                seg[i] += (nz(rng) * 0.30 if i < RATE * 0.05 else math.sin(i / RATE * 90) * 0.16) * (1.0 - i / (RATE * 0.09))
        perc += seg
    write_wav(name, mix(lead, low, perc))


def make_audio():
    # --- BGM：攀爬（A 小调，缓慢神秘） ---
    # A3=57 C4=60 D4=62 E4=64 G4=67 A4=69
    climb_mel = [
        (69, 1), (None, .5), (67, .5), (64, 1), (62, 1),
        (64, 1), (None, .5), (62, .5), (60, 1), (57, 1),
        (60, 1), (62, 1), (64, 2),
        (67, 1), (None, .5), (69, .5), (72, 1), (69, 1),
        (67, 1), (64, 1), (62, 2),
    ]
    climb_bass = [(45, 2), (45, 2), (41, 2), (41, 2),
                  (43, 2), (40, 2), (45, 2), (41, 2),
                  (43, 2), (45, 2)]
    # 用 0.26s 一拍 → 总长 16 拍 ≈ 4.2s（太短，重复一次做 8.4s）
    b = 0.26
    bgm("bgm_climb.wav", climb_mel * 2, climb_bass * 2, b, hats=True, lead_vol=0.30)

    # --- BGM：BOSS（更快、更紧、低音驱动） ---
    boss_mel = [
        (57, .5), (60, .5), (64, .5), (60, .5), (57, .5), (60, .5), (64, .5), (67, .5),
        (56, .5), (59, .5), (62, .5), (59, .5), (56, .5), (59, .5), (62, .5), (66, .5),
        (57, .5), (60, .5), (64, .5), (69, .5), (67, .5), (64, .5), (60, .5), (57, .5),
        (55, .5), (58, .5), (62, .5), (58, .5), (55, .5), (59, .5), (62, .5), (59, .5),
    ]
    boss_bass = [(33, 1), (33, 1), (33, 1), (33, 1),
                 (32, 1), (32, 1), (32, 1), (32, 1),
                 (33, 1), (33, 1), (33, 1), (33, 1),
                 (31, 1), (31, 1), (31, 1), (33, 1)]
    bgm("bgm_boss.wav", boss_mel * 2, boss_bass * 2, 0.19, hats=True, lead_vol=0.30)

    # --- 音效 ---
    write_wav("sfx_jump.wav", glide(300, 620, 0.13, sq, 0.42))
    write_wav("sfx_hook.wav", glide(560, 980, 0.11, sq, 0.36, noise=0.10))
    write_wav("sfx_pin.wav", mix(glide(420, 210, 0.10, tri, 0.40), glide(900, 700, 0.06, sq, 0.18)))
    write_wav("sfx_hit.wav", mix(glide(190, 88, 0.14, sq, 0.46),
                                 [nz(random.Random(i)) * 0.30 * (1 - i / (RATE * 0.10))
                                  for i in range(int(RATE * 0.10))]))
    write_wav("sfx_hurt.wav", glide(430, 110, 0.24, saw, 0.42, noise=0.10))
    write_wav("sfx_pickup.wav", notes_seq([(72, .12), (76, .12), (79, .18)], 1.0, sq, 0.36))
    write_wav("sfx_swing.wav", [nz(random.Random(i * 7)) * 0.42 * math.sin(math.pi * min(1.0, i / (RATE * 0.13)))
                                for i in range(int(RATE * 0.13))])
    write_wav("sfx_dragon.wav", mix(glide(96, 62, 0.55, saw, 0.46, noise=0.16),
                                    glide(150, 88, 0.55, sq, 0.18)))
    write_wav("sfx_fireball.wav", glide(190, 520, 0.20, saw, 0.30, noise=0.16))
    write_wav("sfx_slam.wav", mix(glide(120, 42, 0.34, tri, 0.52),
                                  [nz(random.Random(i)) * 0.36 * (1 - i / (RATE * 0.28)) for i in range(int(RATE * 0.28))]))
    write_wav("sfx_warn.wav", mix(notes_seq([(84, .09), (None, .06), (84, .09)], 1.0, sq, 0.34)))
    write_wav("sfx_menu.wav", glide(620, 880, 0.07, sq, 0.30))
    write_wav("sfx_win.wav", notes_seq([(60, .16), (64, .16), (67, .16), (72, .16),
                                        (76, .16), (79, .5)], 1.0, sq, 0.36))
    write_wav("sfx_slime.wav", glide(240, 90, 0.16, tri, 0.36, noise=0.08))


if __name__ == "__main__":
    print("generating sprites ...")
    for fn in (make_knight, make_dragon, make_slime, make_fireball,
               make_princess, make_heart, make_slash, make_tower_bg):
        fn()
    print("generating audio ...")
    make_audio()
    print("done.")
