# 游戏项目 · 钩锁原型

一个 Godot 4.0 的 2D 平台跳跃原型：主角用钩锁钩住垂直墙面，被拉到墙边后**钉在墙上**，可以反复出钩攀爬。画面是 320×180 的低分辨率像素风。

## 操作

| 操作 | 按键 |
|---|---|
| 左右移动 | A / D（或 ← / →） |
| 跳跃 | 空格 / W / ↑ |
| 出钩 | **J 或鼠标左键** |
| 出钩方向 | **由鼠标光标位置决定**（钩爪飞向鼠标方向） |
| 钉墙后转向 | A / D（只转向，不移动） |
| 解除钉墙 | 再按一次出钩键 |

## 钩锁规则（本项目的核心玩法）

1. 出钩方向 = 从胸口指向鼠标，任意角度。
2. 只有**垂直墙面**（法线水平）能钩住；打到地面、天花板会空钩收回。
3. 超过射程（默认 260px）自动收回。
4. 命中后角色被拉向锚点，**钩锁不会消失**。
5. 到达墙面后角色被**固定在墙上**（重力关闭、位置锁定），直到下一次出钩。
6. 钉墙状态下可以直接**二次出钩**，所以能两面墙来回钩着往上爬。

## 目录结构

```
游戏项目1/
├── CharacterBody2D.gd        # 玩家：移动 + 钩锁状态机
├── node_2d.tscn              # 演示关卡（竖井 + 双墙 + 尖刺 + 宝石）
├── components/               # 可复用的关卡组件
│   ├── hook_wall.tscn        # 可钩砖墙（16×192，物理层 1+2）
│   ├── spike.tscn / .gd      # 尖刺：碰到玩家送回出生点
│   └── gem.tscn / .gd        # 宝石：碰到即收集消失
└── sprites/                  # 全部像素素材（本项目自绘）
    ├── player.png            # 16×24 角色
    ├── ground.png            # 16×16 地砖
    ├── wall.png              # 16×16 砖墙
    ├── hook.png              # 8×8 钩爪
    ├── spike.png             # 16×8 尖刺
    └── gem.png               # 8×8 宝石
```

## 物理层约定

| 层 | 用途 |
|---|---|
| 1 | 世界（地面、玩家、普通墙体） |
| 2 | **可钩墙**（只被钩爪射线检测） |

`HookWall` 的 `collision_layer = 3`（层 1 + 层 2），所以既能挡住角色，又能被钩爪射线命中。自定义新墙时记得保持这个设置。

## 手感参数

都在 `CharacterBody2D.gd` 顶部：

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

## 参考的开源项目

钩锁的**玩法逻辑为本项目原创**（「拉到墙边钉住 + 可二次出钩」这套规则和下面几个摆荡式实现都不同），架构上参考了这些仓库的状态机与物理层划分思路：

- [tmoss0/Project-Plant](https://github.com/tmoss0/Project-Plant) — MIT，Godot 4.4，玩家状态机与 GrappleSurface 碰撞层设计
- [LuizZak/GodotGrapplingHook](https://github.com/LuizZak/GodotGrapplingHook) — MIT，基于原生物理的链式绳索
- [mujtaba-io/godot-grappling-hook](https://github.com/mujtaba-io/godot-grappling-hook) — 摆荡式钩锁（单摆实现）
- [curtjs/grappling-hook-2d](https://github.com/curtjs/grappling-hook-2d) — 弹簧式钩锁

以上项目代码均未直接拷贝；如需引用请各自遵守其 MIT 许可。

## 素材授权

`sprites/` 下的全部像素素材由本项目自行绘制，以 CC0（公有领域）释出，可自由使用、修改、商用，无需署名。
