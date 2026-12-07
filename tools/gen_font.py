# -*- coding: utf-8 -*-
"""
重建游戏内像素中文字体子集。

源字体：Zpix（12px 中文像素字）woff2，存放于工作区 .workbuddy/font/zpix.woff2。
把游戏里所有会显示的中文一次性收进子集，避免运行时出现豆腐块；
重新子集化后体积仍只有几十 KB。

新增 UI 文案后，把新汉字加进 UI_TEXT 再跑一次本脚本即可。
"""
import os
from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = r"C:/Users/LENOVO/WorkBuddy/2026-10-28-13-40-59/.workbuddy/font/zpix.woff2"
DST = os.path.join(ROOT, "fonts", "pixel-zh.ttf")

UI_TEXT = """
DEVILTOWER 恶魔塔 勇者斗恶龙 剧情模式 无尽模式 选择 开始 确认 返回 标题 界面
生命 高度 米 恶龙 阶段 宝石 用时 失误 最佳 新纪录 胜利 通关 失败 再来一次
剩余 击破 满血 血格 进度 对话框 计时 结算 评级 秒 次 级 第 一 二 三
暗黑尖塔 顶层 恶龙盘踞在塔顶 一道门通向塔后 吼 又来一个想救公主的勇者
爬上这座塔的人 没有一个活着下去 我的火焰会送你回地面 不错 你居然能伤到我
那就认真一点了 不可能 谢谢你 勇者 我等这一刻很久了 塔终于安静了
前往后方房间 接近公主 救出公主 按 空格 继续 警告 躲开 火球 砸击 预警
钩锁 出钩 取消 普攻 跳跃 移动 鼠标 右键 左键 键 操作 说明
游戏 结束 重新 挑战 记录 模式 菜单 黑暗 光明 终于 完成 城堡 房间 后方 找到
水滴兽 史莱姆 怪物 平台 落脚 随机 数量 合适 攻击 受伤 无敌 帧 冷却 半血 提速
三格 抵达 触发 对话 胜利条件 提示 进入 救出 恭喜
可以 用 扔 出 造成 伤害 既 也 墙壁 大前提 如果 就 不再 后方
飞行 每隔 五 秒 释放 一颗 碰到 会 受到 一点 设定为
中途 随机 对 正 下方 地面 砸去 之前 有 零点三秒 预警
出现在 速度 突然 加快 结束 之后 提示 进入 找到
故事 开场 旁白 选项 按住 松开 短跳 滞空 顶点
设计 手册 搭建 指南 组件 模板 参数 碰撞 贴图 像素 字体 音频 音效
背景 音乐 存档 难度 手感 二次 钉墙 拉拽 命中 射程 法线 物理
节点 场景 脚本 导入 渲染 视口 相机 边界 状态机 信号
生成 死亡 复活 重生 成功 加油 太棒了
按 键 或 左 右 上 下 方向 选择 项目 设置
我 你 他 她 的 了 在 是 不 会 来 去 吧 啊 这 那 与 和 或 被 把 从 到
上 下 中 里 外 时 候 已 经 还 只 更 最 很 太 好 坏 快 慢 新 旧 大 小 多 少
， 。 ： ！ ？ 、 （ ） 【 】 … — · 「 」 → ← ↑ ↓
"""


def main():
    if not os.path.exists(SRC):
        raise SystemExit("找不到源字体：%s" % SRC)
    chars = set(UI_TEXT)
    for i in range(0x20, 0x7F):
        chars.add(chr(i))
    # 扫描项目里所有脚本与场景，自动收录实际写进 UI 的中文/标点，
    # 这样以后改对话文案不用再手动维护上面的清单，也不会出现豆腐块。
    for base, dirs, files in os.walk(ROOT):
        if ".git" in dirs:
            dirs.remove(".git")
        if ".godot" in dirs:
            dirs.remove(".godot")
        for fn in files:
            if fn.endswith((".gd", ".tscn")):
                try:
                    txt = open(os.path.join(base, fn), encoding="utf-8").read()
                except Exception:
                    continue
                for ch in txt:
                    o = ord(ch)
                    if 0x4E00 <= o <= 0x9FFF or 0x3000 <= o <= 0x303F or 0xFF00 <= o <= 0xFFEF:
                        chars.add(ch)
    font = TTFont(SRC)
    print("源字体：upem=%d 字形=%d" % (font["head"].unitsPerEm, len(font.getGlyphOrder())))
    opt = subset.Options()
    opt.flavor = None
    opt.layout_features = ["*"]
    opt.name_IDs = ["*"]
    opt.notdef_outline = True
    opt.recalc_bounds = True
    sub = subset.Subsetter(options=opt)
    sub.populate(text="".join(sorted(chars)))
    sub.subset(font)
    subset.save_font(font, DST, opt)
    print("输出：%s  %.1f KB  字符数 %d" % (DST, os.path.getsize(DST) / 1024, len(chars)))


if __name__ == "__main__":
    main()
