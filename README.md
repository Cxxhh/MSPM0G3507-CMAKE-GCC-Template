# MSPM0G3507 CMake 工程

使用 CMake、Arm GNU Toolchain 和逐飞 MSPM0G3507 开源库构建裸机固件（不含 RTOS）。应用入口是 `src/main.c`，示例每秒翻转一次 PA14。

本教程以 Windows 为主，从安装工具到烧录、调试依次说明。

## 快速开始

工具都装好后：

```bat
copy .env.example .env
notepad .env
run.bat
```

在 `.env` 中填好工具目录，然后在菜单里选“构建”或“构建并烧录”。

## 1. 安装工具

| 工具 | 用途 | 说明 |
| --- | --- | --- |
| [Arm GNU Toolchain](https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads) | 编译 | 选 `arm-none-eabi` 版本，已用 14.2.Rel1 测试 |
| [CMake](https://cmake.org/download/) | 配置工程 | 3.20 或更新版本 |
| [Ninja](https://github.com/ninja-build/ninja/releases) | 执行构建 | 解压即用 |
| [OpenOCD](https://github.com/xpack-dev-tools/openocd-xpack/releases/tag/v0.12.0-7) | 烧录 | 必须支持 MSPM0，见下文 |
| [probe-rs](https://probe.rs/docs/getting-started/installation/) | 烧录、VS Code 调试 | 可选 |

### OpenOCD 版本

推荐 [xPack OpenOCD 0.12.0-7](https://github.com/xpack-dev-tools/openocd-xpack/releases/tag/v0.12.0-7)，已包含 MSPM0 支持。下载 `xpack-openocd-0.12.0-7-win32-x64.zip`，解压到固定目录，例如 `C:/tools`，然后把 `.env` 中的 `OPENOCD_BIN` 设为 `C:/tools/xpack-openocd-0.12.0-7/bin`。

不要只复制 `openocd.exe`，它需要同目录的 DLL 和上一级 `openocd/scripts` 中的配置文件。

不同构建的芯片配置文件名不同，`OPENOCD_TARGET` 要与之对应：

| 构建 | MSPM0 支持 | `OPENOCD_TARGET` |
| --- | --- | --- |
| xPack 0.12.0-7 | 有 | `target/ti_mspm0.cfg` |
| OpenOCD 官方 `latest` | 有 | `target/ti/mspm0.cfg` |
| OpenOCD 官方 0.12.0 | 无 | 不可用 |

## 2. 配置 .env

`.env` 保存本机的工具路径，不提交到 Git；`.env.example` 是提交到仓库的模板。

| 设置 | 含义 | 留空时 |
| --- | --- | --- |
| `ARM_TOOLCHAIN_BIN` | `arm-none-eabi-gcc.exe` 所在目录 | 从 PATH 查找 |
| `CMAKE_BIN` | `cmake.exe` 所在目录 | 从 PATH 查找 |
| `NINJA_BIN` | `ninja.exe` 所在目录 | 从 PATH 查找 |
| `FLASH_TOOL` | 烧录工具，`openocd` 或 `probe-rs` | `probe-rs` |
| `OPENOCD_BIN` | `openocd.exe` 所在目录 | 从 PATH 查找 |
| `OPENOCD_INTERFACE` | 调试器配置文件 | `interface/xds110.cfg` |
| `OPENOCD_TARGET` | 芯片配置文件 | `target/ti_mspm0.cfg` |
| `PROBE_RS_BIN` | `probe-rs.exe` 所在目录 | 从 PATH 查找 |

- 路径填目录，不要填到 `.exe`；含空格也不需要引号。
- 注释单独占一行，不能写在值后面。
- 修改编译器或 Ninja 路径后，`run.bat` 会自动重新配置构建目录。
- `.env` 只对 `run.bat` 生效。VS Code 任务、`run.sh` 和手动执行的 `cmake` 使用系统 PATH。

不确定工具在哪里时，可用 `where arm-none-eabi-gcc` 查找已加入 PATH 的工具。

## 3. 构建

直接运行 `run.bat` 会显示菜单：上下键选择，回车执行，数字直达，Tab 切换 Debug / Release，Esc 退出。也可以带参数直接执行：

```bat
run.bat build
run.bat build Release
run.bat rebuild
run.bat flash
run.bat reset
```

依次为：构建 Debug、构建 Release、清理后重新构建、构建并烧录、复位芯片。各命令都可在末尾加 `Release`。

Debug 输出到 `build/seekfree`，Release 输出到 `build/seekfree-release`，产物为 `mspm0g3507.elf`、`.hex`、`.bin` 和 `.map`。

Linux / macOS 可用 `sh run.sh`，它只构建 Debug，不烧录。也可以手动构建：

```sh
cmake -S . -B build/seekfree -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build/seekfree
```

## 4. 接线与烧录

芯片只支持 SWD 调试。使用外接调试器时连接：

| 调试器 | MSPM0G3507 |
| --- | --- |
| SWDIO | PA19 |
| SWCLK | PA20 |
| GND | GND |
| NRST（建议） | NRST |

目标板需要供电，调试器与目标板必须共地。

按调试器设置 `.env` 中的 `OPENOCD_INTERFACE`：

- XDS110（TI LaunchPad 板载）：`interface/xds110.cfg`
- DAPLink 等 CMSIS-DAP 调试器：`interface/cmsis-dap.cfg`

然后运行 `run.bat flash`。它等价于：

```sh
openocd -f interface/xds110.cfg -f target/ti_mspm0.cfg -c "program build/seekfree/mspm0g3507.elf verify reset exit"
```

烧录成功后，PA14 每秒翻转一次。本工程尚未进行硬件烧录验证。

## 5. VS Code 开发与调试

1. 安装 clangd、probe-rs（Debugger for probe-rs）扩展，并安装 probe-rs。
2. 把 CMake、Ninja、编译链和 probe-rs 加入系统 PATH，然后重启 VS Code。
3. 按 `Ctrl+Shift+B` 构建。clangd 使用 `build/seekfree/compile_commands.json`，所以至少要先构建一次 Debug。
4. 按 `F5` 构建、烧录并开始调试。

`F5` 固定使用 probe-rs，不受 `.env` 中 `FLASH_TOOL` 的影响。

## 6. 编写应用

`src/main.c` 的基本结构：

```c
#include "zf_common_headfile.h"

int main(void)
{
    clock_init(SYSTEM_CLOCK_80M);
    gpio_init(A14, GPO, GPIO_LOW, GPO_PUSH_PULL);

    while (1) {
        gpio_toggle_level(A14);
        system_delay_ms(1000);
    }
}
```

**添加源文件**：把 `.c` 放进 `src/`，并加入 `CMakeLists.txt` 的 `add_executable`；头文件放进 `include/`。逐飞库目录中的 `.c` 会自动加入。

**串口打印**：先调用 `debug_init()`，再使用 `printf`。默认为 UART0，TX = PA10，RX = PA11，波特率 115200。

**周期任务**：用 PIT 定时中断，中断入口已在 `src/isr.c` 中写好。回调里只做短小的工作，不要延时或打印：

```c
static volatile uint8 flag_10ms = 0;

static void on_10ms(uint32 state, void *ptr)
{
    flag_10ms = 1;
}

/* 在 clock_init() 之后调用 */
pit_ms_init(PIT_TIM_G0, 10, on_10ms, NULL);
```

主循环检测到 `flag_10ms` 后清零并执行任务。

## 工程结构

```text
├── .env.example               # 本机工具配置模板
├── CMakeLists.txt
├── cmake/arm-none-eabi.cmake  # GCC 交叉编译工具链
├── run.bat                    # Windows 菜单入口
├── run.sh                     # Linux / macOS 构建脚本
├── scripts/run.ps1            # run.bat 的实现
├── src/                       # 应用、中断和 GCC 启动代码
├── include/                   # 应用头文件
├── third_party/seekfree/      # 逐飞库、配套 TI SDK 和许可文件
└── mspm0g3507.lds             # GCC 链接脚本
```

## 常见问题

**提示找不到某个工具**：检查 `.env` 中对应的 `*_BIN`，应为目录且其中有该 `.exe`。

**OpenOCD 提示 `Can't find target/ti_mspm0.cfg`**：`OPENOCD_TARGET` 与所用构建不匹配、版本不支持 MSPM0，或解压不完整，见“OpenOCD 版本”。

**OpenOCD 找不到调试器**：检查 USB 连接和 `OPENOCD_INTERFACE`，并关闭正在占用调试器的程序（CCS、Keil、VS Code 调试会话等）。

**程序烧录成功但不运行**：默认时钟配置依赖 40 MHz 外部晶振，请确认板上有该晶振。

**链接时提示 `wchar_t` 大小不同**：见下方适配说明，属于已知提示。

**`clock_get_time_ms()` 不再增加**：逐飞延时函数会重新配置 SysTick 并关闭其中断。需要持续计时请改用 PIT。

## 适配说明

- 逐飞源码来自 [chenguanyi/MSPM0G3507](https://github.com/chenguanyi/MSPM0G3507)，提交 `8a6329aa6e02d63ba23d2ed0d8f0e24cc17e376c`。使用其 `zf_common`、`zf_components`、`zf_driver`、`zf_device` 和配套 SDK；`components/seekfree_assistant` 是另一份同名组件，未加入构建。
- 逐飞提供的启动文件是 Keil 汇编版本；本工程使用原模板中的 TI GCC 启动文件和链接脚本。
- 逐飞的 SysConfig 输出包含同名时钟函数，本工程将 TI DriverLib 中对应的四个实现设为弱符号，以使用逐飞的配置实现。
- 逐飞调试代码的 `fputc` 声明已适配 GCC，并为 newlib 增加 `_write`。
- 上游只提供 `zf_device_config.lib` 中的设备配置数据，没有对应源码。该库由 Arm 工具链编译，使用 2 字节 `wchar_t`，GCC newlib 使用 4 字节，因此链接器可能提示宽字符 ABI 差异。该库导出的三个符号是字节数组，应用与该库之间不应传递 `wchar_t`。外设功能仍需在硬件上验证。

## 许可

逐飞库的版权声明及 GPL-3.0 许可证见 `third_party/seekfree/`。TI SDK 和 CMSIS 等第三方文件保留各自的许可声明。分发包含逐飞库的固件或源码时请遵守相应许可证。
