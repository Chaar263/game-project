# 游戏项目 · 钩锁原型

一个 Godot 4.0 的 2D 像素平台原型：主角用钩锁钩住竖直墙面，被拉到墙边后**钉在墙上**，可以反复出钩向上攀爬。收集完全部宝石即停表结算。

仓库：https://github.com/Chaar263/game-project

## 操作

| 操作 | 按键 |
|---|---|
| 左右移动 | A / D（或 ← / →） |
| 跳跃 | 空格 / W / ↑ |
| 出钩 | **J 或鼠标左键** |
| 出钩方向 | **鼠标指向哪里就往哪里飞**（任意角度） |
| **取消出钩** | **鼠标右键 / S** |
| 钉墙后转向 | A / D（只转向，不移动） |
| 解除钉墙 | 再出一次钩，或右键取消（取消后会往下掉） |
| 开始 / 重来 | 空格（结算后 R 也可以） |

> 按键在 `player.gd` 的 `_ensure_actions()` 里运行时注册，不用先去项目设置配输入映射；如果你在编辑器里正式配过同名动作，脚本会优先用你的配置。

## 一局是怎么走的

1. 进关卡 → 显示开始面板（此时玩家被冻结，计时器停在 `00:00.00`）
2. 按任意操作键 → 开始计时
3. HUD 左上显示 `宝石 n/N`，右上显示计时
4. 碰到宝石 → 计数 +1；**最后一颗到手的瞬间停表**，弹出结算面板
5. 结算显示评级、用时、宝石数、失误次数、最佳记录；按 R 或空格重来

最佳成绩存在 `user://record.cfg`，按关卡标题分别记录，重开编辑器也在。

### 评级规则（`level.gd` 的 `par_time`）

| 评级 | 条件 |
|---|---|
| S | 用时 ≤ `par_time × 0.75` 且 0 失误 |
| A | 用时 ≤ `par_time` |
| B | 用时 ≤ `par_time × 1.8` |
| C | 其余 |

失误（踩尖刺回出生点）**不会重置计时**，只会让 S 变难拿——这是有意的设计：惩罚要轻，但不能没有代价。

## 钩锁规则

1. 出钩方向 = 从胸口指向鼠标，任意角度。
2. 只有**竖直墙面**（碰撞法线水平）能钩住；打到地面/天花板会空钩收回。
3. 超过射程（260px）自动收回。
4. 命中后角色被拉向锚点，**钩锁不会消失**。
5. 到达墙面后角色被**固定在墙上**（重力关闭、位置锁定），直到下一次出钩或取消。
6. 钉墙状态下可以直接**二次出钩**，所以能两面墙来回钩着往上爬。
7. **右键 / S 随时取消**：飞行中撤销、拉拽中松脱、钉墙时脱离墙面自然下落。

## 目录结构

```
游戏项目1/
├── player.gd / player.tscn        # 玩家：移动 + 钩锁状态机（含相机）
├── level.gd                      # 关卡总管：计时、宝石计数、开始/结算、记录
├── levels/
│   ├── level_01.tscn             # 示例关卡「竖井试炼」（3 颗宝石）
│   └── level_template.tscn       # 空白模板：做新关卡从这里复制
├── ui/
│   ├── hud.gd / hud.tscn         # HUD + 开始面板 + 结算面板（代码搭建）
│   └── (字体) ../fonts/pixel-zh.ttf
├── components/                   # ★ 可复用的关卡模块
│   ├── platform.tscn / .gd       # 地面平台：tiles 改宽度
│   ├── hook_wall.tscn / .gd      # 可钩墙：tiles 改高度
│   ├── spike.tscn / .gd          # 尖刺：碰到送回出生点
│   └── gem.tscn / .gd            # 宝石：碰到即收集
├── fonts/pixel-zh.ttf            # Zpix 像素中文字体子集（22KB）
├── sprites/                      # 全部像素素材（本项目自绘，CC0）
└── 关卡设计手册.md / 关卡搭建指南.md
```

## 物理层约定

| 层 | 用途 |
|---|---|
| 1 | 世界（地面、平台、玩家、普通墙体） |
| 2 | **可钩墙**（只被钩爪射线检测） |

`HookWall` 的 `collision_layer = 3`（层 1 + 层 2），所以既能挡住角色，又能被钩爪射线命中。自定义新墙时保持这个设置。

## 手感参数

`player.gd` 顶部：

```gdscript
const SPEED = 300.0          # 水平速度
const JUMP_VELOCITY = -400.0 # 跳跃初速
const COYOTE_TIME = 0.12     # 土狼时间
const HOOK_SPEED = 900.0     # 钩爪飞行速度
const HOOK_MAX_DIST = 260.0  # 最大射程
const PULL_SPEED = 700.0     # 拉向墙的速度
const ARRIVE_DIST = 14.0     # 到达判定
const PIN_GAP = 9.0          # 钉墙时离墙距离
```

`level.gd` 的检查器里：`level_title`（关卡名 / 记录键）、`par_time`（标准用时）、`auto_start`、`camera_bounds`（摄像机边界）。

## 参考的开源项目

钩锁玩法逻辑为本项目原创（「拉到墙边钉住 + 可二次出钩」和下面几个摆荡式实现都不同），架构上参考了状态机与物理层划分思路：

- [tmoss0/Project-Plant](https://github.com/tmoss0/Project-Plant) — MIT，玩家状态机与 GrappleSurface 碰撞层
- [LuizZak/GodotGrapplingHook](https://github.com/LuizZak/GodotGrapplingHook) — MIT，链式绳索
- [mujtaba-io/godot-grappling-hook](https://github.com/mujtaba-io/godot-grappling-hook) — 摆荡式（单摆）
- [curtjs/grappling-hook-2d](https://github.com/curtjs/grappling-hook-2d) — 弹簧式

以上代码均未直接拷贝；如需引用请各自遵守其许可。

## 字体与素材授权

- `sprites/` 下全部像素素材由本项目自绘，以 CC0 释出。
- `fonts/pixel-zh.ttf` 是 [Zpix（最像素）](https://github.com/SolidZORO/zpix-pixel-font) 的子集（只保留游戏 UI 用到的字），请遵循原字体仓库的许可声明。若你新增了 UI 文字却显示成方框，说明该字不在子集里，重新做一次子集化即可（做法见 `关卡搭建指南.md` 末尾）。
