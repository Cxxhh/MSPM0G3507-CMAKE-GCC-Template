# run.bat 的实现。无参数时显示菜单；带参数时直接执行，便于脚本和 CI 调用。
# 需兼容 Windows PowerShell 5.1；文件须保存为 UTF-8 BOM，否则中文会乱码。
param(
    [ValidateSet('menu', 'build', 'rebuild', 'flash', 'reset')]
    [string]$Action = 'menu',
    [ValidateSet('Debug', 'Release')]
    [string]$Config = 'Debug'
)

$Chip = 'MSPM0G3507'
$BuildDirs = @{ Debug = 'build/seekfree'; Release = 'build/seekfree-release' }
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)

# .env 中允许的设置及默认值；说明见 .env.example。
$Settings = @{
    ARM_TOOLCHAIN_BIN = ''
    CMAKE_BIN         = ''
    NINJA_BIN         = ''
    OPENOCD_BIN       = ''
    PROBE_RS_BIN      = ''
    FLASH_TOOL        = 'probe-rs'
    OPENOCD_INTERFACE = 'interface/xds110.cfg'
    OPENOCD_TARGET    = 'target/ti_mspm0.cfg'
}

function Stop-WithError([string]$Message) {
    Write-Host $Message -ForegroundColor Red
    exit 1
}

function Import-DotEnv {
    if (-not (Test-Path -LiteralPath '.env')) { return }
    foreach ($line in Get-Content -LiteralPath '.env' -Encoding UTF8) {
        if ($line -match '^\s*(#|$)') { continue }
        if ($line -notmatch '^\s*(\w+)\s*=(.*)$') { Stop-WithError ".env 格式错误：$line" }
        $name = $Matches[1]
        $value = $Matches[2].Trim().Trim('"', "'")
        if (-not $Settings.ContainsKey($name)) { Stop-WithError ".env 中有未知设置：$name" }
        if ($value) { $Settings[$name] = $value }
    }
    if ($Settings.FLASH_TOOL -notin 'openocd', 'probe-rs') {
        Stop-WithError '.env 中的 FLASH_TOOL 只能是 openocd 或 probe-rs'
    }
    foreach ($name in 'ARM_TOOLCHAIN_BIN', 'CMAKE_BIN', 'NINJA_BIN', 'OPENOCD_BIN', 'PROBE_RS_BIN') {
        $dir = $Settings[$name]
        if (-not $dir) { continue }
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { Stop-WithError ".env 中 $name 的目录不存在：$dir" }
        $env:PATH = "$dir;$env:PATH"
    }
}

# 结果放在 $script:ExitCode 而不用返回值：捕获函数输出会吞掉 cmake 的实时输出和颜色。
$script:ExitCode = 0

function Find-Tool([string]$Name) {
    $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    $cargo = Join-Path $env:USERPROFILE ".cargo\bin\$Name.exe"
    if (Test-Path -LiteralPath $cargo) { return $cargo }
}

function Invoke-Tool([string]$Name, [string[]]$Arguments) {
    $tool = Find-Tool $Name
    if (-not $tool) {
        Write-Host "找不到 $Name，请先安装，并在 .env 中填写路径或加入 PATH（见 README.md）。" -ForegroundColor Red
        $script:ExitCode = 1
        return
    }
    Write-Host "> $Name $($Arguments -join ' ')" -ForegroundColor DarkGray
    & $tool @Arguments
    $script:ExitCode = $LASTEXITCODE
}

# CMake 会缓存工具路径，.env 改了路径后需清掉缓存才会生效。
function Clear-StaleCache([string]$Dir) {
    $cache = "$Dir/CMakeCache.txt"
    if (-not (Test-Path -LiteralPath $cache)) { return }
    $content = Get-Content -LiteralPath $cache -Encoding UTF8
    $checks = @(
        @{ Setting = 'ARM_TOOLCHAIN_BIN'; Variable = 'CMAKE_C_COMPILER'; Tool = 'arm-none-eabi-gcc' }
        @{ Setting = 'NINJA_BIN'; Variable = 'CMAKE_MAKE_PROGRAM'; Tool = 'ninja' }
    )
    foreach ($check in $checks) {
        if (-not $Settings[$check.Setting]) { continue }
        $tool = Find-Tool $check.Tool
        $cached = $content | Where-Object { $_ -match "^$($check.Variable):\w+=" } | Select-Object -First 1
        if (-not $tool -or -not $cached) { continue }
        if (($cached -replace '^[^=]*=').Replace('\', '/') -ne [IO.Path]::GetFullPath($tool).Replace('\', '/')) {
            Write-Host "$($check.Tool) 路径已改变，重新配置 $Dir" -ForegroundColor Yellow
            Remove-Item -LiteralPath $cache
            Remove-Item -LiteralPath "$Dir/CMakeFiles" -Recurse -ErrorAction SilentlyContinue
            return
        }
    }
}

function Invoke-Build([switch]$Clean) {
    $dir = $BuildDirs[$Config]
    Clear-StaleCache $dir
    Invoke-Tool cmake @('-S', '.', '-B', $dir, '-G', 'Ninja', "-DCMAKE_BUILD_TYPE=$Config")
    if ($script:ExitCode -ne 0) { return }
    $arguments = @('--build', $dir)
    if ($Clean) { $arguments += '--clean-first' }
    Invoke-Tool cmake $arguments
}

function Invoke-OpenOcd([string]$Command) {
    Invoke-Tool openocd @('-f', $Settings.OPENOCD_INTERFACE, '-f', $Settings.OPENOCD_TARGET, '-c', $Command)
}

function Invoke-Reset {
    if ($Settings.FLASH_TOOL -eq 'openocd') {
        Invoke-OpenOcd 'init; reset run; exit'
    } else {
        Invoke-Tool probe-rs @('reset', '--chip', $Chip)
    }
}

function Invoke-Flash {
    $elf = "$($BuildDirs[$Config])/mspm0g3507.elf"
    if ($Settings.FLASH_TOOL -eq 'openocd') {
        Invoke-OpenOcd "program $elf verify reset exit"
    } else {
        Invoke-Tool probe-rs @('download', '--chip', $Chip, $elf)
        if ($script:ExitCode -eq 0) { Invoke-Reset }
    }
}

function Invoke-Action([string]$Name) {
    $script:ExitCode = 0
    $timer = [Diagnostics.Stopwatch]::StartNew()
    switch ($Name) {
        'build' { Invoke-Build }
        'rebuild' { Invoke-Build -Clean }
        'flash' {
            Invoke-Build
            if ($script:ExitCode -eq 0) { Invoke-Flash }
        }
        'reset' { Invoke-Reset }
    }
    $seconds = $timer.Elapsed.TotalSeconds.ToString('0.0')
    if ($script:ExitCode -eq 0) {
        Write-Host "完成，用时 $seconds 秒" -ForegroundColor Green
    } else {
        Write-Host "失败，退出码 $($script:ExitCode)" -ForegroundColor Red
    }
}

$MenuItems = @(
    @{ Label = '构建'; Action = 'build' }
    @{ Label = '构建并烧录'; Action = 'flash' }
    @{ Label = '重新构建'; Action = 'rebuild' }
    @{ Label = '复位芯片'; Action = 'reset' }
    @{ Label = '切换 Debug / Release'; Action = 'toggle' }
    @{ Label = '退出'; Action = 'quit' }
)

function Write-Menu([int]$Selected) {
    Write-Host "$Chip  [$Config]  " -ForegroundColor Cyan
    for ($i = 0; $i -lt $MenuItems.Count; $i++) {
        $text = "$($i + 1). $($MenuItems[$i].Label)"
        if ($i -eq $Selected) {
            Write-Host " > $text" -ForegroundColor Green
        } else {
            Write-Host "   $text"
        }
    }
    Write-Host '上下键选择，回车执行，数字直达，Tab 切换配置，Esc 退出' -ForegroundColor DarkGray
}

function Show-Menu {
    $selected = 0
    $redraw = $false
    while ($true) {
        # 原地重绘菜单，不清屏，保留上方的编译输出。
        if ($redraw) { [Console]::SetCursorPosition(0, [Math]::Max(0, [Console]::CursorTop - $MenuItems.Count - 2)) }
        Write-Menu $selected
        $redraw = $true

        $key = [Console]::ReadKey($true)
        $choice = $null
        switch ($key.Key) {
            'UpArrow' { $selected = ($selected + $MenuItems.Count - 1) % $MenuItems.Count }
            'DownArrow' { $selected = ($selected + 1) % $MenuItems.Count }
            'Enter' { $choice = $MenuItems[$selected].Action }
            'Tab' { $choice = 'toggle' }
            'Escape' { $choice = 'quit' }
            default {
                $index = [int]$key.KeyChar - [int][char]'1'
                if ($index -ge 0 -and $index -lt $MenuItems.Count) {
                    $selected = $index
                    $choice = $MenuItems[$index].Action
                }
            }
        }

        if (-not $choice) { continue }
        if ($choice -eq 'quit') { return }
        if ($choice -eq 'toggle') {
            $script:Config = if ($Config -eq 'Debug') { 'Release' } else { 'Debug' }
            continue
        }
        Write-Host ''
        Invoke-Action $choice
        Write-Host ''
        $redraw = $false
    }
}

Import-DotEnv

if ($Action -ne 'menu') {
    Invoke-Action $Action
} elseif ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
    # 没有交互终端时保持 run.bat 原来的行为：直接构建。
    Invoke-Action 'build'
} else {
    Show-Menu
}
exit $script:ExitCode
