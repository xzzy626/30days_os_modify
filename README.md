# 30days_os_modify

基于《30天自制操作系统》（Haribote OS / OSASK，川合秀实著）及其社区中文源码 [yourtion/30dayMakeOS](https://github.com/yourtion/30dayMakeOS) 的学习、整理与改造仓库。

本仓库包含完整的 **tolset 工具集**、原书 **逐日源码（01_day ~ 30_day）**，以及在原书基础上改造的 **`my_os_30days`** 操作系统版本：

| 版本 | 内存管理方式 | 说明 |
| --- | --- | --- |
| `no_virtual_mem_ver` | 段式（原始思路） | 每个应用使用不同的段基址区分地址空间 |
| `virtual_mem_ver` | PAE 三级页表 + 分页 | 每个任务独立地址空间，实现任务间内存隔离 |

> `virtual_mem_ver` 的详细实现剖析见 [`my_os_30days/program/virtual_mem_ver/vm_func.md`](my_os_30days/program/virtual_mem_ver/vm_func.md)（同目录还提供 `.html` 和 `.pdf` 版本）。

---

## 目录结构

```text
.
├── 30dayMakeOS/                 # 原书逐日源码（01_day ~ 30_day）+ 原版 tolset
│   ├── 01_day/ ~ 30_day/        # 每一天的源码
│   ├── tolset/                  # 原版工具链与批处理模板
│   └── README.md                # 上游仓库说明（含每天内容简介）
├── my_os_30days/                # 个人改造的 OS 源码
│   ├── ipl.nas / Makefile        # 引导扇区与顶层构建脚本
│   └── program/
│       ├── no_virtual_mem_ver/  # 段式内存管理版本
│       └── virtual_mem_ver/     # 虚拟内存（PAE 分页）版本
│           ├── zhuang/          # 内核源码（asmhead.S, bootpack.c, memory.c, mtask.c ...）
│           ├── apilib/          # 应用 API 库
│           ├── normal_func/     # 内核/应用公共函数
│           ├── <app>/           # 各示例应用（calc, snake, invader, mmlplay ...）
│           └── vm_func.md       # 虚拟内存实现详解
├── z_tools/                     # 原版 30 天 OS 工具链（nask, edimg, qemu 等）
├── z_new_o/                     # tolset 辅助模板：新建应用
├── z_new_w/                     # tolset 辅助模板：新建窗口应用
├── z_osabin/                    # OSA 镜像运行脚本（run.bat / !run_opt.txt）
├── Bz162/                       # Bz 编辑器、HxD 十六进制编辑器等工具
├── GPL.txt / LGPL.txt / license.txt
└── README.md
```

## 主要改动（`virtual_mem_ver`）

- **引导期开启 PAE 分页**：在 `zhuang/asmhead.S` 中建立 PDPT → PD → PT 三级页表，并用 2MB 大页完成早期的恒等映射。
- **内核重定位到高端地址**：内核链接在 `0xC0280000`，物理 0~32MB 映射到虚拟 `0xC0000000` 起的高端空间。
- **每任务独立页表**：每个任务分配一张 4KB 的 PDPT，只复制内核映射项、清空低 3GB 映射；任务切换时随 TSS 自动切换 `CR3`，任务之间互相不可见。
- **应用地址空间虚拟化**：所有应用的代码固定映射到虚拟地址 0，数据/栈/堆固定映射到 `0x100000`，底层物理页由内存管理器任意分配，因此两个应用可以在相同虚拟地址上拥有不同的物理内存。
- **`map_range` 按需建表**：按三级页表逐级遍历，中间页表不存在时才分配。
- **跨任务窗口缓冲区共享**与**缺页异常处理**（缺页时打印 EIP 并终止应用）。
- 其余外围模块（图形、图层、定时器、多任务、窗口、控制台、文件系统、应用 API 库等）沿用并适配原书设计。

### 已知局限

该版本实现的是**页式地址空间虚拟化与任务间内存隔离**，并不包含按需调页、页面置换（swap）、写时复制等完整虚拟内存特性；此外还存在应用退出后页表项未清理、部分路径未刷新 TLB 等问题。完整列表与修复建议见 [`vm_func.md` 第 13 节](my_os_30days/program/virtual_mem_ver/vm_func.md#13-局限与已知问题)。

---

## 构建与运行

### 方式一：现代工具链（推荐，`my_os_30days/program/*_ver`）

`no_virtual_mem_ver` 与 `virtual_mem_ver` 已改用 GCC / NASM 编译，并使用 `mkfs.fat`、`mcopy` 生成 FAT12 磁盘镜像，可在 **WSL / Linux** 下直接构建（原版 Windows 工具链不再必需）。

**依赖：**

```bash
sudo apt install build-essential gcc-multilib nasm binutils make \
                 dosfstools mtools python3 qemu-system-x86
```

**构建并运行：**

```bash
cd my_os_30days/program/virtual_mem_ver

make        # 编译内核、应用并生成 haribote.img
make run    # 用 QEMU 启动，同时输出调试日志 qemu_os.log
make db_run # 启动 QEMU 并等待 GDB 连接（-s -S）
make run1   # 不重新构建，直接启动现有镜像
make clean  # 清理编译产物
```

`no_virtual_mem_ver` 的使用方式相同：

```bash
cd my_os_30days/program/no_virtual_mem_ver
make
make run
```

> 两个版本的 `zhuang/Makefile` 中默认使用 `qemu-system-x86_64` 和 `-m 32M`（内核内存管理代码按 32MB 物理内存硬编码，调整内存大小时需同步修改 `zhuang/bootpack.c`）。

### 方式二：原版 z_tools 工具链（`30dayMakeOS/` 及 `my_os_30days` 顶层）

原书逐日源码仍使用 Windows 下的原版工具链（`z_tools/`，包含 `nask.exe`、`edimg.exe`、`make.exe`、`qemu` 等）。

1. 保持 `z_tools/` 与源码目录为同级目录（源码中的 `Makefile` 通过 `../z_tools/` 引用工具）。
2. 在源码目录中运行 `make.bat` 或 `!cons_nt.bat` 打开控制台，再执行：

```bat
make run        :: 生成镜像并通过 z_tools 自带的 QEMU 运行
```

更多说明可参考 [`30dayMakeOS/README.md`](30dayMakeOS/README.md)。

---

## 学习文档

- [`my_os_30days/program/virtual_mem_ver/vm_func.md`](my_os_30days/program/virtual_mem_ver/vm_func.md)：`virtual_mem_ver` 虚拟内存实现详解 —— 含三层虚拟化总览、PAE 三级页表数据结构、引导期页表搭建、每任务页表、`map_range` 遍历、应用地址空间布局、跨任务共享、缺页处理、与段式版本对比、完整启动时序、已知问题与关键代码索引。
- [`30dayMakeOS/README.md`](30dayMakeOS/README.md)：《30天自制操作系统》每日主题与内容简介（来自上游仓库）。

## 许可与致谢

- 原书及 OSASK 源码、`z_tools` 工具链：川合秀实（H.Kawai）《30天自制操作系统》，遵循 `license.txt`（川合堂许可协议）以及 `GPL.txt` / `LGPL.txt`。
- 中文逐日源码与 README：基于 [yourtion/30dayMakeOS](https://github.com/yourtion/30dayMakeOS)。
- `Bz162/` 中的 Bz 编辑器、HxD 十六进制编辑器：版权归各自作者所有，仅作学习工具一并保留。

本项目仅用于个人学习与交流。
